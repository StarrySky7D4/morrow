//! Maintenance for retired development drafts. Original journals and their
//! audited operations stay addressable after moving out of daily accounting.
use crate::{
    Engine, Reply, Request, Result, draft_bridge, editor_draft as draft,
    editor_draft_staging as staging, editor_intent as intent, err, file_stream::FileMetadata, hex,
    unhex,
};
use morrow_core::{
    content::CardRecord,
    dispatch::HostRuntime,
    lifecycle::GrantKind,
    transaction::{self, Lookup},
};
use prost::Message;
use serde::{
    Deserialize, Serialize, Serializer,
    ser::{Error as _, SerializeSeq},
};
use serde_json::json;
use sha2::{Digest, Sha256};
use std::{
    collections::{BTreeMap, BTreeSet},
    io::Write,
};

const PREFIX: &str = "morrow-host-editor-history-";
pub(crate) const TYPE: &str = "org.morrow.host.editor-history";
const TITLE: &str = "Archived editor draft";
pub(crate) const MAX_ARCHIVED: usize = 4096;
pub(crate) const MAX_ARCHIVED_AUXILIARY: usize = 4096;
const MAX_ARCHIVED_BYTES: u64 = 64 * 1024 * 1024;
const MAX_AUXILIARY_SCAN_BYTES: u64 = 192 * 1024 * 1024;
const PAGE_ROWS: usize = 16;

#[derive(Clone, PartialEq, Message)]
struct Marker {
    #[prost(uint32, tag = "1")]
    version: u32,
    #[prost(string, tag = "2")]
    card_id: String,
    #[prost(string, tag = "3")]
    draft_id: String,
    #[prost(uint64, tag = "4")]
    generation: u64,
    #[prost(bytes = "vec", tag = "5")]
    request_sha256: Vec<u8>,
    #[prost(bytes = "vec", tag = "6")]
    slot_sha256: Vec<u8>,
    #[prost(string, tag = "7")]
    operation: String,
    #[prost(uint64, tag = "8")]
    retained_bytes: u64,
    #[prost(uint32, tag = "9")]
    auxiliary_count: u32,
    #[prost(bytes = "vec", tag = "10")]
    auxiliary_sha256: Vec<u8>,
}

#[derive(Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Serialize)]
#[serde(rename_all = "snake_case")]
pub(crate) enum AuxiliaryKind {
    Import,
    Decision,
    BusinessIntent,
}

struct Auxiliary {
    id: String,
    kind: AuxiliaryKind,
    closed: bool,
    bytes: u64,
    digest: [u8; 32],
}

struct Binding {
    bytes: u64,
    digest: Vec<u8>,
}

#[derive(Default)]
pub(crate) struct Inventory {
    markers: BTreeMap<String, Marker>,
    auxiliary: BTreeMap<String, AuxiliaryKind>,
    bytes: u64,
}

impl Inventory {
    pub(crate) fn draft_count(&self) -> usize {
        self.markers.len()
    }
    pub(crate) fn contains(&self, id: &str) -> bool {
        self.markers.contains_key(id) || self.auxiliary.contains_key(id)
    }
    pub(crate) fn auxiliary_count(&self, kind: AuxiliaryKind) -> usize {
        self.auxiliary
            .values()
            .filter(|value| **value == kind)
            .count()
    }
}

#[derive(Clone, Debug, Deserialize, Serialize)]
#[serde(deny_unknown_fields)]
pub(crate) struct Proof {
    card_id: String,
    draft_id: String,
    generation: String,
    request_sha256: String,
    archive_operation: String,
}

#[derive(Default, Deserialize)]
#[serde(default, deny_unknown_fields)]
pub(crate) struct Command {
    cursor: String,
    proof: Option<Proof>,
    operation: String,
}

#[derive(Debug, Serialize)]
struct Row {
    #[serde(flatten)]
    proof: Proof,
    title: String,
    preview: String,
    #[serde(skip_serializing_if = "Option::is_none")]
    windows_history: Option<bool>,
}

#[derive(Debug, Serialize)]
struct Page {
    rows: Vec<Row>,
    next_cursor: String,
    daily_count: usize,
    archived_count: usize,
}

