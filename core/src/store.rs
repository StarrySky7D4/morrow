//! Shared single-database storage with native and explicitly selected OPFS adapters. Only a trusted host owns Store and HostPolicy.
//! SQLite pages/indices are engine-owned; business payloads are Protobuf + LZ4.
use crate::{
    Error, Result,
    content::CardRecord,
    envelope, identity,
    runtime::RenameRequest,
    transaction::{self, Lookup, Receipt},
};
use rusqlite::{Connection, OptionalExtension, TransactionBehavior, params};
use std::path::Path;
#[cfg(target_os = "windows")]
mod activation;
#[cfg(target_os = "windows")]
pub use activation::ActivationCandidate;
mod binding;
// The history schema, verification and journal accounting are shared with OPFS.
mod changes_history;
mod changes_metadata;
#[cfg(target_os = "linux")]
mod linux_protected;
#[cfg(not(target_arch = "wasm32"))]
pub use changes_metadata::{
    ChangesBatch, ChangesBudget, ChangesStart, ChangesStoreBinding, ChangesWindow,
};
mod agent_ledger;
pub use agent_ledger::MAX_RECORDS as MAX_AGENT_LEDGER_RECORDS;
pub use agent_ledger::{AgentLedgerMutation, MAX_MUTATIONS as MAX_AGENT_LEDGER_MUTATIONS};
mod channel_journal;
pub use channel_journal::{
    ChannelAckReceipt, ChannelCheckpoint, ChannelCommit, MAX_CHANNEL_RECEIPTS,
};
mod card_snapshot;
pub use card_snapshot::{CardPage, CardReadSnapshot, Census, FrozenCard, ReadPoint};
mod blob_stage;
mod blob_upload_journal;
mod blobs;
#[cfg(not(target_arch = "wasm32"))]
pub use blob_stage::BlobStageStoreBinding;
mod connection;
mod evidence;
mod evidence_chunks;
mod integrity;
mod io_history;
mod io_intent;
mod open_verification;
pub use io_intent::IoIntentReservation;
mod io_evidence;
mod outbound_authority;
pub use outbound_authority::OutboundAuthorityPage;
mod tls_identity;
pub use tls_identity::{MAX_RECORDS as MAX_TLS_IDENTITIES, TlsIdentityPage};
mod service_authority;
pub use service_authority::ServiceAuthorityPage;
mod service_authority_lock;
mod service_config;
pub use service_config::ServiceConfigPage;
mod file_content;
mod file_content_receipt;
mod file_mutation;
mod file_mutation_discovery;
pub use file_mutation_discovery::{
    FileMutationPlanCheckpoint, FileMutationPlanCursor, FileMutationPlanPage,
    MAX_FILE_MUTATION_PLAN_BYTES, MAX_FILE_MUTATION_PLAN_MATERIAL_BYTES,
    MAX_FILE_MUTATION_PLAN_READ_BYTES_PER_CANDIDATE, MAX_FILE_MUTATION_PLAN_SCAN_LIMIT,
};
mod service_request;
pub use binding::{AuditBinding, AuditBindingState};
pub use io_evidence::IoMaterialReservation;
pub use service_authority_lock::{
    AgentLedgerOwnerLease, ServiceAuthorityControl, ServiceAuthorityLease, ServiceAuthorityResource,
};
mod read_archive;
mod read_archive_budget;
mod read_archive_cursor;
mod read_archive_retention;
pub use read_archive_cursor::{ArchivePage, MAX_ARCHIVE_PAGE_BYTES, ReadArchiveCursor};
mod read_capture;
mod read_journal;
mod records;
mod seals;
const APPLICATION_ID: i64 = 0x4d4f5252;
const BASE_SCHEMA: &str = "CREATE TABLE cards (id TEXT PRIMARY KEY, payload BLOB NOT NULL) STRICT;
                CREATE TABLE operations (id TEXT PRIMARY KEY, card_id TEXT NOT NULL, object_kind INTEGER NOT NULL DEFAULT 0, payload BLOB NOT NULL) STRICT;
                CREATE INDEX operation_card ON operations(card_id);
                CREATE TABLE outbox (sequence INTEGER PRIMARY KEY AUTOINCREMENT, id TEXT UNIQUE NOT NULL REFERENCES operations(id), payload BLOB NOT NULL) STRICT;
                PRAGMA application_id=1297044050; PRAGMA user_version=4;";
