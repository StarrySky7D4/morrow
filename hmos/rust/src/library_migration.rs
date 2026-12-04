//! Import application content and preferences under a new local identity.
use crate::library_appearance;
use crate::library_backup::{extract_database, read_manifest};
use crate::library_catalog::{LibraryKind, Selection, directory};
use crate::library_protection::{
    DATABASE, LibraryAudit, LibraryOwner, private_file_options, supports_protection,
};
use crate::{CardView, Result, err, hex, workspace::WORKSPACE_CARD_LIMIT};
use morrow_core::Error;
use morrow_core::audit::{TrustedLog, VerifyingKey};
use morrow_core::content::CardRecord;
use morrow_core::dispatch::HostRuntime;
use morrow_core::store::{DesktopSnapshotCards, Store};
use morrow_workbench_plugin::tasks_v2::{self, Baseline};
use serde::Serialize;
use sha2::{Digest, Sha256};
use std::fs::File;
use std::path::Path;

#[path = "library_draft_migration.rs"]
mod drafts;

const DESKTOP_IDEA: &str = "org.morrow.idea";

#[derive(Debug, Default, Serialize)]
pub(crate) struct TransferSummary {
    cards: usize,
    attachments: usize,
    drafts: usize,
    draft_copies: usize,
    draft_history: usize,
    archived_drafts: usize,
    appearance: bool,
    texture_needs_selection: bool,
    font_needs_selection: bool,
    music_preferences: bool,
    music_tracks: usize,
}

fn convert(card: CardRecord) -> morrow_core::Result<CardRecord> {
    let summary = card.summary();
    let body = card.body();
    let current = match summary.format_version {
        1 => {
            let base =
                Baseline::capture(&summary.id, summary.revision, &body).map_err(Error::Invalid)?;
            tasks_v2::migrate(&base, &summary.id, summary.revision, &summary.title, &body)
                .map_err(Error::Invalid)?
        }
        2 => body,
        _ => return Err(Error::UnsupportedVersion),
    };
    let imported = card.into_imported_card("idea", 2, current)?;
    let view = CardView::from_record(&imported).map_err(|_| Error::Integrity)?;
    if view.assets.len() != imported.attachments().len() {
        return Err(Error::Integrity);
    }
    Ok(imported)
}

fn seal_if_needed(store: &mut Store, audit: &LibraryAudit) -> morrow_core::Result<()> {
    let (pending, bytes) = store.pending_usage()?;
    if pending >= 32 || bytes >= 8 * 1024 * 1024 {
        audit.flush(store, 4).map_err(|_| Error::Integrity)?;
    }
    Ok(())
}

pub(crate) fn import_windows(
    root: &LibraryOwner,
    active: Option<&Path>,
    input: &mut File,
) -> Result<TransferSummary> {
    let mut selection = Selection::read(root)?;
    selection.require_no_pending(root, active)?;
    if !supports_protection() {
        return Err("LibraryProtectionUnavailable".into());
    }
    let manifest = read_manifest(input)?;
    if !manifest.protected_key.starts_with(b"MORROWK1") {
        return Err("LibraryMigrationWindowsBackupRequired".into());
    }
    let public_key: [u8; 32] = manifest
        .public_key
        .as_slice()
        .try_into()
        .map_err(|_| "LibraryBackupInvalid")?;
    let trust = TrustedLog {
        id: manifest.log_id.clone(),
        key: VerifyingKey::from_bytes(&public_key).map_err(|_| "LibraryBackupInvalid")?,
    };
    let staging = selection.stage(root, LibraryKind::WindowsImport)?;
    let scratch = tempfile::tempdir_in(directory(root)).map_err(err)?;
    let source_database = scratch.path().join("source.sqlite");
    extract_database(input, &manifest, &source_database)?;
    let source = DesktopSnapshotCards::open(&source_database, &trust).map_err(|error| {
        if error == Error::UnsupportedVersion {
            "LibraryMigrationSourceVersion"
        } else {
            "LibraryMigrationSourceInvalid"
        }
    })?;
    let database = staging.path().join(DATABASE);
    let owner = LibraryOwner::acquire(&database)?;
    let (mut store, audit) = owner.open()?;
    let audit = audit.ok_or("LibraryProtectionUnavailable")?;
    let mut summary = TransferSummary::default();
    let mut conversion_failed = false;
    source
        .visit_cards(DESKTOP_IDEA, |card| {
            if summary.cards >= WORKSPACE_CARD_LIMIT {
                return Err(Error::Limit);
            }
            let id = card.summary().id;
            // Convert before staging the attachments. The source retains the same
            // attachment IDs and bytes while the local type and revision change.
            let card = convert(card).inspect_err(|_| conversion_failed = true)?;
            summary.attachments += source.stage_attachments(&card, &mut store, scratch.path())?;
            let operation = format!("windows-import-{}", hex(&Sha256::digest(id.as_bytes())));
            store.create_local(&operation, &card)?;
            summary.cards += 1;
            seal_if_needed(&mut store, &audit)
        })
        .map_err(|error| {
            if conversion_failed {
                "LibraryMigrationCardIncompatible"
            } else if error == Error::Limit {
                "LibraryMigrationCardLimit"
            } else {
                "LibraryMigrationCopyFailed"
            }
        })?;
    let mut host = HostRuntime::new(store).map_err(err)?;
    let journals = drafts::import(&source, &mut host, scratch.path(), &audit)?;
    summary.drafts = journals.drafts;
    summary.draft_copies = journals.copies;
    summary.draft_history = journals.retired;
    summary.archived_drafts = journals.archived;
    summary.attachments += journals.attachments;
    (summary.appearance, summary.texture_needs_selection, summary.font_needs_selection) =
        library_appearance::import(&source, host.store_local_mut())?;
    if let Some(count) = crate::music_windows::import(&source, host.store_local_mut())? {
        summary.music_preferences = true;
        summary.music_tracks = count;
    }
    if summary.cards == 0 && summary.drafts == 0 && summary.draft_history == 0 && !summary.appearance {
        return Err("LibraryMigrationNoCards".into());
    }
    audit.flush(host.store_local_mut(), 8)?;
    if host.store_local().pending_usage().map_err(err)?.0 != 0 {
        return Err("LibraryBackupSealingPending".into());
    }
    let trust = audit.trust().clone();
    drop(host);
    drop(owner);
    drop(Store::open_read_only_audited(&database, trust.clone()).map_err(err)?);
    private_file_options()
        .read(true)
        .write(true)
        .open(database)
        .and_then(|file| file.sync_all())
        .map_err(err)?;
    selection.register(
        root,
        staging,
        LibraryKind::WindowsImport,
        String::new(),
        trust,
    )?;
    Ok(summary)
}