#[derive(Debug, Serialize)]
pub(crate) struct View {
    page: Option<Page>,
    archive_operation: String,
    blocked: bool,
}

fn archive_key(card: &str, draft_id: &str) -> String {
    draft::key(card, draft_id).replacen(draft::PREFIX, PREFIX, 1)
}

fn visit(
    host: &HostRuntime,
    prefix: &str,
    limit: usize,
    mut read: impl FnMut(CardRecord) -> Result<()>,
) -> Result<()> {
    let mut after = prefix.to_string();
    let mut count = 0;
    loop {
        let ids = host.store_local().card_ids_local(&after, 32).map_err(err)?;
        for id in &ids {
            if !id.starts_with(prefix) {
                return Ok(());
            }
            count += 1;
            if count > limit {
                return Err("DraftHistoryInventoryLimit".into());
            }
            read(
                host.store_local()
                    .card(id)
                    .map_err(err)?
                    .ok_or("DraftHistoryRecordMissing")?,
            )?;
        }
        if ids.len() < 32 {
            return Ok(());
        }
        after = ids.last().ok_or("DraftHistoryCursorMissing")?.clone();
    }
}

fn auxiliary_for(
    host: &HostRuntime,
    scopes: &BTreeSet<String>,
) -> Result<BTreeMap<String, Vec<Auxiliary>>> {
    let mut inventory = BTreeMap::<String, Vec<Auxiliary>>::new();
    let mut scanned = 0u64;
    for (kind, prefix) in [
        (AuxiliaryKind::Import, staging::PREFIX),
        (AuxiliaryKind::Decision, staging::decision::PREFIX),
        (AuxiliaryKind::BusinessIntent, intent::PREFIX),
    ] {
        visit(
            host,
            prefix,
            MAX_ARCHIVED_AUXILIARY + draft::MAX_JOURNALS,
            |card| {
                let (owner, draft_id, closed) = match kind {
                    AuxiliaryKind::Import => {
                        let slot = staging::validate_journal(&card).map_err(err)?;
                        (slot.card_id, slot.draft_id, slot.entries.is_empty())
                    }
                    AuxiliaryKind::Decision => {
                        staging::decision::archive_scope(host, &card).map_err(err)?
                    }
                    AuxiliaryKind::BusinessIntent => intent::archive_scope(host, &card)?,
                };
                let encoded = card.encode();
                scanned = scanned
                    .checked_add(encoded.len() as u64)
                    .ok_or("DraftHistoryAuxiliaryOverflow")?;
                if scanned > MAX_AUXILIARY_SCAN_BYTES {
                    return Err("DraftHistoryAuxiliaryScanLimit".into());
                }
                let id = draft::key(&owner, &draft_id);
                if scopes.contains(&id) {
                    inventory.entry(id).or_default().push(Auxiliary {
                        id: card.summary().id,
                        kind,
                        closed,
                        bytes: encoded.len() as u64,
                        digest: Sha256::digest(encoded).into(),
                    });
                }
                Ok(())
            },
        )?;
    }
    for records in inventory.values_mut() {
        records.sort_by(|left, right| left.id.cmp(&right.id));
    }
    Ok(inventory)
}

fn binding(records: &[Auxiliary]) -> Result<Binding> {
    let mut hash = Sha256::new();
    hash.update(b"morrow.hmos.editor-history-auxiliary.v1\0");
    let mut bytes = 0u64;
    for record in records {
        if !record.closed {
            return Err("DraftHistoryAuxiliaryOpen".into());
        }
        hash.update([match record.kind {
            AuxiliaryKind::Import => 0,
            AuxiliaryKind::Decision => 1,
            AuxiliaryKind::BusinessIntent => 2,
        }]);
        hash.update((record.id.len() as u64).to_le_bytes());
        hash.update(record.id.as_bytes());
        hash.update(record.bytes.to_le_bytes());
        hash.update(record.digest);
        bytes = bytes
            .checked_add(record.bytes)
            .ok_or("DraftHistoryArchiveBytesOverflow")?;
    }
    Ok(Binding {
        bytes,
        digest: hash.finalize().to_vec(),
    })
}