/// Latest supported persistent Store schema; historical feature floors stay fixed.
pub const SCHEMA_VERSION: i64 = 28;
#[derive(Clone, Copy)]
pub struct EventBudget {
    pub max_count: u32,
    pub max_bytes: u64,
}
impl Default for EventBudget {
    fn default() -> Self {
        Self {
            max_count: 1024,
            max_bytes: 64 * 1024 * 1024,
        }
    }
}
pub struct Store {
    connection: Connection,
    service_authority_coordinator: service_authority_lock::ServiceAuthorityCoordinator,
    budget: EventBudget,
    retention_budget: crate::read_archive::RetentionBudget,
    audit_trust: Option<crate::audit::TrustedLog>,
    snapshot_origin: Option<std::path::PathBuf>,
    snapshot_identity: std::sync::Arc<()>,
    changes_liveness: std::sync::Arc<()>,
}
fn sql<T>(value: rusqlite::Result<T>) -> Result<T> {
    value.map_err(|error| {
        #[cfg(all(target_arch = "wasm32", feature = "web-test-hooks"))]
        web_boundary(&format!("sqlite-error:{error:?}"));
        #[cfg(test)]
        eprintln!("SQLITE-ERROR-DEBUG: {error:?}");
        match error.sqlite_error_code() {
            Some(rusqlite::ErrorCode::DiskFull) => Error::StorageFull,
            Some(rusqlite::ErrorCode::DatabaseBusy | rusqlite::ErrorCode::DatabaseLocked) => {
                Error::StorageBusy
            }
            _ => Error::Storage,
        }
    })
}
// Failpoints are excluded from default production builds and require an explicit feature.
#[cfg(all(target_arch = "wasm32", feature = "web-test-hooks"))]
#[wasm_bindgen::prelude::wasm_bindgen]
extern "C" {
    #[wasm_bindgen::prelude::wasm_bindgen(js_name=__morrowFaultBoundary)]
    fn web_boundary(name: &str);
}
fn boundary(_name: &str) {
    #[cfg(all(target_arch = "wasm32", feature = "web-test-hooks"))]
    web_boundary(_name);
    #[cfg(feature = "fault-injection")]
    if std::env::var("MORROW_TEST_CRASH_AT").as_deref() == Ok(_name) {
        // No stack unwinding or connection drop; tests recover in a fresh process.
        std::process::exit(86);
    }
}
fn blob(connection: &Connection, query: &str, id: &str, limit: usize) -> Result<Option<Vec<u8>>> {
    let mut statement = sql(connection.prepare(query))?;
    prepared_blob(&mut statement, id, limit)
}
fn prepared_blob(
    statement: &mut rusqlite::Statement<'_>,
    id: &str,
    limit: usize,
) -> Result<Option<Vec<u8>>> {
    with_prepared_blob(statement, id, limit, |bytes| Ok(bytes.to_vec()))
}
fn with_prepared_blob<T>(
    statement: &mut rusqlite::Statement<'_>,
    id: &str,
    limit: usize,
    decode: impl FnOnce(&[u8]) -> Result<T>,
) -> Result<Option<T>> {
    // Borrow only for the current row. Keep decoder errors separate from SQL errors.
    sql(statement
        .query_row([id], |row| {
            let bytes = row.get_ref(0)?.as_blob()?;
            Ok(if bytes.len() > limit {
                Err(Error::Limit)
            } else {
                decode(bytes)
            })
        })
        .optional())?
    .transpose()
}
/// Single shared logical capacity entry for every outbox writer. Pre-dispatch
/// IO intent reservations and stored/protected IO material reduce the room
/// other events may consume, so a dispatched operation can never be crowded
/// out by later writes. This is a logical quota; SQLite reporting DiskFull
/// still maps to StorageFull.
pub(super) fn event_room(c: &Connection, budget: EventBudget, incoming_bytes: u64) -> Result<()> {
    capacity_room(c, budget, incoming_bytes, true)
}
/// Material admission consumes bytes but creates no outbox event.
pub(super) fn byte_room(c: &Connection, budget: EventBudget, incoming_bytes: u64) -> Result<()> {
    capacity_room(c, budget, incoming_bytes, false)
}
fn capacity_room(
    c: &Connection,
    budget: EventBudget,
    incoming_bytes: u64,
    event: bool,
) -> Result<()> {
    let (count, bytes): (i64, i64) = sql(c.query_row(
        "SELECT count(*),coalesce(sum(length(payload)),0) FROM outbox",
        [],
        |r| Ok((r.get(0)?, r.get(1)?)),
    ))?;
    let (reserved_events, reserved_bytes) = io_intent::reservations(c)?;
    let material_bytes = u64::try_from(io_evidence::accounted(c)?).map_err(|_| Error::Integrity)?;
    if (event && count.saturating_add(reserved_events) >= i64::from(budget.max_count))
        || (bytes as u64)
            .saturating_add(reserved_bytes as u64)
            .saturating_add(material_bytes)
            .saturating_add(service_config::accounted(c)?)
            .saturating_add(service_authority::accounted(c)?)
            .saturating_add(outbound_authority::accounted(c)?)
            .saturating_add(tls_identity::accounted(c)?)
            .saturating_add(file_content::accounted(c)?)
            .saturating_add(channel_journal::accounted(c)?)
            .saturating_add(changes_history::accounted(c)?)
            .saturating_add(agent_ledger::accounted(c)?)
            .saturating_add(blob_stage::accounted(c)?)
            .saturating_add(blob_upload_journal::accounted(c)?)
            .saturating_add(incoming_bytes)
            > budget.max_bytes
    {
        return Err(Error::EventCapacity);
    }
    Ok(())
}
fn read_card(connection: &Connection, id: &str) -> Result<Option<CardRecord>> {
    let mut statement = sql(connection.prepare_cached("SELECT payload FROM cards WHERE id=?1"))?;
    let bytes = prepared_blob(&mut statement, id, envelope::MAX_CONTAINER_BYTES)?;
    bytes
        .map(|v| {
            let card = envelope::decode(&v)?;
            if card.summary().id != id {
                return Err(Error::Integrity);
            }
            Ok(card)
        })
        .transpose()
}
fn read_commit(connection: &Connection, id: &str) -> Result<Option<Vec<u8>>> {
    blob(
        connection,
        "SELECT payload FROM operations WHERE id=?1",
        id,
        transaction::MAX_EVENT_BYTES + transaction::MAX_EVENT_BYTES / 255 + 128,
    )
}
// A shared SQL routine never owns transaction control. Portable Store retains
// its original commit/drop policy; the protected adapter owns verified exits.
enum StoreMutation<T> {
    Commit(T),
    Unchanged(T),
}
fn lookup_connection(connection: &Connection, operation_id: &str) -> Result<Lookup> {
    identity(operation_id)?;
    match read_commit(connection, operation_id)? {
        Some(raw) => {
            let (_, receipt) = transaction::decode_commit(&raw)?;
            if receipt.operation_id != operation_id {
                return Err(Error::Integrity);
            }
            Ok(Lookup::Committed(receipt))
        }
        None => Ok(Lookup::Absent),
    }
}

