//! Crate-private, bounded real Store SQL slice over the owned Linux VFS.
//!
//! This distinct type has no Deref, raw Connection access or conversion to
//! Store. Only current-schema audited cards without attachments/evidence and
//! channel ACK history are supported. Unported Store methods cannot be called
//! on it. Its synthetic constructor is test-only. Public private factories,
//! readonly/snapshot/backup/recovery and product/audit owners remain disabled.
use super::{
    APPLICATION_ID, BASE_SCHEMA, CardRecord, ChannelAckReceipt, ChannelCheckpoint, ChannelCommit,
    EventBudget, Lookup, Receipt, RenameRequest, SCHEMA_VERSION, Store, StoreMutation,
    apply_card_in_transaction, binding, blobs, boundary, channel_journal, evidence,
    evidence_chunks, file_content, file_content_receipt, identity, io_evidence, io_intent,
    lookup_connection, lookup_for_card_connection, outbound_authority, pending_connection,
    pending_usage_connection, read_archive, read_archive_budget, read_archive_retention,
    read_capture, read_card, records, seals, service_authority, service_config, sql, tls_identity,
    transaction,
};
use crate::{
    Error, Result,
    audit::TrustedLog,
    linux_storage::{GuardedSqliteConnection, GuardedStoreOutcome, StoreObjectGuard},
};
use rusqlite::Connection;
#[cfg(test)]
use std::path::Path;