pub(crate) fn is_marker(card: &CardRecord) -> bool {
    let summary = card.summary();
    summary.id.starts_with(PREFIX) || summary.type_id == TYPE
}

fn decode_marker(card: &CardRecord, windows: bool) -> Result<Marker> {
    let body = card.body();
    if body.len() > 2048 {
        return Err("DraftHistoryMarkerBytesLimit".into());
    }
    let marker = Marker::decode(body.as_slice()).map_err(err)?;
    draft::identity(&marker.card_id, &marker.draft_id, &marker.operation)?;
    let summary = card.summary();
    let auxiliary_shape = match marker.version {
        1 if windows => marker.auxiliary_count == 0 && marker.auxiliary_sha256.is_empty(),
        2 => {
            marker.auxiliary_sha256.len() == 32
                && marker.auxiliary_count as usize <= MAX_ARCHIVED_AUXILIARY
        }
        _ => false,
    };
    if !auxiliary_shape
        || marker.encode_to_vec() != body
        || marker.generation == 0
        || (windows && marker.generation < 2)
        || marker.request_sha256.len() != 32
        || marker.slot_sha256.len() != 32
        || summary.revision != 1
        || summary.id != archive_key(&marker.card_id, &marker.draft_id)
        || summary.type_id != TYPE
        || summary.title != TITLE
        || summary.format_version != 1
        || !summary.preview_text.is_empty()
        || !card.attachments().is_empty()
    {
        return Err("DraftHistoryMarkerChanged".into());
    }
    Ok(marker)
}

pub(crate) fn validate_marker(card: &CardRecord) -> Result<()> {
    decode_marker(card, false).map(|_| ())
}

#[cfg(any(unix, test))]
pub(crate) struct WindowsArchive {
    marker: Marker,
    digest: Vec<u8>,
}

#[cfg(any(unix, test))]
impl WindowsArchive {
    pub(crate) fn read(card: &CardRecord) -> Result<Self> {
        Ok(Self {
            marker: decode_marker(card, true)?,
            digest: Sha256::digest(card.encode()).to_vec(),
        })
    }

    pub(crate) fn journal_id(&self) -> String {
        draft::key(&self.marker.card_id, &self.marker.draft_id)
    }

    pub(crate) fn verify(
        self,
        journal: &CardRecord,
        generation: u64,
        request: &[u8],
    ) -> Result<Vec<u8>> {
        let retained = journal.encode().len() as u64;
        if self.journal_id() != journal.summary().id
            || self.marker.generation != generation
            || !journal.attachments().is_empty()
            || self.marker.request_sha256 != Sha256::digest(request).as_slice()
            || self.marker.slot_sha256 != Sha256::digest(journal.body()).as_slice()
            || self.marker.retained_bytes < retained
            || self.marker.retained_bytes > MAX_ARCHIVED_BYTES
            || (self.marker.auxiliary_count == 0 && self.marker.retained_bytes != retained)
        {
            return Err("LibraryMigrationDraftArchiveChanged".into());
        }
        Ok(self.digest)
    }
}

fn source(host: &HostRuntime, proof: &Proof) -> Result<(CardRecord, draft::DraftRecord)> {
    let generation = draft_bridge::number(&proof.generation)?;
    if generation == 0 || unhex(&proof.request_sha256)?.len() != 32 {
        return Err("DraftHistoryProofInvalid".into());
    }
    let record =
        draft::read(host, &proof.card_id, &proof.draft_id)?.ok_or("DraftHistoryMissing")?;
    let request = record.slot.request.as_ref().ok_or("DraftRequestMissing")?;
    if record.current_active
        || record.slot.active
        || (generation == 1 && draft::windows_history_origin(&record.slot).is_none())
        || record.current_generation != generation
        || draft::request_sha256(request) != proof.request_sha256
    {
        return Err("DraftHistorySnapshotChanged".into());
    }
    let stored = host
        .store_local()
        .card(&draft::key(&proof.card_id, &proof.draft_id))
        .map_err(err)?
        .ok_or("DraftHistoryMissing")?;
    if stored.summary().revision != generation
        || !stored.attachments().is_empty()
        || stored.body() != record.slot.encode_to_vec()
    {
        return Err("DraftHistorySnapshotChanged".into());
    }
    Ok((stored, record))
}