fn lookup_for_card_connection(
    connection: &Connection,
    card_id: &str,
    operation_id: &str,
) -> Result<Lookup> {
    identity(card_id)?;
    identity(operation_id)?;
    let mut statement = sql(connection
        .prepare("SELECT payload FROM operations WHERE id=?1 AND card_id=?2 AND object_kind=0"))?;
    let value = sql(statement
        .query_row(params![operation_id, card_id], |row| {
            let bytes = row.get_ref(0)?.as_blob()?;
            Ok(
                if bytes.len()
                    <= transaction::MAX_EVENT_BYTES + transaction::MAX_EVENT_BYTES / 255 + 128
                {
                    Some(bytes.to_vec())
                } else {
                    None
                },
            )
        })
        .optional())?;
    match value {
        None => Ok(Lookup::Absent),
        Some(None) => Err(Error::Limit),
        Some(Some(bytes)) => {
            let (_, receipt) = transaction::decode_commit(&bytes)?;
            if receipt.card_id != card_id || receipt.operation_id != operation_id {
                return Err(Error::Integrity);
            }
            Ok(Lookup::Committed(receipt))
        }
    }
}

fn pending_usage_connection(connection: &Connection) -> Result<(u64, u64)> {
    let (events, bytes): (i64, i64) = sql(connection.query_row(
        "SELECT count(*),coalesce(sum(length(payload)),0) FROM outbox",
        [],
        |row| Ok((row.get(0)?, row.get(1)?)),
    ))?;
    Ok((
        u64::try_from(events).map_err(|_| Error::Integrity)?,
        u64::try_from(bytes).map_err(|_| Error::Integrity)?,
    ))
}

