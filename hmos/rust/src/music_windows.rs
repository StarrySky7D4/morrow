//! Portable parts of the Windows playlist, without desktop file locations.
use crate::{Result, err, hex};
use morrow_core::{content::CardRecord, store::Store};
use morrow_workbench_plugin::preferences::{self, Preferences};
use serde::Serialize;
use sha2::{Digest, Sha256};
use std::collections::BTreeMap;

const ID: &str = "morrow-host-windows-music-v1";
const TYPE: &str = "org.morrow.host.windows-music";
const TITLE: &str = "Windows music playlist";
const SLOT_PREFIX: &str = "windows-audio-";
const INVALID: &str = "LibraryMigrationMusicInvalid";

#[derive(Debug, Serialize)]
pub struct TrackHint {
    pub(super) track_id: String,
    name: String,
    title: String,
    previous_selection: bool,
    #[serde(skip_serializing_if = "Option::is_none")]
    filename_sha256: Option<String>,
}

fn slot_id(index: usize) -> String {
    format!("{SLOT_PREFIX}{index:03}")
}

pub(super) fn slot(id: &str) -> Option<usize> {
    let value = id.strip_prefix(SLOT_PREFIX)?;
    if value.len() != 3 || !value.bytes().all(|byte| byte.is_ascii_digit()) {
        return None;
    }
    value.parse().ok()
}

fn location(index: usize) -> String {
    format!("file:///morrow-music/{}", slot_id(index))
}

pub(super) fn is_seed(card: &CardRecord) -> bool {
    let summary = card.summary();
    summary.id == ID || summary.type_id == TYPE
}

pub(super) fn decode(card: &CardRecord) -> Result<Preferences> {
    let summary = card.summary();
    if summary.id != ID || summary.type_id != TYPE || summary.title != TITLE ||
        summary.format_version != 1 || summary.revision != 1 || !card.attachments().is_empty() {
        return Err(INVALID.into());
    }
    let values = preferences::decode_persistent(&card.body()).map_err(|_| INVALID)?;
    if values.texture.is_some() || !values.completed.is_empty() || !values.components.is_empty() ||
        values.tracks.iter().enumerate().any(|(index, track)| {
            track.cover.is_some() || track.source.as_ref().is_none_or(|source|
                source.location != location(index) || source.kind != "audio" || !source.local ||
                source.name.is_empty() || source.name.contains(['/', '\\']) ||
                source.name.chars().any(char::is_control))
        }) {
        return Err(INVALID.into());
    }
    Ok(values)
}

pub(super) fn read(store: &Store) -> Result<Option<Preferences>> {
    store.card(ID).map_err(err)?.as_ref().map(decode).transpose()
}

pub(super) fn exists(store: &Store) -> Result<bool> {
    Ok(store.card(ID).map_err(err)?.is_some())
}

fn label(text: &str) -> String {
    if text.len() <= 124 { return text.to_owned(); }
    let mut end = 124;
    while !text.is_char_boundary(end) { end -= 1; }
    format!("{}…", &text[..end])
}

pub(super) fn hints(values: &Preferences) -> Vec<TrackHint> {
    // Count every original slot, including ones already linked or removed.
    // Linking one of two same-name tracks never makes the other unambiguous.
    let sources = values.tracks.iter().enumerate().filter_map(|(index, track)| {
        let source = track.source.as_ref()?;
        Some((index, track, source, source.name.to_ascii_lowercase()))
    }).collect::<Vec<_>>();
    let mut names = BTreeMap::new();
    for (_, _, _, filename) in &sources { *names.entry(filename.as_str()).or_insert(0_usize) += 1; }
    sources.iter().map(|(index, track, source, filename)| {
        TrackHint {
            track_id: slot_id(*index),
            name: label(&source.name),
            title: label(&track.title),
            previous_selection: *index as i32 == values.index,
            filename_sha256: (names[filename.as_str()] == 1).then(|| hex(&Sha256::digest(filename.as_bytes()))),
        }
    }).collect()
}

#[cfg(any(unix, test))]
pub(super) fn install(store: &mut Store, mut values: Preferences) -> Result<usize> {
    values.texture = None;
    values.completed.clear();
    values.components.clear();
    for (index, track) in values.tracks.iter_mut().enumerate() {
        let source = track.source.as_mut().ok_or(INVALID)?;
        let name = source.name.rsplit(['/', '\\']).next().unwrap_or_default().trim();
        source.name = if name.is_empty() || name.chars().any(char::is_control) {
            format!("Track {}", index + 1)
        } else { name.to_owned() };
        source.location = location(index);
        source.local = true;
        source.kind = "audio".into();
        track.cover = None;
    }
    let count = values.tracks.len();
    if count > 0 {
        let bytes = preferences::encode_persistent(&values, None).map_err(|_| INVALID)?;
        let record = CardRecord::new(ID, TYPE, 1, TITLE, bytes).map_err(err)?;
        decode(&record)?;
        store.create_local("morrow-host-import-windows-music", &record).map_err(err)?;
    }
    crate::music_bridge::install_windows_settings(store, values.show_lyrics, values.online_lyrics)?;
    Ok(count)
}

#[cfg(unix)]
pub(super) fn import(source: &morrow_core::store::DesktopSnapshotCards, store: &mut Store) -> Result<Option<usize>> {
    let body = crate::library_appearance::source_body(source, "morrow-studio-preferences", "org.morrow.studio")?;
    body.map(|bytes| {
        let values = preferences::decode_persistent(&bytes).map_err(|_| INVALID)?;
        install(store, values)
    }).transpose()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn matching_uses_complete_names_and_excludes_every_duplicate_slot() {
        let long = format!("{}.WAV", "旋律".repeat(30));
        let tracks = [long.as_str(), "Shared.flac", "SHARED.FLAC", "Shared.wav"].into_iter().map(|name| {
            preferences::Track {
                source: Some(preferences::Source { name: name.into(), ..Default::default() }),
                ..Default::default()
            }
        }).collect();
        let hints = hints(&Preferences { tracks, ..Default::default() });
        assert!(hints[0].name.ends_with('…'));
        assert_eq!(hints[0].filename_sha256, Some(hex(&Sha256::digest(long.to_ascii_lowercase()))));
        assert!(hints[1].filename_sha256.is_none());
        assert!(hints[2].filename_sha256.is_none());
        assert_eq!(hints[3].filename_sha256, Some(hex(&Sha256::digest(b"shared.wav"))));
    }
}
