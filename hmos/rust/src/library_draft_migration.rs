//! Import active Windows drafts and read-only copies of retired journals.
use super::convert;
use crate::editor_draft;
use crate::editor_draft_history::{self, WindowsArchive};
use crate::library_protection::LibraryAudit;
use crate::{CardView, Result, err, hex};
use morrow_core::{Error, content::CardRecord, dispatch::HostRuntime, store::DesktopSnapshotCards};
use morrow_editor_draft_model::{MAX_BODY_BYTES, proto, windows_snapshot as windows};
use prost::Message;
use sha2::{Digest, Sha256};
use std::{collections::BTreeMap, path::Path};

const DRAFT_TYPE: &str = "org.morrow.host.editor-draft";

#[derive(Default)]
pub(super) struct DraftTransfer {
    pub drafts: usize,
    pub attachments: usize,
    pub copies: usize,
    pub retired: usize,
    pub archived: usize,
    archived_bytes: u64,
}

impl DraftTransfer {
    fn require_daily_capacity(&self) -> Result<()> {
        if self.drafts + self.retired - self.archived >= editor_draft::MAX_JOURNALS {
            return Err("LibraryMigrationDraftHistoryLimit".into());
        }
        Ok(())
    }
}

fn decode(journal: &CardRecord) -> Result<windows::Slot> {
    let metadata = journal.summary();
    let raw = journal.body();
    if metadata.format_version != 1
        || metadata.title != "Editor draft"
        || raw.len() > MAX_BODY_BYTES
    {
        return Err("LibraryMigrationDraftInvalid".into());
    }
    let slot = windows::Slot::decode(raw.as_slice()).map_err(|_| "LibraryMigrationDraftInvalid")?;
    let request = slot
        .request
        .as_ref()
        .ok_or("LibraryMigrationDraftInvalid")?;
    if slot.schema_version != 1
        || request.schema_version != 1
        || slot.encode_to_vec() != raw
        || slot.generation != metadata.revision
        || slot.generation == 0
        || metadata.id != editor_draft::key(&request.card_id, &request.draft_id)
        || !matches!(
            (request.source_kind, request.source_revision),
            (0, 1..) | (1, 0)
        )
        || slot.active && request.expected_generation.checked_add(1) != Some(slot.generation)
    {
        return Err("LibraryMigrationDraftInvalid".into());
    }
    editor_draft::identity(&request.card_id, &request.draft_id, &request.operation_id)
        .map_err(|_| "LibraryMigrationDraftInvalid")?;
    Ok(slot)
}

fn source_card(
    slot: &windows::Slot,
    request: &windows::WriteRequest,
) -> Result<Option<CardRecord>> {
    if request.source_kind == 1 && slot.source_card.is_empty() {
        return Ok(None);
    }
    let card = CardRecord::decode(&slot.source_card).map_err(|_| "LibraryMigrationDraftInvalid")?;
    let metadata = card.summary();
    if request.source_kind != 0
        || metadata.type_id != "org.morrow.idea"
        || metadata.id != request.card_id
        || metadata.revision != request.source_revision
    {
        return Err("LibraryMigrationDraftInvalid".into());
    }
    Ok(Some(card))
}

fn local_baseline(
    source: &DesktopSnapshotCards,
    host: &HostRuntime,
    draft: &windows::WriteRequest,
    values: &proto::Values,
    archived: &CardRecord,
) -> Result<Option<CardRecord>> {
    let Some(local) = host.store_local().card(&draft.card_id).map_err(err)? else {
        return Ok(None);
    };
    let view = CardView::from_record(&local)?;
    // A local V2 edit must agree with the exact source and its immutable
    // task/category fields. Other edits stay available as independent drafts.
    if !draft.predecessor_operation.is_empty()
        || !draft.predecessor_sha256.is_empty()
        || values
            .todos
            .as_ref()
            .is_none_or(|todos| !todos.text.is_empty())
        || values.category != view.category
        || values.stage != view.stage
        || view.deleted
        || !source.current_card_matches(archived).map_err(err)?
        || convert(archived.clone()).map_err(err)?.encode() != local.encode()
    {
        return Ok(None);
    }
    Ok(Some(local))
}