pub(crate) fn inventory(host: &HostRuntime) -> Result<Inventory> {
    let mut result = Inventory::default();
    let mut candidates = Vec::new();
    visit(host, PREFIX, MAX_ARCHIVED, |card| {
        let marker = decode_marker(&card, false)?;
        candidates.push((card, marker));
        Ok(())
    })?;
    if candidates.is_empty() {
        return Ok(result);
    }
    let keys = candidates
        .iter()
        .map(|(_, marker)| draft::key(&marker.card_id, &marker.draft_id))
        .collect();
    let auxiliary = auxiliary_for(host, &keys)?;
    for (card, marker) in candidates {
        let id = draft::key(&marker.card_id, &marker.draft_id);
        let proof = Proof {
            card_id: marker.card_id.clone(),
            draft_id: marker.draft_id.clone(),
            generation: marker.generation.to_string(),
            request_sha256: hex(&marker.request_sha256),
            archive_operation: marker.operation.clone(),
        };
        let (original, record) = source(host, &proof)?;
        let records = auxiliary.get(&id).map_or(&[][..], Vec::as_slice);
        let bound = binding(records)?;
        let bytes = (original.encode().len() as u64)
            .checked_add(bound.bytes)
            .ok_or("DraftHistoryArchiveBytesOverflow")?;
        let (commit, receipt) = host
            .store_local()
            .operation_commit(&card.summary().id, &marker.operation)
            .map_err(err)?
            .ok_or("DraftHistoryArchiveReceiptMissing")?;
        if receipt.revision != 1
            || !matches!(transaction::decode_command(&commit.command).map_err(err)?.action,
            Some(transaction::proto::command::Action::CreateCard(ref raw)) if *raw == card.encode())
            || Sha256::digest(record.slot.encode_to_vec()).as_slice() != marker.slot_sha256
            || marker.retained_bytes != bytes
            || marker.auxiliary_count as usize != records.len()
            || marker.auxiliary_sha256 != bound.digest
        {
            return Err("DraftHistoryArchiveReceiptChanged".into());
        }
        result.bytes = result
            .bytes
            .checked_add(bytes)
            .and_then(|n| n.checked_add(card.encode().len() as u64))
            .ok_or("DraftHistoryArchiveBytesOverflow")?;
        for entry in records {
            if result
                .auxiliary
                .insert(entry.id.clone(), entry.kind)
                .is_some()
            {
                return Err("DraftHistoryAuxiliaryIdentityChanged".into());
            }
        }
        if result.bytes > MAX_ARCHIVED_BYTES
            || result.auxiliary.len() > MAX_ARCHIVED_AUXILIARY
            || result.markers.insert(id, marker).is_some()
        {
            return Err("DraftHistoryArchiveCapacity".into());
        }
    }
    Ok(result)
}

fn archive_operation<'a>(archive: &'a Inventory, proof: &Proof) -> &'a str {
    archive
        .markers
        .get(&draft::key(&proof.card_id, &proof.draft_id))
        .map_or("", |marker| marker.operation.as_str())
}

fn verify_archive_selection(archive: &Inventory, proof: &Proof) -> Result<()> {
    if archive_operation(archive, proof) != proof.archive_operation {
        return Err("DraftHistorySnapshotChanged".into());
    }
    Ok(())
}

