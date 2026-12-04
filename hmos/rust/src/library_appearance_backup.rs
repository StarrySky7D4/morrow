//! The last confirmed appearance captured with a protected library backup.
use crate::{Result, err};
use morrow_core::{content::CardRecord, store::Store};
use prost::Message;
use serde::Serialize;
use serde_json::value::RawValue;

const ID: &str = "morrow-host-appearance-backup-v1";
const KIND: &str = "org.morrow.host.appearance-backup";
const TITLE: &str = "Workbench appearance from backup";
const MAX_BYTES: usize = 4 * 1024 * 1024;
const INVALID: &str = "LibraryBackupAppearanceInvalid";

#[derive(Message)]
struct Snapshot {
    #[prost(uint32, tag = "1")]
    version: u32,
    #[prost(string, tag = "2")]
    source_library: String,
    #[prost(bool, tag = "3")]
    scoped: bool,
    #[prost(string, tag = "4")]
    raw: String,
}

impl Snapshot {
    fn scoped_for(&self, library: &str) -> bool {
        !library.is_empty() && (self.scoped || self.source_library != library)
    }
}

#[derive(Debug, Serialize)]
pub(super) struct View {
    raw: String,
    scoped: bool,
}

fn validate_raw(raw: &str) -> Result<()> {
    if raw.len() > MAX_BYTES {
        return Err(INVALID.into());
    }
    let object: &RawValue = serde_json::from_str(raw).map_err(|_| INVALID)?;
    if !object.get().starts_with('{') {
        return Err(INVALID.into());
    }
    Ok(())
}

fn decode(card: &CardRecord) -> Result<Snapshot> {
    let summary = card.summary();
    let body = card.body();
    if summary.type_id != KIND
        || summary.format_version != 1
        || summary.title != TITLE
        || !card.attachments().is_empty()
        || body.len() > MAX_BYTES + 128
    {
        return Err(INVALID.into());
    }
    let value = Snapshot::decode(body.as_slice()).map_err(|_| INVALID)?;
    let scope = &value.source_library;
    if value.version != 1
        || value.encode_to_vec() != body
        || (scope.is_empty() && value.scoped)
        || (!scope.is_empty()
            && !scope
                .strip_prefix("library-")
                .is_some_and(|id| id.len() == 6 && id.bytes().all(|b| b.is_ascii_alphanumeric())))
    {
        return Err(INVALID.into());
    }
    validate_raw(&value.raw)?;
    Ok(value)
}

pub(super) fn is_snapshot(card: &CardRecord) -> bool {
    card.summary().id == ID
}

pub(super) fn validate_snapshot(card: &CardRecord) -> Result<()> {
    decode(card).map(|_| ())
}

pub(super) fn read(store: &Store, library: &str) -> Result<Option<View>> {
    let Some(card) = store.card(ID).map_err(err)? else {
        return Ok(None);
    };
    let snapshot = decode(&card)?;
    let scoped = snapshot.scoped_for(library);
    Ok(Some(View {
        raw: snapshot.raw,
        scoped,
    }))
}

#[cfg(any(unix, test))]
pub(super) fn capture(engine: &mut crate::Engine, raw: &str) -> Result<()> {
    use morrow_core::{content_change::ContentChange, lifecycle::GrantKind};
    use sha2::{Digest, Sha256};

    validate_raw(raw)?;
    let store = engine.host.store_local();
    let prior = store.card(ID).map_err(err)?;
    let snapshot = prior.as_ref().map(decode).transpose()?;
    let library = &engine.library_scope;
    let scoped = !library.is_empty()
        && (snapshot.is_some_and(|value| value.scoped_for(library))
            || crate::library_appearance::read(store)?.is_some());
    let body = Snapshot {
        version: 1,
        source_library: library.clone(),
        scoped,
        raw: raw.to_owned(),
    }
    .encode_to_vec();
    if prior.as_ref().is_some_and(|card| card.body() == body) {
        return Ok(());
    }
    let revision = prior.as_ref().map_or(0, |card| card.summary().revision);
    let operation = format!(
        "morrow-host-appearance-backup-{revision}-{}",
        crate::hex(&Sha256::digest(&body))
    );
    if revision == 0 {
        let record = CardRecord::new(ID, KIND, 1, TITLE, body).map_err(err)?;
        engine
            .host
            .store_local_mut()
            .create_local(&operation, &record)
            .map_err(err)?;
        return Ok(());
    }
    let start = engine.start;
    let clock = || {
        u64::try_from(start.elapsed().as_millis())
            .unwrap_or(u64::MAX - 1)
            .saturating_add(1)
    };
    let mut connection = engine.host.connect().map_err(err)?;
    let result = (|| {
        let now = clock();
        engine
            .host
            .grant(
                &mut connection,
                GrantKind::EditContent,
                ID,
                now.saturating_add(30_000),
                now,
            )
            .map_err(err)?;
        engine
            .host
            .edit_content(
                &connection,
                &ContentChange {
                    operation_id: operation,
                    card_id: ID.into(),
                    expected_revision: revision,
                    title: TITLE.into(),
                    body,
                    preview_text: String::new(),
                    attachments: None,
                },
                clock,
            )
            .map_err(err)?;
        Ok(())
    })();
    let disconnected = engine.host.disconnect(&connection).map_err(err);
    result.and(disconnected)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn captured_appearance_survives_a_copy_and_retains_exact_saved_bytes() {
        let root = tempfile::tempdir().unwrap();
        let path = root.path().join("hmos-development.sqlite");
        let mut engine = crate::Engine::open(&path).unwrap();
        let first = r#" {"theme":"白色","future":{"decimal":1e-3}} "#;
        capture(&mut engine, first).unwrap();
        capture(&mut engine, first).unwrap();
        assert_eq!(
            engine
                .host
                .store_local()
                .card(ID)
                .unwrap()
                .unwrap()
                .summary()
                .revision,
            1
        );
        let current = read(engine.host.store_local(), "").unwrap().unwrap();
        assert_eq!(current.raw, first);
        assert!(!current.scoped);

        let restored_scope = "library-Rst123";
        let restored = read(engine.host.store_local(), restored_scope)
            .unwrap()
            .unwrap();
        assert!(restored.scoped);
        assert_eq!(restored.raw, first);
        engine.library_scope = restored_scope.into();
        let next = r#"{"theme":"深色","future":{"decimal":1e-3}}"#;
        capture(&mut engine, next).unwrap();
        let reopened = read(engine.host.store_local(), restored_scope)
            .unwrap()
            .unwrap();
        assert_eq!(reopened.raw, next);
        assert!(reopened.scoped);
        assert!(capture(&mut engine, "[1,2,3]").is_err());
        assert_eq!(
            read(engine.host.store_local(), restored_scope)
                .unwrap()
                .unwrap()
                .raw,
            next
        );
        let mut workspace =
            crate::workspace::Source::open(engine.host.store_local(), 1, true).unwrap();
        assert!(workspace.next_card().unwrap().is_none());
        workspace.finish().unwrap();
    }
}