fn pending_connection(
    connection: &Connection,
    after_sequence: i64,
    limit: u32,
) -> Result<Vec<(i64, Vec<u8>)>> {
    if after_sequence < 0 || limit == 0 || limit > 128 {
        return Err(Error::Limit);
    }
    let mut statement = sql(connection.prepare(
            "SELECT sequence,CASE WHEN length(payload)<=?3 THEN payload ELSE NULL END FROM outbox WHERE sequence>?1 ORDER BY sequence LIMIT ?2",
        ))?;
    let mut rows = sql(statement.query(params![
        after_sequence,
        limit,
        crate::read_journal::MAX_CONTAINER_BYTES as i64
    ]))?;
    let mut result = Vec::new();
    let mut total = 0usize;
    while let Some(row) = sql(rows.next())? {
        let raw = sql(row.get_ref(1))?;
        if matches!(raw, rusqlite::types::ValueRef::Null) {
            return Err(Error::Limit);
        }
        let value = raw.as_blob().map_err(|_| Error::Integrity)?;
        total = total.checked_add(value.len()).ok_or(Error::Limit)?;
        if total > 32 * 1024 * 1024 {
            return Err(Error::Limit);
        }
        if value.starts_with(crate::file_content_receipt::MAGIC) {
            let receipt = crate::file_content_receipt::Receipt::decode(value)?;
            file_content_receipt::verify_operation(
                connection,
                &receipt.event_id(),
                receipt.subject(),
                value,
            )?;
        } else if value.starts_with(crate::io_intent::MAGIC) {
            let record = crate::io_intent::Record::decode(value)?;
            io_intent::verify_operation(
                connection,
                &record.event_id(),
                &record.command().subject,
                value,
            )?;
        } else if value.starts_with(crate::read_journal::MAGIC) {
            let version: i64 = sql(connection.query_row("PRAGMA user_version", [], |r| r.get(0)))?;
            if version < 11 {
                return Err(Error::UnsupportedVersion);
            }
            let observation = crate::read_journal::decode(value)?;
            if version < 12 && observation.data().schema_version >= 2 {
                return Err(Error::UnsupportedVersion);
            }
            read_archive::verify_observation(connection, &observation)?;
        } else if value.starts_with(b"MORROWR1") {
            crate::records::decode_commit(value)?;
        } else {
            transaction::decode_commit(value)?;
        }
        result.push((sql(row.get(0))?, value.to_vec()));
    }
    Ok(result)
}

#[allow(clippy::too_many_arguments)]
fn apply_card_in_transaction(
    connection: &Connection,
    budget: EventBudget,
    operation_id: &str,
    card_id: &str,
    command: Vec<u8>,
    task_evidence: &[crate::task_evidence::Evidence],
    propose: impl FnOnce(Option<&CardRecord>) -> Result<CardRecord>,
    mut authorize: impl FnMut() -> Result<()>,
    create: bool,
) -> Result<StoreMutation<Receipt>> {
    boundary("after-begin");
    read_capture::reject_tracked(connection, operation_id)?;
    authorize()?;
    let evidence_digests = evidence::digests(task_evidence)?;
    if let Some(raw) = read_commit(connection, operation_id)? {
        if !raw.starts_with(b"MORROWT1") {
            return Err(Error::OperationConflict);
        }
        let (previous, receipt) = transaction::decode_commit(&raw)?;
        if previous.operation_id != operation_id {
            return Err(Error::Integrity);
        }
        if previous.command != command
            || previous
                .task_evidence_sha256
                .iter()
                .map(Vec::as_slice)
                .ne(evidence_digests.iter().map(|d| d.as_slice()))
        {
            return Err(Error::OperationConflict);
        }
        evidence::verify_retry(
            connection,
            operation_id,
            &previous.task_evidence_sha256,
            task_evidence,
        )?;
        authorize()?;
        return Ok(StoreMutation::Unchanged(receipt));
    }
    let current = read_card(connection, card_id)?;
    if create && current.is_some() {
        return Err(Error::RevisionConflict);
    }
    let next = propose(current.as_ref())?;
    let event = transaction::encode_commit_with_evidence(command, &next, &evidence_digests)?;
    let receipt = transaction::decode_commit(&event)?.1;
    event_room(connection, budget, event.len() as u64)?;
    let payload = envelope::encode(&next)?;
    sql(connection.execute("INSERT INTO cards(id,payload) VALUES(?1,?2) ON CONFLICT(id) DO UPDATE SET payload=excluded.payload", params![card_id, payload]))?;
    boundary("after-card");
    sql(connection.execute(
        "INSERT INTO operations(id,card_id,payload) VALUES(?1,?2,?3)",
        params![operation_id, card_id, event],
    ))?;
    boundary("after-operation");
    sql(connection.execute(
        "INSERT INTO outbox(id,payload) VALUES(?1,?2)",
        params![operation_id, event],
    ))?;
    sql(connection.execute(
        "INSERT INTO operation_events(sequence,id) VALUES(last_insert_rowid(),?1)",
        [operation_id],
    ))?;
    boundary("after-event");
    blobs::bind(connection, &next, operation_id)?;
    evidence::bind(connection, operation_id, task_evidence)?;
    boundary("after-task-evidence");
    // The host is exclusively borrowed throughout. Revocation and commit are serialized.
    // A fresh host clock tick rejects expiry during synchronous preparation/I/O.
    authorize()?;
    boundary("before-commit");
    Ok(StoreMutation::Commit(receipt))
}

