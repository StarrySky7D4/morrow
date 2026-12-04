//! Host-owned font metadata and bounded SFNT inspection.
use crate::{Engine, Reply, Request, Result, err};
#[cfg(any(unix, test))]
use crate::file_stream::FileMetadata;
use morrow_core::{
    content::CardRecord, content_change::ContentChange, lifecycle::GrantKind, transaction::Lookup,
};
use prost::Message;
use serde::{Deserialize, Serialize};
#[cfg(any(unix, test))]
use sha2::{Digest, Sha256};
#[cfg(unix)]
use std::fs::File;
#[cfg(any(unix, test))]
use std::io::Read;

const ID: &str = "morrow-host-ui-font-v1";
const TYPE: &str = "org.morrow.host.ui-font";
const TITLE: &str = "UI font";
const MAX_BYTES: u64 = 20 * 1024 * 1024;

// Descriptor, validation and protobuf tags are shared with the Windows host's
// ui_preferences.rs / schemas/ui_preferences.proto. The HMOS Store identity
// uses the existing reserved namespace so it cannot be targeted as an idea.
#[derive(Clone, Debug, Default, Deserialize, Serialize, PartialEq, Eq)]
#[serde(deny_unknown_fields)]
pub(super) struct FontPreference {
    family: String,
    asset: String,
    name: String,
}

impl FontPreference {
    fn validate(&self) -> Result<()> {
        let valid_text = |s: &str, max| s.len() <= max && !s.chars().any(|c| c.is_control());
        if !valid_text(&self.family, 128)
            || self.family.trim() != self.family
            || !valid_text(&self.name, 255)
            || (self.asset.is_empty() && !self.name.is_empty())
            || (!self.asset.is_empty()
                && (self.asset.len() != 64
                    || !self
                        .asset
                        .bytes()
                        .all(|b| b.is_ascii_digit() || (b'a'..=b'f').contains(&b))
                    || !self.family.is_empty()
                    || self.name.is_empty()))
        {
            return Err("InvalidFontPreference".into());
        }
        Ok(())
    }
}

#[derive(Message)]
struct WirePreference {
    #[prost(uint32, tag = "1")]
    schema_version: u32,
    #[prost(string, tag = "2")]
    family: String,
    #[prost(string, tag = "3")]
    asset: String,
    #[prost(string, tag = "4")]
    name: String,
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
pub(super) struct Save {
    operation: String,
    expected_revision: String,
    choice: FontPreference,
}

#[derive(Debug, Serialize)]
pub(super) struct View {
    choice: FontPreference,
    revision: String,
}

pub(super) fn is_preference(card: &CardRecord) -> bool {
    card.summary().id == ID
}

pub(super) fn reject_other_envelope(request: &Request) -> Result<()> {
    if (request.action == "font_save") != request.font.is_some() {
        return Err("FontRequestShape".into());
    }
    Ok(())
}

fn read(engine: &Engine) -> Result<View> {
    let Some(card) = engine.host.store_local().card(ID).map_err(err)? else {
        return Ok(View { choice: FontPreference::default(), revision: "0".into() });
    };
    let summary = card.summary();
    let body = card.body();
    if summary.type_id != TYPE || summary.format_version != 1 || summary.title != TITLE
        || !card.attachments().is_empty() || body.len() > 1024
    {
        return Err("InvalidFontPreferenceRecord".into());
    }
    let choice = decode_preference(&body)?;
    Ok(View { choice, revision: summary.revision.to_string() })
}

fn decode_preference(body: &[u8]) -> Result<FontPreference> {
    if body.len() > 1024 {
        return Err("InvalidFontPreferenceRecord".into());
    }
    let value = WirePreference::decode(body).map_err(err)?;
    if value.schema_version != 1 || value.encode_to_vec() != body {
        return Err("UnsupportedFontPreferenceVersion".into());
    }
    let choice = FontPreference { family: value.family, asset: value.asset, name: value.name };
    choice.validate()?;
    Ok(choice)
}

#[cfg(any(unix, test))]
pub(super) fn windows_font(body: &[u8]) -> Result<(String, bool)> {
    let choice = decode_preference(body)?;
    Ok((choice.family, !choice.asset.is_empty()))
}

pub(super) fn execute(engine: &mut Engine, request: Request) -> Result<Reply> {
    let receipt = match request.font {
        Some(save) => save_font(engine, save)?,
        None => String::new(),
    };
    let current = read(engine)?;
    let mut reply = Reply::failure(String::new());
    reply.ok = true;
    reply.effect = engine.effect;
    reply.receipt_revision = receipt;
    reply.font = Some(current);
    Ok(reply)
}

fn save_font(engine: &mut Engine, save: Save) -> Result<String> {
    let Save { operation, expected_revision, choice } = save;
    if operation.is_empty() || operation.len() > 128
        || !operation.bytes().all(|b| b.is_ascii_alphanumeric() || b"_.-".contains(&b))
        || operation.starts_with("morrow-host-")
    {
        return Err("InvalidFontOperation".into());
    }
    let revision: u64 = expected_revision.parse().map_err(|_| "InvalidFontRevision")?;
    if revision.to_string() != expected_revision {
        return Err("InvalidFontRevision".into());
    }
    choice.validate()?;

    engine.effect = "unknown";
    let lookup = engine.host.store_local().lookup_for_card(ID, &operation).map_err(err)?;
    engine.effect = match lookup {
        Lookup::Committed(_) => "committed",
        Lookup::Absent => "not_committed",
    };
    let current = read(engine)?;
    if engine.effect == "not_committed" && current.revision != expected_revision {
        return Err("FontRevisionConflict".into());
    }
    let body = WirePreference {
        schema_version: 1, family: choice.family, asset: choice.asset, name: choice.name,
    }.encode_to_vec();
    let start = engine.start;
    let clock = || u64::try_from(start.elapsed().as_millis()).unwrap_or(u64::MAX - 1).saturating_add(1);
    let mut connection = engine.host.connect().map_err(err)?;
    let result = (|| {
        let kind = if revision == 0 { GrantKind::CreateContent } else { GrantKind::EditContent };
        let now = clock();
        engine.host.grant(&mut connection, kind, ID, now.saturating_add(30_000), now).map_err(err)?;
        let committed = if revision == 0 {
            let card = CardRecord::new(ID, TYPE, 1, TITLE, body).map_err(err)?;
            engine.host.create_content(&connection, &operation, &card, clock)
        } else {
            engine.host.edit_content(&connection, &ContentChange {
                operation_id: operation, card_id: ID.into(), expected_revision: revision,
                title: TITLE.into(), body, preview_text: String::new(), attachments: None,
            }, clock)
        };
        engine.commit_result(committed)
    })();
    let disconnected = engine.host.disconnect(&connection).map_err(err);
    result.and_then(|receipt| disconnected.map(|()| receipt))
}

/// Matches the Flutter repository's SFNT envelope checks. The platform loader
/// still has to parse the font and confirm registration.
#[cfg(any(unix, test))]
fn inspect(reader: impl Read, expected_size: u64) -> Result<FileMetadata> {
    if !(12..=MAX_BYTES).contains(&expected_size) {
        return Err("InvalidFontSize".into());
    }
    let mut bytes = Vec::with_capacity(expected_size as usize);
    reader.take(expected_size + 1).read_to_end(&mut bytes).map_err(err)?;
    if bytes.len() as u64 != expected_size {
        return Err("FontSizeChanged".into());
    }
    if !matches!(&bytes[..4], [0, 1, 0, 0] | b"OTTO") {
        return Err("ExpectedTtfOrOtf".into());
    }
    let tables = u16::from_be_bytes([bytes[4], bytes[5]]) as usize;
    if !(1..=256).contains(&tables) || 12 + tables * 16 > bytes.len() {
        return Err("InvalidFontTableDirectory".into());
    }
    for table in bytes[12..12 + tables * 16].chunks_exact(16) {
        let offset = u32::from_be_bytes(table[8..12].try_into().unwrap()) as usize;
        let length = u32::from_be_bytes(table[12..16].try_into().unwrap()) as usize;
        if offset > bytes.len() || length > bytes.len() - offset {
            return Err("InvalidFontTableRange".into());
        }
    }
    Ok(FileMetadata::new(expected_size, &Sha256::digest(&bytes)))
}

#[cfg(unix)]
pub(super) fn inspect_file(file: File) -> Result<FileMetadata> {
    let metadata = file.metadata().map_err(err)?;
    if !metadata.is_file() {
        return Err("PrivateFontFileRequired".into());
    }
    inspect(file, metadata.len())
}

#[cfg(test)]
mod tests {
    use super::*;