fn selected_pins(
    journal: &CardRecord,
    old: &windows::Slot,
    request: &windows::WriteRequest,
) -> Result<Vec<proto::StoredAsset>> {
    if old.assets.len() != request.assets.len() || old.assets.len() > 20 {
        return Err("LibraryMigrationDraftInvalid".into());
    }
    let pins = journal.attachments();
    if !old.active && !pins.is_empty() {
        return Err("LibraryMigrationDraftInvalid".into());
    }
    let mut selected = Vec::with_capacity(old.assets.len());
    for (index, (asset, input)) in old.assets.iter().zip(&request.assets).enumerate() {
        if asset.pin_id != editor_draft::asset_pin(index)
            || asset.selection.as_ref() != Some(input)
            || input.origin > 4
        {
            return Err("LibraryMigrationDraftInvalid".into());
        }
        let stored = proto::StoredAsset {
            selection: Some(proto::AssetSelection {
                origin: 2,
                asset_id: input.asset_id.clone(),
                aliases: input.aliases.clone(),
            }),
            pin_id: asset.pin_id.clone(),
            display_name: asset.display_name.clone(),
            media_type: asset.media_type.clone(),
            byte_length: asset.byte_length,
            sha256: asset.sha256.clone(),
        };
        let pin = editor_draft::attachment(&stored).map_err(|_| "LibraryMigrationDraftInvalid")?;
        if old.active && pins.get(index) != Some(&pin) {
            return Err("LibraryMigrationDraftInvalid".into());
        }
        selected.push(stored);
    }
    Ok(selected)
}

fn import_retired(
    host: &mut HostRuntime,
    journal: &CardRecord,
    old: &windows::Slot,
    archive: Option<WindowsArchive>,
    tally: &mut DraftTransfer,
) -> Result<()> {
    let request = old.request.as_ref().ok_or("LibraryMigrationDraftInvalid")?;
    source_card(old, request)?;
    let archive_sha256 = match archive {
        Some(archive) => archive.verify(journal, old.generation, &request.encode_to_vec())?,
        None => {
            tally.require_daily_capacity()?;
            Vec::new()
        }
    };
    let already_archived = !archive_sha256.is_empty();
    let values = request
        .values
        .as_ref()
        .ok_or("LibraryMigrationDraftInvalid")?;
    let values = proto::Values::decode(values.encode_to_vec().as_slice())
        .map_err(|_| "LibraryMigrationDraftInvalid")?;
    let pins = selected_pins(journal, old, request)?;
    let identity = hex(&Sha256::digest(journal.summary().id.as_bytes()));
    let local = proto::Slot {
        schema_version: 1,
        generation: 1,
        request: Some(proto::WriteRequest {
            schema_version: 1,
            card_id: format!("windows-history-card-{identity}"),
            draft_id: format!("windows-history-draft-{identity}"),
            operation_id: format!("windows-history-import-{identity}"),
            source_kind: 1,
            values: Some(values),
            assets: pins
                .iter()
                .filter_map(|pin| pin.selection.clone())
                .collect(),
            ..Default::default()
        }),
        assets: pins,
        windows_import: Some(proto::WindowsImportOrigin {
            schema_version: 1,
            card_id: request.card_id.clone(),
            draft_id: request.draft_id.clone(),
            draft_generation: old.generation,
            source_revision: request.source_revision,
            retired_slot_sha256: Sha256::digest(journal.body()).to_vec(),
            archive_sha256,
            ..Default::default()
        }),
        ..Default::default()
    };
    editor_draft::import_windows_slot(host, local.clone())?;
    if already_archived {
        tally.archived_bytes = editor_draft_history::import_windows_archive(
            host,
            &local,
            tally.archived,
            tally.archived_bytes,
        )?;
        tally.archived += 1;
    }
    tally.retired += 1;
    Ok(())
}