/// No generic fallback or unported Store API exists on this internal type.
/// Operations borrow it mutably; moving ownership is allowed, sharing is not.
pub(super) struct ProtectedStoreSlice {
    database: GuardedSqliteConnection,
    budget: EventBudget,
    trust: TrustedLog,
    changes_identity: std::sync::Arc<()>,
    changes_liveness: std::sync::Arc<()>,
}
fn outcome<T>(value: StoreMutation<T>) -> GuardedStoreOutcome<T> {
    match value {
        StoreMutation::Commit(value) => GuardedStoreOutcome::Commit(value),
        StoreMutation::Unchanged(value) => GuardedStoreOutcome::Unchanged(value),
    }
}
fn mutation<T>(
    database: &mut GuardedSqliteConnection,
    after: &str,
    operation: impl for<'db> FnOnce(&'db Connection, StoreObjectGuard<'db>) -> Result<StoreMutation<T>>,
) -> Result<T> {
    let mut committed = false;
    let result = database.store_transaction(|c, guard| {
        let value = operation(c, guard)?;
        committed = matches!(&value, StoreMutation::Commit(_));
        Ok(outcome(value))
    });
    if committed && result.is_ok() {
        boundary(after);
    }
    result
}
fn authority(
    guard: &StoreObjectGuard<'_>,
    callback: &mut impl FnMut() -> Result<()>,
) -> Result<()> {
    let _exit = guard.verify_on_exit();
    guard.verify()?;
    let result = callback();
    // Cache-only SQL after an external callback must not access/return data
    // from an object the callback made unsafe, even if it returned an error.
    guard.verify()?;
    result
}
fn supported_card(card: &CardRecord) -> Result<()> {
    if !card.attachments().is_empty() {
        return Err(Error::Invalid(
            "protected Store slice attachments unavailable",
        ));
    }
    Ok(())
}
/// Reject persisted unported features on reopen before any mutation. The full
/// portable integrity verifier still verifies the schema/binding/event bytes.
fn supported_content(c: &Connection) -> Result<()> {
    for table in [
        "blobs",
        "card_blobs",
        "event_blobs",
        "retentions",
        "blob_stage_operations",
        "blob_stage_history",
        "blob_upload_requests",
        "blob_upload_history",
        "records",
        "sealed_segments",
        "task_evidence",
        "operation_evidence",
        "evidence_chunks",
        "task_evidence_chunks",
        "read_archives",
        "read_archive_parts",
        "operation_read_archives",
        "read_captures",
        "io_intents",
        "io_reservations",
        "io_evidence",
        "io_material_reservations",
        "service_configs",
        "service_authorities",
        "outbound_authorities",
        "tls_identities",
        "file_mutation_content",
        "file_content_receipts",
        "agent_ledger",
    ] {
        let count: i64 =
            sql(c.query_row(&format!("SELECT count(*) FROM {table}"), [], |r| r.get(0)))?;
        if count != 0 {
            return Err(Error::Invalid(
                "protected Store slice persisted feature unavailable",
            ));
        }
    }
    let kinds: i64 = sql(c.query_row(
        "SELECT count(*) FROM operations WHERE object_kind!=0",
        [],
        |r| r.get(0),
    ))?;
    if kinds != 0 {
        return Err(Error::Invalid(
            "protected Store slice persisted feature unavailable",
        ));
    }
    Ok(())
}
fn initialize_current(
    c: &Connection,
    trust: &TrustedLog,
    create: bool,
) -> Result<StoreMutation<()>> {
    let app: i64 = sql(c.query_row("PRAGMA application_id", [], |r| r.get(0)))?;
    let version: i64 = sql(c.query_row("PRAGMA user_version", [], |r| r.get(0)))?;
    if app == 0 && version == 0 && create {
        let tables: i64 = sql(c.query_row(
            "SELECT count(*) FROM sqlite_schema WHERE name NOT LIKE 'sqlite_%'",
            [],
            |r| r.get(0),
        ))?;
        if tables != 0 {
            return Err(Error::Invalid("unrelated database"));
        }
        // This is guarded initialization of a genuinely empty actual fd, not
        // generic fixture setup. Every current schema definition is shared with
        // the portable initializer; no historical payload migration is claimed.
        for schema in [
            BASE_SCHEMA,
            blobs::SCHEMA,
            records::SCHEMA,
            seals::SCHEMA,
            binding::SCHEMA,
            evidence::SCHEMA,
            evidence_chunks::SCHEMA,
            read_archive::SCHEMA,
            read_capture::SCHEMA,
            io_intent::SCHEMA,
            io_evidence::SCHEMA,
            service_config::SCHEMA,
            service_authority::SCHEMA,
            service_authority::IDENTITY_SCHEMA,
            outbound_authority::SCHEMA,
            tls_identity::SCHEMA,
            file_content::SCHEMA,
            file_content_receipt::SCHEMA,
            super::agent_ledger::SCHEMA,
        ] {
            sql(c.execute_batch(schema))?;
        }
        read_archive_retention::migrate(c)?;
        sql(c.execute_batch(&io_intent::reservation_schema()))?;
        service_authority::create_identity(c)?;
        channel_journal::create(c)?;
        super::blob_stage::create(c)?;
        super::blob_upload_journal::create(c)?;
        super::changes_history::create(c)?;
        sql(c.execute_batch(read_archive_budget::INDEX))?;
        sql(c.pragma_update(None, "user_version", SCHEMA_VERSION))?;
        binding::bind(c, trust)?;
        supported_content(c)?;
        Store::integrity_connection(c, Some(trust))?;
        Ok(StoreMutation::Commit(()))
    } else if app == APPLICATION_ID && version == SCHEMA_VERSION {
        // Existing current data must already be bound. Never silently bind a
        // current unaudited file or rewrite identity, indexes, schema or payloads.
        let existing = binding::read(c)?.ok_or(Error::Invalid(
            "protected Store slice audit binding required",
        ))?;
        if existing.log_id != trust.id || existing.public_key != *trust.key.as_bytes() {
            return Err(Error::Integrity);
        }
        supported_content(c)?;
        Store::integrity_connection(c, Some(trust))?;
        Ok(StoreMutation::Unchanged(()))
    } else {
        Err(Error::UnsupportedVersion)
    }
}
impl ProtectedStoreSlice {
    // No production admission route is exported. Synthetic tests provide an
    // explicit private temporary directory and fixed Core signing-key trust.
    #[cfg(test)]
    fn open_synthetic(
        path: &Path,
        budget: EventBudget,
        create: bool,
        trust: TrustedLog,
    ) -> Result<Self> {
        identity(&trust.id)?;
        if trust.key.is_weak() {
            return Err(Error::Invalid("weak audit key"));
        }
        let mut database = GuardedSqliteConnection::open_store(
            path,
            create,
            APPLICATION_ID as u32,
            SCHEMA_VERSION as u32,
        )?;
        database.configure_store()?;
        database.store_transaction(|c, _| initialize_current(c, &trust, create).map(outcome))?;
        let mut store = Self {
            database,
            budget,
            trust,
            changes_identity: std::sync::Arc::new(()),
            changes_liveness: std::sync::Arc::new(()),
        };
        store.integrity_check()?;
        Ok(store)
    }
    /// Synthetic guarded SQL support only; this is not a HostRuntime backend.
    pub(super) fn open_changes_window(
        &mut self,
        package: [u8; 32],
        cards: &[String],
        start: super::ChangesStart,
        budget: super::ChangesBudget,
        mut authorize: impl FnMut() -> Result<()>,
    ) -> Result<super::ChangesWindow> {
        let owner = self.changes_identity.clone();
        let liveness = std::sync::Arc::downgrade(&self.changes_liveness);
        self.database.store_read(|c, guard| {
            super::changes_metadata::open_connection(
                c,
                super::changes_metadata::WindowIdentity { owner, liveness },
                package,
                cards,
                start,
                budget,
                &mut || authority(&guard, &mut authorize),
            )
        })
    }
    pub(super) fn materialize_changes_window(
        &mut self,
        window: super::ChangesWindow,
        mut authorize: impl FnMut() -> Result<()>,
    ) -> Result<super::ChangesBatch> {
        let owner = self.changes_identity.clone();
        self.database.store_read(|c, guard| {
            super::changes_metadata::materialize_connection(c, &owner, window, &mut || {
                authority(&guard, &mut authorize)
            })
        })
    }
    pub(super) fn card(&mut self, id: &str) -> Result<Option<CardRecord>> {
        self.database.store_read(|c, _| {
            identity(id)?;
            read_card(c, id)
        })
    }
    pub(super) fn lookup(&mut self, operation: &str) -> Result<Lookup> {
        self.database
            .store_read(|c, _| lookup_connection(c, operation))
    }
    pub(super) fn lookup_for_card(&mut self, card: &str, operation: &str) -> Result<Lookup> {
        self.database
            .store_read(|c, _| lookup_for_card_connection(c, card, operation))
    }
    pub(super) fn pending_usage(&mut self) -> Result<(u64, u64)> {
        self.database.store_read(|c, _| pending_usage_connection(c))
    }
    pub(super) fn pending(&mut self, after: i64, limit: u32) -> Result<Vec<(i64, Vec<u8>)>> {
        self.database
            .store_read(|c, _| pending_connection(c, after, limit))
    }
    pub(super) fn integrity_check(&mut self) -> Result<()> {
        self.database.store_read(|c, _| {
            supported_content(c)?;
            Store::integrity_connection(c, Some(&self.trust))
        })
    }
    pub(super) fn create_local(&mut self, operation: &str, card: &CardRecord) -> Result<Receipt> {
        self.create_authorized(operation, card, || Ok(()))
    }
    pub(super) fn create_authorized(
        &mut self,
        operation: &str,
        card: &CardRecord,
        mut authorize: impl FnMut() -> Result<()>,
    ) -> Result<Receipt> {
        let budget = self.budget;
        mutation(&mut self.database, "after-commit", |c, guard| {
            supported_card(card)?;
            if card.summary().revision != 1 {
                return Err(Error::Invalid("creation revision"));
            }
            let command = transaction::create_command(operation, card)?;
            apply_card_in_transaction(
                c,
                budget,
                operation,
                &card.summary().id,
                command,
                &[],
                |_| Ok(card.clone()),
                || authority(&guard, &mut authorize),
                true,
            )
        })
    }
    pub(super) fn rename(
        &mut self,
        request: &RenameRequest,
        mut authorize: impl FnMut() -> Result<()>,
    ) -> Result<Receipt> {
        let budget = self.budget;
        mutation(&mut self.database, "after-commit", |c, guard| {
            let command = transaction::rename_command(request)?;
            apply_card_in_transaction(
                c,
                budget,
                &request.operation_id,
                &request.card_id,
                command,
                &[],
                |current| {
                    let current = current.ok_or(Error::NotFound)?;
                    supported_card(current)?;
                    request.propose(current)
                },
                || authority(&guard, &mut authorize),
                false,
            )
        })
    }
    pub(super) fn channel_checkpoint(
        &mut self,
        subscription: &[u8; 32],
        epoch: &[u8; 32],
    ) -> Result<Option<ChannelCheckpoint>> {
        self.database
            .store_read(|c, _| channel_journal::checkpoint(c, subscription, epoch))
    }
    pub(super) fn channel_ack_receipt(
        &mut self,
        subscription: &[u8; 32],
        epoch: &[u8; 32],
        sequence: u64,
    ) -> Result<Option<ChannelAckReceipt>> {
        self.database
            .store_read(|c, _| channel_journal::receipt(c, subscription, epoch, sequence))
    }
    pub(super) fn commit_channel_ack_guarded(
        &mut self,
        subscription: &[u8; 32],
        expected: Option<&ChannelCheckpoint>,
        frame: &[u8],
        request: &[u8],
        response: &[u8],
        mut authorize: impl FnMut() -> Result<()>,
    ) -> Result<ChannelCommit> {
        let budget = self.budget;
        mutation(
            &mut self.database,
            "channel-checkpoint-after-commit",
            |c, guard| {
                let prepared =
                    channel_journal::prepare_ack(c, subscription, frame, request, response)?;
                channel_journal::commit_ack_in_transaction(c, budget, expected, prepared, || {
                    authority(&guard, &mut authorize)
                })
            },
        )
    }
}

#[cfg(test)]
mod tests;