fn list(host: &HostRuntime, archive: &Inventory, cursor: &str) -> Result<Page> {
    let slots = draft::all_draft_metadata(host)?;
    if !cursor.is_empty()
        && !slots.iter().any(|slot| {
            !slot.active
                && slot
                    .request
                    .as_ref()
                    .is_some_and(|r| draft::key(&r.card_id, &r.draft_id) == cursor)
        })
    {
        return Err("DraftHistoryCursorInvalid".into());
    }
    let intents = intent::all(host)?;
    let daily_count = slots
        .len()
        .checked_sub(archive.draft_count())
        .ok_or("DraftHistoryAccountingChanged")?
        + intents
            .len()
            .checked_sub(archive.auxiliary_count(AuxiliaryKind::BusinessIntent))
            .ok_or("DraftHistoryAccountingChanged")?;
    let mut rows = Vec::new();
    let mut next_cursor = String::new();
    for slot in slots.iter().filter(|slot| !slot.active) {
        let request = slot.request.as_ref().ok_or("DraftRequestMissing")?;
        let id = draft::key(&request.card_id, &request.draft_id);
        if id.as_str() <= cursor {
            continue;
        }
        if rows.len() == PAGE_ROWS {
            next_cursor = rows
                .last()
                .map(|row: &Row| draft::key(&row.proof.card_id, &row.proof.draft_id))
                .unwrap_or_default();
            break;
        }
        let values = request.values.as_ref().ok_or("DraftValuesMissing")?;
        rows.push(Row {
            proof: Proof {
                card_id: request.card_id.clone(),
                draft_id: request.draft_id.clone(),
                generation: slot.generation.to_string(),
                request_sha256: draft::request_sha256(request),
                archive_operation: archive
                    .markers
                    .get(&id)
                    .map_or_else(String::new, |marker| marker.operation.clone()),
            },
            title: values
                .title
                .as_ref()
                .ok_or("DraftTitleMissing")?
                .text
                .chars()
                .take(128)
                .collect(),
            preview: values
                .description
                .as_ref()
                .ok_or("DraftDescriptionMissing")?
                .text
                .chars()
                .take(256)
                .collect(),
            windows_history: draft::windows_history_origin(slot).map(|_| true),
        });
    }
    Ok(Page {
        rows,
        next_cursor,
        daily_count,
        archived_count: archive.draft_count(),
    })
}

fn related(host: &HostRuntime, proof: &Proof) -> Result<Vec<Auxiliary>> {
    let id = draft::key(&proof.card_id, &proof.draft_id);
    Ok(auxiliary_for(host, &BTreeSet::from([id.clone()]))?
        .remove(&id)
        .unwrap_or_default())
}

fn archive_card(
    original: &CardRecord,
    slot: &draft::proto::Slot,
    operation: &str,
    records: &[Auxiliary],
) -> Result<(CardRecord, u64)> {
    let request = slot.request.as_ref().ok_or("DraftRequestMissing")?;
    let bound = binding(records)?;
    let retained_bytes = (original.encode().len() as u64)
        .checked_add(bound.bytes)
        .ok_or("DraftHistoryArchiveBytesOverflow")?;
    let marker = Marker {
        version: 2,
        card_id: request.card_id.clone(),
        draft_id: request.draft_id.clone(),
        generation: slot.generation,
        request_sha256: Sha256::digest(request.encode_to_vec()).to_vec(),
        slot_sha256: Sha256::digest(slot.encode_to_vec()).to_vec(),
        operation: operation.into(),
        retained_bytes,
        auxiliary_count: records.len().try_into().map_err(err)?,
        auxiliary_sha256: bound.digest,
    };
    let key = archive_key(&request.card_id, &request.draft_id);
    let card = CardRecord::new(&key, TYPE, 1, TITLE, marker.encode_to_vec()).map_err(err)?;
    let bytes = retained_bytes
        .checked_add(card.encode().len() as u64)
        .ok_or("DraftHistoryArchiveBytesOverflow")?;
    Ok((card, bytes))
}

fn archive_usage(count: usize, bytes: u64, added: u64) -> Result<u64> {
    if count >= MAX_ARCHIVED {
        return Err("DraftHistoryArchiveCapacity".into());
    }
    bytes
        .checked_add(added)
        .filter(|total| *total <= MAX_ARCHIVED_BYTES)
        .ok_or_else(|| "DraftHistoryArchiveCapacity".into())
}