// Authority locking depends on the actual native database, not snapshot support
// or journal mode. Unknown native adapters must never become no-op writers.
#[cfg(not(target_arch = "wasm32"))]
fn native_service_authority_supported(
    connection: &Connection,
    path: &Path,
    vfs: Option<&str>,
) -> Result<bool> {
    let actual: String = sql(connection.query_row(
        "SELECT file FROM pragma_database_list WHERE name='main'",
        [],
        |r| r.get(0),
    ))?;
    if actual.is_empty() {
        return if vfs.is_none() && path == Path::new(":memory:") {
            Ok(false)
        } else {
            Err(Error::Invalid("unidentified native authority store"))
        };
    }
    // If a custom native VFS cannot prove a real local backing file, reject the
    // adapter. A profile with no supported live pin must not bypass writers.
    let actual = std::fs::canonicalize(actual).map_err(|_| Error::Io)?;
    if !actual.is_file() {
        return Err(Error::Invalid("native authority store file"));
    }
    Ok(true)
}
#[cfg(target_arch = "wasm32")]
fn native_service_authority_supported(_: &Connection, _: &Path, _: Option<&str>) -> Result<bool> {
    Ok(false)
}

enum AuthorityProfile {
    Native,
    #[cfg(target_os = "android")]
    AndroidLocal,
}

impl Store {
    /// Pin this file-backed Store before resolving persisted service approvals.
    pub fn pin_service_authority(&mut self) -> Result<ServiceAuthorityLease> {
        self.service_authority_coordinator.pin()
    }
    /// Narrow a current all-writes resolution guard to its exact loaded records.
    /// Does not grant IO or allow a scoped lease to expand its dependencies.
    pub fn narrow_service_authority(
        &self,
        guard: &ServiceAuthorityLease,
        resources: &[ServiceAuthorityResource],
    ) -> Result<ServiceAuthorityLease> {
        self.service_authority_coordinator.narrow(guard, resources)
    }
    pub fn validate_service_authority(&self, lease: &ServiceAuthorityLease) -> Result<()> {
        self.service_authority_coordinator.validate(lease)
    }
    /// Pin the original file-backed Store for generic ledger coordination.
    /// Configuration-specific revocation preserves this independent owner.
    pub fn pin_agent_ledger_owner(&mut self) -> Result<AgentLedgerOwnerLease> {
        self.service_authority_coordinator.pin_ledger_owner()
    }
    pub fn validate_agent_ledger_owner(&self, lease: &AgentLedgerOwnerLease) -> Result<()> {
        self.service_authority_coordinator
            .validate_ledger_owner(lease)
    }
    /// Close every ledger owner issued in this original Store epoch. A fresh
    /// host must resolve a new owner; this never renews an existing lease.
    pub fn invalidate_agent_ledger_owner(&self, lease: &AgentLedgerOwnerLease) -> Result<()> {
        self.service_authority_coordinator
            .invalidate_ledger_owner(lease)
    }
    pub fn service_authority_control(&self) -> ServiceAuthorityControl {
        self.service_authority_coordinator.control()
    }