    fn save(operation: &str, revision: &str, family: &str) -> Request {
        Request {
            action: "font_save".into(),
            font: Some(Save {
                operation: operation.into(),
                expected_revision: revision.into(),
                choice: FontPreference { family: family.into(), ..Default::default() },
            }),
            ..Default::default()
        }
    }

    #[test]
    fn real_store_preserves_font_restart_and_exact_retry_without_a_business_card() {
        let root = tempfile::tempdir().unwrap();
        let db = root.path().join("hmos-development.sqlite");
        let mut engine = Engine::open(&db).unwrap();
        assert_eq!(read(&engine).unwrap().revision, "0");
        let first = engine.execute(save("font-first", "0", "Avenir")).unwrap();
        assert_eq!(first.receipt_revision, "1");
        assert_eq!(first.font.unwrap().choice.family, "Avenir");
        assert!(engine.ids().unwrap().is_empty());
        assert!(engine.query(&Request {
            section: "概览".into(),
            filter: "全部".into(),
            sort: "最近添加".into(),
            ..Request::default()
        }).unwrap().is_empty());
        assert!(engine.execute(Request { action: "delete".into(), id: ID.into(), ..Default::default() }).is_err());
        assert!(engine.execute(save("stale", "0", "Serif")).is_err());
        assert_eq!(engine.effect, "not_committed");
        assert_eq!(engine.execute(save("font-next", "1", "")).unwrap().receipt_revision, "2");
        drop(engine);
        let mut engine = Engine::open(&db).unwrap();
        let replay = engine.execute(save("font-first", "0", "Avenir")).unwrap();
        assert_eq!(replay.receipt_revision, "1");
        let latest = replay.font.unwrap();
        assert_eq!(latest.revision, "2");
        assert_eq!(latest.choice, FontPreference::default());
        assert!(engine.execute(save("font-first", "0", "Different")).is_err());
        assert_eq!(read(&engine).unwrap().revision, "2");
    }

    #[test]
    fn validates_complete_sfnt_bytes_before_accepting_the_stream_hash() {
        let mut font = [0u8; 29];
        font[..6].copy_from_slice(b"OTTO\x00\x01");
        font[23] = 28;
        font[27] = 1;
        let data = inspect(font.as_slice(), 29).unwrap();
        assert_eq!(data.byte_length, "29");
        assert_eq!(data.sha256, crate::hex(&Sha256::digest(font)));
        assert!(inspect(font.as_slice(), 28).is_err());
        assert!(inspect(font.as_slice(), 30).is_err());
        font[27] = 2;
        assert!(inspect(font.as_slice(), 29).is_err());
        font[27] = 1;
        font[..4].copy_from_slice(b"ttcf");
        assert!(inspect(font.as_slice(), 29).is_err());
    }
}