/// Used only while populating a new unpublished library with verified snapshots.
#[cfg(any(unix, test))]
pub(crate) fn import_windows_archive(
    host: &mut HostRuntime,
    slot: &draft::proto::Slot,
    archived_count: usize,
    archived_bytes: u64,
) -> Result<u64> {
    if draft::windows_history_origin(slot).is_none_or(|origin| origin.archive_sha256.len() != 32) {
        return Err("LibraryMigrationDraftArchiveChanged".into());
    }
    let request = slot.request.as_ref().ok_or("DraftRequestMissing")?;
    let operation = format!("archive-{}", request.operation_id);
    let proof = Proof {
        card_id: request.card_id.clone(),
        draft_id: request.draft_id.clone(),
        generation: slot.generation.to_string(),
        request_sha256: draft::request_sha256(request),
        archive_operation: String::new(),
    };
    let (original, record) = source(host, &proof)?;
    if &record.slot != slot {
        return Err("LibraryMigrationDraftArchiveChanged".into());
    }
    let (archived, added_bytes) = archive_card(&original, slot, &operation, &[])?;
    let total = archive_usage(archived_count, archived_bytes, added_bytes)?;
    host.store_local_mut()
        .create_local(&operation, &archived)
        .map_err(err)?;
    Ok(total)
}

fn archive(
    engine: &mut Engine,
    current: &Inventory,
    proof: &Proof,
    operation: &str,
    original: &CardRecord,
    record: &draft::DraftRecord,
    records: &[Auxiliary],
) -> Result<String> {
    draft::identity(&proof.card_id, &proof.draft_id, operation)?;
    let existing = archive_operation(current, proof);
    if !existing.is_empty() {
        if existing == operation {
            engine.effect = "committed";
            return Ok(existing.into());
        }
        return Err("DraftHistoryArchiveOperationChanged".into());
    }
    verify_archive_selection(current, proof)?;
    if !matches!(
        engine.host.store_local().lookup(operation).map_err(err)?,
        Lookup::Absent
    ) {
        return Err("DraftHistoryArchiveOperationUsed".into());
    }
    let (archived, added_bytes) = archive_card(original, &record.slot, operation, records)?;
    archive_usage(current.draft_count(), current.bytes, added_bytes)?;
    if current.auxiliary.len() + records.len() > MAX_ARCHIVED_AUXILIARY {
        return Err("DraftHistoryArchiveCapacity".into());
    }
    let key = archived.summary().id;
    let start = engine.start;
    let clock = || {
        u64::try_from(start.elapsed().as_millis())
            .unwrap_or(u64::MAX - 1)
            .saturating_add(1)
    };
    let mut connection = engine.host.connect().map_err(err)?;
    let result = (|| -> Result<()> {
        let tick = clock();
        engine
            .host
            .grant(
                &mut connection,
                GrantKind::CreateContent,
                &key,
                tick.saturating_add(30_000),
                tick,
            )
            .map_err(err)?;
        engine.effect = "unknown";
        let committed = engine
            .host
            .create_content(&connection, operation, &archived, clock);
        engine.commit_result(committed)?;
        Ok(())
    })();
    let disconnected = engine.host.disconnect(&connection).map_err(err);
    result?;
    disconnected?;
    Ok(operation.into())
}

pub(crate) fn execute(engine: &mut Engine, mut request: Request) -> Result<Reply> {
    let command = request
        .draft_history
        .take()
        .ok_or("DraftHistoryCommandRequired")?;
    if !crate::editor_business::route_is_empty(&request) {
        return Err("DraftHistoryOuterFields".into());
    }
    let current = inventory(&engine.host)?;
    let mut reply = Reply::empty(engine.effect);
    match request.action.as_str() {
        "draft_history_list" if command.proof.is_none() && command.operation.is_empty() => {
            reply.draft_history = Some(View {
                page: Some(list(&engine.host, &current, &command.cursor)?),
                archive_operation: String::new(),
                blocked: false,
            });
        }
        action @ ("draft_history_read" | "draft_history_archive") if command.cursor.is_empty() => {
            let proof = command.proof.ok_or("DraftHistoryProofRequired")?;
            let (original, record) = source(&engine.host, &proof)?;
            let records = related(&engine.host, &proof)?;
            let archived = if action == "draft_history_archive" {
                archive(
                    engine,
                    &current,
                    &proof,
                    &command.operation,
                    &original,
                    &record,
                    &records,
                )?
            } else {
                if !command.operation.is_empty() {
                    return Err("DraftHistoryUnexpectedOperation".into());
                }
                verify_archive_selection(&current, &proof)?;
                proof.archive_operation
            };
            reply.drafts.push(draft_bridge::View::from_record(record)?);
            reply.draft_history = Some(View {
                page: None,
                archive_operation: archived,
                blocked: records.iter().any(|record| !record.closed),
            });
            reply.effect = engine.effect;
        }
        _ => return Err("DraftHistoryUnsupportedAction".into()),
    }
    if serde_json::to_vec(&reply).map_err(err)?.len() > crate::LIMIT {
        return Err("DraftHistoryReplyBytesLimit".into());
    }
    Ok(reply)
}