    pub fn card(&self, id: &str) -> Result<Option<CardRecord>> {
        identity(id)?;
        read_card(&self.connection, id)
    }
    /// Host-only query. A transport must apply its read permissions before exposing this.
    pub fn lookup(&self, operation_id: &str) -> Result<Lookup> {
        lookup_connection(&self.connection, operation_id)
    }
    /// Scoped before payload access: a receipt for another card is indistinguishable from absence.
    pub fn lookup_for_card(&self, card_id: &str, operation_id: &str) -> Result<Lookup> {
        lookup_for_card_connection(&self.connection, card_id, operation_id)
    }
    /// Host-local creation only. Not a public plugin command or migration entry point.
    /// Every attachment must already exist as a verified staged payload.
    pub fn create_local(&mut self, operation_id: &str, card: &CardRecord) -> Result<Receipt> {
        let command = transaction::create_command(operation_id, card)?;
        let id = card.summary().id;
        self.apply(
            operation_id,
            &id,
            command,
            &[],
            |_| Ok(card.clone()),
            || Ok(()),
            true,
        )
    }
    pub fn set_attachments_local(
        &mut self,
        operation_id: &str,
        card_id: &str,
        expected_revision: u64,
        attachments: &[crate::content::Attachment],
    ) -> Result<Receipt> {
        let command = transaction::set_attachments_command(
            operation_id,
            card_id,
            expected_revision,
            attachments,
        )?;
        self.apply(
            operation_id,
            card_id,
            command,
            &[],
            |card| {
                card.ok_or(Error::NotFound)?
                    .with_attachments(expected_revision, attachments)
            },
            || Ok(()),
            false,
        )
    }
    pub(crate) fn create_authorized_with_evidence(
        &mut self,
        operation_id: &str,
        card: &CardRecord,
        evidence: &[crate::task_evidence::Evidence],
        authorize: impl FnMut() -> Result<()>,
    ) -> Result<Receipt> {
        if card.summary().revision != 1 {
            return Err(Error::Invalid("creation revision"));
        }
        let command = transaction::create_command(operation_id, card)?;
        self.apply(
            operation_id,
            &card.summary().id,
            command,
            evidence,
            |_| Ok(card.clone()),
            authorize,
            true,
        )
    }
    pub(crate) fn edit_content_with_evidence(
        &mut self,
        change: &crate::content_change::ContentChange,
        evidence: &[crate::task_evidence::Evidence],
        authorize: impl FnMut() -> Result<()>,
    ) -> Result<Receipt> {
        let command = transaction::content_command(change)?;
        self.apply(
            &change.operation_id,
            &change.card_id,
            command,
            evidence,
            |card| {
                let current = card.ok_or(Error::NotFound)?;
                // This is a live-write constraint only. Schema 1 SetContent has no source
                // format; its historical proposal and event decoding remain unchanged.
                if current.summary().format_version != 1 {
                    return Err(Error::UnsupportedVersion);
                }
                change.propose(current)
            },
            authorize,
            false,
        )
    }
    pub(crate) fn edit_versioned_content_with_evidence(
        &mut self,
        change: &crate::versioned_content_change::VersionedContentChange,
        evidence: &[crate::task_evidence::Evidence],
        authorize: impl FnMut() -> Result<()>,
    ) -> Result<Receipt> {
        let command = transaction::versioned_content_command(change)?;
        self.apply(
            &change.operation_id,
            &change.source()?.summary().id,
            command,
            evidence,
            |card| change.propose(card.ok_or(Error::NotFound)?),
            authorize,
            false,
        )
    }
    pub(crate) fn migrate_content_with_evidence(
        &mut self,
        change: &crate::content_migration::ContentMigration,
        evidence: &[crate::task_evidence::Evidence],
        authorize: impl FnMut() -> Result<()>,
    ) -> Result<Receipt> {
        let command = transaction::migration_command(change)?;
        self.apply(
            &change.operation_id,
            &change.source()?.summary().id,
            command,
            evidence,
            |card| change.propose(card.ok_or(Error::NotFound)?),
            authorize,
            false,
        )
    }
    /// Trusted bounded index for host discovery. Returning IDs does not grant
    /// plugins read access; each resulting object still needs authorization.
    pub fn card_ids_local(&self, after: &str, limit: u32) -> Result<Vec<String>> {
        if limit == 0 || limit > 128 {
            return Err(Error::Limit);
        }
        if !after.is_empty() {
            identity(after)?;
        }
        let mut stmt = sql(self
            .connection
            .prepare("SELECT id FROM cards WHERE id>?1 ORDER BY id LIMIT ?2"))?;
        let rows = sql(stmt.query_map(params![after, limit], |r| r.get(0)))?;
        rows.map(sql).collect()
    }
    pub(crate) fn rename(
        &mut self,
        request: &RenameRequest,
        authorize: impl FnMut() -> Result<()>,
    ) -> Result<Receipt> {
        let command = transaction::rename_command(request)?;
        self.apply(
            &request.operation_id,
            &request.card_id,
            command,
            &[],
            |current| request.propose(current.ok_or(Error::NotFound)?),
            authorize,
            false,
        )
    }
    #[allow(clippy::too_many_arguments)]
    fn apply(
        &mut self,
        operation_id: &str,
        card_id: &str,
        command: Vec<u8>,
        task_evidence: &[crate::task_evidence::Evidence],
        propose: impl FnOnce(Option<&CardRecord>) -> Result<CardRecord>,
        authorize: impl FnMut() -> Result<()>,
        create: bool,
    ) -> Result<Receipt> {
        let tx = sql(self
            .connection
            .transaction_with_behavior(TransactionBehavior::Immediate))?;
        match apply_card_in_transaction(
            &tx,
            self.budget,
            operation_id,
            card_id,
            command,
            task_evidence,
            propose,
            authorize,
            create,
        )? {
            StoreMutation::Unchanged(receipt) => Ok(receipt),
            StoreMutation::Commit(receipt) => {
                tx.commit().map_err(|_| Error::CommitUnknown)?;
                boundary("after-commit");
                Ok(receipt)
            }
        }
    }
    /// Engine-consistent snapshot into a new staging file. A failed partial file
    /// must never be published by the caller; this does not modify the source.
    #[cfg(not(target_arch = "wasm32"))]
    pub fn snapshot_to(&self, path: &Path, max_bytes: u64) -> Result<()> {
        let pinned = sql(self.connection.unchecked_transaction())?;
        let _: i64 = sql(pinned.query_row("SELECT count(*) FROM sqlite_schema", [], |r| r.get(0)))?;
        Self::integrity_connection(&pinned, self.audit_trust.as_ref())?;
        let pages: u64 = u64::try_from(sql(
            pinned.query_row("PRAGMA page_count", [], |r| r.get::<_, i64>(0))
        )?)
        .map_err(|_| Error::Integrity)?;
        let page_size: u64 = u64::try_from(sql(
            pinned.query_row("PRAGMA page_size", [], |r| r.get::<_, i64>(0))
        )?)
        .map_err(|_| Error::Integrity)?;
        if pages.checked_mul(page_size).ok_or(Error::Limit)? > max_bytes {
            return Err(Error::Limit);
        }
        let created = std::fs::File::options()
            .write(true)
            .create_new(true)
            .open(path)
            .map_err(|_| Error::Io)?;
        drop(created);
        let mut target = sql(Connection::open_with_flags(
            path,
            rusqlite::OpenFlags::SQLITE_OPEN_READ_WRITE,
        ))?;
        let backup = sql(rusqlite::backup::Backup::new(&pinned, &mut target))?;
        for _ in 0..=pages.div_ceil(128) {
            match sql(backup.step(128))? {
                rusqlite::backup::StepResult::Done => return Ok(()),
                rusqlite::backup::StepResult::More => {}
                rusqlite::backup::StepResult::Busy | rusqlite::backup::StepResult::Locked => {
                    return Err(Error::StorageBusy);
                }
                _ => return Err(Error::Storage),
            }
        }
        Err(Error::Limit)
    }
    /// Host-local queue pressure without reading or allocating event payloads.
    pub fn pending_usage(&self) -> Result<(u64, u64)> {
        pending_usage_connection(&self.connection)
    }
    /// Bounded immutable events that have not yet been atomically sealed.
    pub fn pending(&self, after_sequence: i64, limit: u32) -> Result<Vec<(i64, Vec<u8>)>> {
        pending_connection(&self.connection, after_sequence, limit)
    }
}

#[cfg(test)]
mod disk_tests;