fn import_one(
    source: &DesktopSnapshotCards,
    host: &mut HostRuntime,
    journal: CardRecord,
    scratch: &Path,
    archive: Option<WindowsArchive>,
    tally: &mut DraftTransfer,
) -> Result<()> {
    let old = decode(&journal)?;
    if !old.active {
        return import_retired(host, &journal, &old, archive, tally);
    }
    if archive.is_some() {
        return Err("LibraryMigrationDraftArchiveChanged".into());
    }
    tally.require_daily_capacity()?;
    let request = old.request.as_ref().ok_or("LibraryMigrationDraftInvalid")?;
    let archived = source_card(&old, request)?;
    let raw_values = request
        .values
        .as_ref()
        .ok_or("LibraryMigrationDraftInvalid")?;
    // The text values share the source wire fields and UTF-16 offsets.
    let mut values = proto::Values::decode(raw_values.encode_to_vec().as_slice())
        .map_err(|_| "LibraryMigrationDraftInvalid")?;
    let local = if let Some(archived) = &archived {
        local_baseline(source, host, request, &values, archived)?
    } else {
        None
    };
    let current = host.store_local().card(&request.card_id).map_err(err)?;
    let independent_copy = local.is_none() && (request.source_kind == 0 || current.is_some());
    if independent_copy {
        if let Some(archived) = &archived {
            values.initial_favorite =
                Some(CardView::from_record(&convert(archived.clone()).map_err(err)?)?.favorite);
        }
    }
    let journal_id = journal.summary().id;
    let identity = hex(&Sha256::digest(journal_id.as_bytes()));
    let card_id = if independent_copy {
        format!("windows-draft-copy-{identity}")
    } else {
        request.card_id.clone()
    };
    let selected = selected_pins(&journal, &old, request)?;
    let local_request = proto::WriteRequest {
        schema_version: 1,
        card_id,
        draft_id: format!("windows-draft-{identity}"),
        operation_id: format!("windows-draft-import-{identity}"),
        source_kind: if local.is_some() { 0 } else { 1 },
        source_revision: local.as_ref().map_or(0, |value| value.summary().revision),
        values: Some(values),
        assets: selected
            .iter()
            .filter_map(|pin| pin.selection.clone())
            .collect(),
        ..Default::default()
    };
    if local.is_none()
        && host
            .store_local()
            .card(&local_request.card_id)
            .map_err(err)?
            .is_some()
    {
        return Err("LibraryMigrationDraftIdentityConflict".into());
    }
    morrow_editor_draft_model::validate_request(&local_request)
        .map_err(|_| "LibraryMigrationDraftInvalid")?;
    for pin in &selected {
        source
            .stage_attachment(
                &journal_id,
                &editor_draft::attachment(pin)?,
                host.store_local_mut(),
                scratch,
            )
            .map_err(err)?;
    }
    let attachments = selected.len();
    editor_draft::import_windows_slot(
        host,
        proto::Slot {
            schema_version: 1,
            request: Some(local_request),
            generation: 1,
            active: true,
            source_card: local.map_or_else(Vec::new, |card| card.encode()),
            assets: selected,
            windows_import: Some(proto::WindowsImportOrigin {
                schema_version: 1,
                card_id: request.card_id.clone(),
                draft_id: request.draft_id.clone(),
                draft_generation: old.generation,
                source_revision: request.source_revision,
                independent_copy,
                ..Default::default()
            }),
            ..Default::default()
        },
    )?;
    tally.drafts += 1;
    tally.attachments += attachments;
    tally.copies += usize::from(independent_copy);
    Ok(())
}

pub(super) fn import(
    source: &DesktopSnapshotCards,
    host: &mut HostRuntime,
    scratch: &Path,
    audit: &LibraryAudit,
) -> Result<DraftTransfer> {
    let mut tally = DraftTransfer::default();
    let mut archives = BTreeMap::new();
    let mut failure = None;
    source
        .visit_cards(editor_draft_history::TYPE, |card| {
            if archives.len() >= editor_draft_history::MAX_ARCHIVED {
                return Err(Error::Limit);
            }
            let marker = WindowsArchive::read(&card).map_err(|_| Error::Integrity)?;
            if archives.insert(marker.journal_id(), marker).is_some() {
                return Err(Error::Integrity);
            }
            Ok(())
        })
        .map_err(|error| {
            if error == Error::Limit {
                "LibraryMigrationDraftHistoryLimit"
            } else {
                "LibraryMigrationDraftArchiveChanged"
            }
        })?;
    source
        .visit_cards(DRAFT_TYPE, |journal| {
            let archive = archives.remove(&journal.summary().id);
            import_one(source, host, journal, scratch, archive, &mut tally)
                .and_then(|_| super::seal_if_needed(host.store_local_mut(), audit).map_err(err))
                .map_err(|error| {
                    failure = Some(error);
                    Error::Integrity
                })
        })
        .map_err(|error| failure.unwrap_or_else(|| err(error)))?;
    if !archives.is_empty()
        || editor_draft_history::inventory(host)?.draft_count() != tally.archived
    {
        return Err("LibraryMigrationDraftArchiveChanged".into());
    }
    Ok(tally)
}