struct AuxiliaryExport<'a> {
    host: &'a HostRuntime,
    records: &'a [Auxiliary],
}
impl Serialize for AuxiliaryExport<'_> {
    fn serialize<S: Serializer>(&self, serializer: S) -> std::result::Result<S::Ok, S::Error> {
        let mut sequence = serializer.serialize_seq(Some(self.records.len()))?;
        for item in self.records {
            let source = self
                .host
                .store_local()
                .card(&item.id)
                .map_err(S::Error::custom)?
                .ok_or_else(|| S::Error::custom("DraftHistoryAuxiliaryMissing"))?
                .encode();
            if source.len() as u64 != item.bytes
                || Sha256::digest(&source).as_slice() != item.digest
            {
                return Err(S::Error::custom("DraftHistoryAuxiliaryChanged"));
            }
            sequence.serialize_element(
                &json!({ "kind": item.kind, "journal_id": item.id, "closed": item.closed,
                "bytes": item.bytes.to_string(), "sha256": hex(&item.digest),
                "canonical_card_protobuf_hex": hex(&source), "replay_authority": false }),
            )?;
        }
        sequence.end()
    }
}

#[derive(Serialize)]
struct Export<'a> {
    format: &'static str,
    #[serde(flatten)]
    proof: &'a Proof,
    active: bool,
    slot_sha256: String,
    #[serde(skip_serializing_if = "Option::is_none")]
    windows_history: Option<draft_bridge::WindowsHistoryOrigin>,
    values: draft_bridge::Values,
    attachments: Vec<serde_json::Value>,
    released_blobs_included: bool,
    capture_authority: bool,
    business_replay_authority: bool,
    canonical_slot_protobuf_hex: String,
    auxiliary_journals: AuxiliaryExport<'a>,
}

pub(crate) fn export_to(
    host: &HostRuntime,
    mut request: Request,
    writer: &mut impl Write,
) -> Result<FileMetadata> {
    let command = request
        .draft_history
        .take()
        .ok_or("DraftHistoryCommandRequired")?;
    if !crate::editor_business::route_is_empty(&request)
        || !command.cursor.is_empty()
        || !command.operation.is_empty()
    {
        return Err("DraftHistoryOuterFields".into());
    }
    let proof = command.proof.ok_or("DraftHistoryProofRequired")?;
    verify_archive_selection(&inventory(host)?, &proof)?;
    let (_, record) = source(host, &proof)?;
    let records = related(host, &proof)?;
    let slot = record.slot;
    let request = slot.request.as_ref().ok_or("DraftRequestMissing")?;
    let canonical = slot.encode_to_vec();
    let document = Export {
        format: "morrow.hmos.retired-editor-draft.v1", proof: &proof, active: false,
        slot_sha256: hex(&Sha256::digest(&canonical)),
        windows_history: draft_bridge::WindowsHistoryOrigin::from_slot(&slot),
        values: draft_bridge::Values::from(request.values.as_ref().ok_or("DraftValuesMissing")?),
        attachments: slot.assets.iter().map(|pin| json!({ "name": pin.display_name, "media_type": pin.media_type,
            "bytes": pin.byte_length.to_string(), "sha256": hex(&pin.sha256),
            "selection": pin.selection.as_ref().map(|asset| json!({"asset_id":asset.asset_id, "origin":asset.origin, "aliases":asset.aliases})) })).collect(),
        released_blobs_included: false, capture_authority: false, business_replay_authority: false,
        canonical_slot_protobuf_hex: hex(&canonical), auxiliary_journals: AuxiliaryExport { host, records: &records },
    };
    let mut output =
        crate::file_stream::DigestWriter::new(writer, morrow_core::attachment::MAX_BLOB_BYTES);
    serde_json::to_writer_pretty(&mut output, &document).map_err(err)?;
    output.finish()
}
