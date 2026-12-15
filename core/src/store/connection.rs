//! Store admission, version-by-version migrations and connection-local state.
//! The bound current WAL fast path and each migration keep their own checks.

use super::*;
use std::time::Duration;

impl Store {
    /// Reserved fail-closed Linux private storage entry point. Usable admission
    /// requires a reviewed proof of SQLite's actually opened inode before SQL,
    /// plus transaction and snapshot guards. It is deliberately unavailable.
    /// Generic `open` is not a protected substitute or fallback.
    #[cfg(target_os = "linux")]
    pub fn open_private(_path: &Path, _budget: EventBudget, _create: bool) -> Result<Self> {
        Err(Error::Invalid(
            "protected Linux SQLite admission unavailable",
        ))
    }
    #[cfg(target_os = "linux")]
    pub fn open_private_audited(
        _path: &Path,
        _budget: EventBudget,
        _create: bool,
        _trust: crate::audit::TrustedLog,
    ) -> Result<Self> {
        Err(Error::Invalid(
            "protected Linux SQLite admission unavailable",
        ))
    }
    #[cfg(target_os = "linux")]
    pub fn open_private_read_only_audited(
        _path: &Path,
        _trust: crate::audit::TrustedLog,
    ) -> Result<Self> {
        Err(Error::Invalid(
            "protected Linux SQLite admission unavailable",
        ))
    }
    #[cfg(target_os = "linux")]
    pub fn private_audit_binding_status(_path: &Path) -> Result<AuditBindingState> {
        Err(Error::Invalid(
            "protected Linux SQLite admission unavailable",
        ))
    }

    #[cfg(not(target_arch = "wasm32"))]
    pub fn open(path: &Path, budget: EventBudget) -> Result<Self> {
        Self::open_mode(path, budget, true)
    }
    #[cfg(not(target_arch = "wasm32"))]
    pub fn open_existing(path: &Path, budget: EventBudget) -> Result<Self> {
        Self::open_mode(path, budget, false)
    }
    #[cfg(not(target_arch = "wasm32"))]
    fn open_mode(path: &Path, budget: EventBudget, create: bool) -> Result<Self> {
        Self::open_adapter(
            path,
            budget,
            create,
            None,
            false,
            None,
            AuthorityProfile::Native,
        )
    }
    /// Independent native verification: no creation, migration or journal changes.
    #[cfg(not(target_arch = "wasm32"))]
    pub fn open_read_only_audited(path: &Path, trust: crate::audit::TrustedLog) -> Result<Self> {
        let connection = sql(Connection::open_with_flags(
            path,
            rusqlite::OpenFlags::SQLITE_OPEN_READ_ONLY | rusqlite::OpenFlags::SQLITE_OPEN_NO_MUTEX,
        ))?;
        sql(connection.busy_timeout(Duration::ZERO))?;
        let app: i64 = sql(connection.query_row("PRAGMA application_id", [], |r| r.get(0)))?;
        let version: i64 = sql(connection.query_row("PRAGMA user_version", [], |r| r.get(0)))?;
        if app != APPLICATION_ID || !matches!(version, 5..=SCHEMA_VERSION) {
            return Err(Error::UnsupportedVersion);
        }
        let snapshot_origin = card_snapshot::origin(&connection, true)?;
        let authority_store_id = service_authority::store_identity(&connection)?;
        let authority_native = native_service_authority_supported(&connection, path, None)?;
        let service_authority_coordinator =
            service_authority_lock::ServiceAuthorityCoordinator::new(
                authority_store_id.unwrap_or([0; 32]),
                authority_store_id.is_some() && authority_native,
            );
        let store = Self {
            service_authority_coordinator,
            snapshot_origin,
            snapshot_identity: std::sync::Arc::new(()),
            changes_liveness: std::sync::Arc::new(()),
            retention_budget: Default::default(),
            connection,
            budget: EventBudget::default(),
            audit_trust: Some(trust),
        };
        store.integrity_check()?;
        Ok(store)
    }
    /// Host-selected OPFS adapter; missing named VFS is an error, never memory fallback.
    #[cfg(all(target_arch = "wasm32", feature = "web-storage"))]
    pub fn open_opfs(path: &Path, budget: EventBudget, create: bool) -> Result<Self> {
        Self::open_adapter(
            path,
            budget,
            create,
            Some("morrow-opfs"),
            true,
            None,
            AuthorityProfile::Native,
        )
    }
    /// Native qualification of the exclusive rollback-journal transaction profile.
    #[cfg(not(target_arch = "wasm32"))]
    pub fn open_exclusive(path: &Path, budget: EventBudget, create: bool) -> Result<Self> {
        Self::open_adapter(
            path,
            budget,
            create,
            None,
            true,
            None,
            AuthorityProfile::Native,
        )
    }
    /// Host-pinned identity for reading or sealing an audited database.
    #[cfg(not(target_arch = "wasm32"))]
    pub fn open_audited(
        path: &Path,
        budget: EventBudget,
        create: bool,
        trust: crate::audit::TrustedLog,
    ) -> Result<Self> {
        Self::open_adapter(
            path,
            budget,
            create,
            None,
            false,
            Some(trust),
            AuthorityProfile::Native,
        )
    }
    /// The Android bootstrap holds an app-private owner lease for the audited library.
    /// This profile exposes local authority records without native service restore leases.
    #[cfg(target_os = "android")]
    pub(crate) fn open_android_audited(
        path: &Path,
        budget: EventBudget,
        create: bool,
        trust: crate::audit::TrustedLog,
    ) -> Result<Self> {
        Self::open_adapter(
            path,
            budget,
            create,
            None,
            false,
            Some(trust),
            AuthorityProfile::AndroidLocal,
        )
    }
    #[cfg(all(target_arch = "wasm32", feature = "web-storage"))]
    pub fn open_opfs_audited(
        path: &Path,
        budget: EventBudget,
        create: bool,
        trust: crate::audit::TrustedLog,
    ) -> Result<Self> {
        Self::open_adapter(
            path,
            budget,
            create,
            Some("morrow-opfs"),
            true,
            Some(trust),
            AuthorityProfile::Native,
        )
    }
    pub(super) fn open_adapter(
        path: &Path,
        budget: EventBudget,
        create: bool,
        vfs: Option<&str>,
        exclusive: bool,
        audit_trust: Option<crate::audit::TrustedLog>,
        authority_profile: AuthorityProfile,
    ) -> Result<Self> {
        let mut flags =
            rusqlite::OpenFlags::SQLITE_OPEN_READ_WRITE | rusqlite::OpenFlags::SQLITE_OPEN_NO_MUTEX;
        if create {
            flags |= rusqlite::OpenFlags::SQLITE_OPEN_CREATE;
        }
        let mut connection = sql(match vfs {
            Some(name) => Connection::open_with_flags_and_vfs(path, flags, name),
            None => Connection::open_with_flags(path, flags),
        })?;
        sql(connection.busy_timeout(Duration::ZERO))?;
        let authority_native = match authority_profile {
            AuthorityProfile::Native => native_service_authority_supported(&connection, path, vfs)?,
            #[cfg(target_os = "android")]
            AuthorityProfile::AndroidLocal => false,
        };
        // Reject unrelated and future databases before changing their pragmas/schema.
        let app: i64 = sql(connection.query_row("PRAGMA application_id", [], |r| r.get(0)))?;
        let version: i64 = sql(connection.query_row("PRAGMA user_version", [], |r| r.get(0)))?;
        if !(app == 0 && version == 0 && create)
            && (app != APPLICATION_ID || !matches!(version, 4..=SCHEMA_VERSION))
        {
            return Err(Error::UnsupportedVersion);
        }
        if app == 0 && version == 0 && create {
            let tables: i64 = sql(connection.query_row(
                "SELECT count(*) FROM sqlite_schema WHERE name NOT LIKE 'sqlite_%'",
                [],
                |r| r.get(0),
            ))?;
            if tables != 0 {
                return Err(Error::Invalid("unrelated database"));
            }
        }
        // A current, bound native WAL database needs no migration or rebinding.
        // Validate once under the writer transaction, before any index change.
        // This proof is local to this open; no persisted validation flag or
        // alternate public unchecked-open API is introduced.
        if !exclusive
            && vfs.is_none()
            && version == SCHEMA_VERSION
            && let Some(trust) = audit_trust.as_ref()
        {
            let mode: String = sql(connection.query_row("PRAGMA journal_mode", [], |r| r.get(0)))?;
            if mode == "wal" {
                sql(connection.pragma_update(None, "foreign_keys", true))?;
                sql(connection.pragma_update(None, "trusted_schema", false))?;
                sql(connection.pragma_update(None, "synchronous", "FULL"))?;
                let tx = sql(connection.transaction_with_behavior(TransactionBehavior::Immediate))?;
                let locked_version: i64 =
                    sql(tx.query_row("PRAGMA user_version", [], |r| r.get(0)))?;
                let locked_app: i64 = sql(tx.query_row("PRAGMA application_id", [], |r| r.get(0)))?;
                if locked_version != version || locked_app != app {
                    return Err(Error::Integrity);
                }
                if binding::read(&tx)?.is_some() {
                    Self::integrity_connection(&tx, Some(trust))?;
                    // Existing binding: verifies the pinned identity and key
                    // strength without writing a new binding.
                    binding::bind(&tx, trust)?;
                    sql(tx.execute_batch(read_archive_budget::INDEX))?;
                    boundary("binding-before-commit");
                    tx.commit().map_err(|_| Error::CommitUnknown)?;
                    boundary("binding-after-commit");
                    return Self::from_open_connection(
                        connection,
                        budget,
                        audit_trust,
                        true,
                        authority_native,
                    );
                }
            }
        }
        if exclusive {
            let locking: String =
                sql(connection.query_row("PRAGMA locking_mode=EXCLUSIVE", [], |r| r.get(0)))?;
            if locking != "exclusive" {
                return Err(Error::Invalid("exclusive locking unavailable"));
            }
            let journal: String =
                sql(connection.query_row("PRAGMA journal_mode=DELETE", [], |r| r.get(0)))?;
            if journal != "delete" {
                return Err(Error::Invalid("rollback journal unavailable"));
            }
        }
        sql(connection.pragma_update(None, "synchronous", "FULL"))?;
        if app == 0 && version == 0 && create {
            let tx = sql(connection.transaction_with_behavior(TransactionBehavior::Immediate))?;
            let tables: i64 = sql(tx.query_row(
                "SELECT count(*) FROM sqlite_schema WHERE name NOT LIKE 'sqlite_%'",
                [],
                |r| r.get(0),
            ))?;
            if tables != 0 {
                return Err(Error::Invalid("unrelated database"));
            }
            sql(tx.execute_batch(BASE_SCHEMA))?;
            sql(tx.execute_batch(blobs::SCHEMA))?;
            sql(tx.execute_batch(records::SCHEMA))?;
            sql(tx.commit())?;
        } else if app != APPLICATION_ID || !matches!(version, 4..=SCHEMA_VERSION) {
            return Err(Error::UnsupportedVersion);
        }
        if version == 4 || (app == 0 && version == 0 && create) {
            let tx = sql(connection.transaction_with_behavior(TransactionBehavior::Immediate))?;
            sql(tx.execute_batch(seals::SCHEMA))?;
            sql(tx.execute(
                "INSERT INTO operation_events(sequence,id) SELECT sequence,id FROM outbox",
                [],
            ))?;
            boundary("seal-migration-after-index");
            Self::integrity_connection(&tx, audit_trust.as_ref())?;
            sql(tx.pragma_update(None, "user_version", 5))?;
            boundary("seal-migration-before-commit");
            tx.commit().map_err(|_| Error::CommitUnknown)?;
            boundary("seal-migration-after-commit");
        }
        // Bind identity before any audited caller can publish a content event.
        // A v5 signed database must first verify with caller-supplied trust.
        if version < 6 {
            let tx = sql(connection.transaction_with_behavior(TransactionBehavior::Immediate))?;
            Self::integrity_connection(&tx, audit_trust.as_ref())?;
            sql(tx.execute_batch(binding::SCHEMA))?;
            if let Some(trust) = audit_trust.as_ref() {
                binding::bind(&tx, trust)?;
            }
            sql(tx.pragma_update(None, "user_version", 6))?;
            Self::integrity_connection(&tx, audit_trust.as_ref())?;
            boundary("binding-before-commit");
            tx.commit().map_err(|_| Error::CommitUnknown)?;
            boundary("binding-after-commit");
        } else if let Some(trust) = audit_trust.as_ref() {
            let tx = sql(connection.transaction_with_behavior(TransactionBehavior::Immediate))?;
            Self::integrity_connection(&tx, Some(trust))?;
            binding::bind(&tx, trust)?;
            boundary("binding-before-commit");
            tx.commit().map_err(|_| Error::CommitUnknown)?;
            boundary("binding-after-commit");
        }
        if version < 7 {
            let tx = sql(connection.transaction_with_behavior(TransactionBehavior::Immediate))?;
            Self::integrity_connection(&tx, audit_trust.as_ref())?;
            sql(tx.execute_batch(evidence::SCHEMA))?;
            sql(tx.pragma_update(None, "user_version", 7))?;
            Self::integrity_connection(&tx, audit_trust.as_ref())?;
            boundary("evidence-migration-before-commit");
            tx.commit().map_err(|_| Error::CommitUnknown)?;
            boundary("evidence-migration-after-commit");
        }
        if version < 8 {
            let tx = sql(connection.transaction_with_behavior(TransactionBehavior::Immediate))?;
            Self::integrity_connection(&tx, audit_trust.as_ref())?;
            evidence_chunks::migrate(&tx)?;
            sql(tx.pragma_update(None, "user_version", 8))?;
            Self::integrity_connection(&tx, audit_trust.as_ref())?;
            boundary("evidence-chunks-migration-before-commit");
            tx.commit().map_err(|_| Error::CommitUnknown)?;
            boundary("evidence-chunks-migration-after-commit");
        }
        if version < 9 {
            let tx = sql(connection.transaction_with_behavior(TransactionBehavior::Immediate))?;
            Self::integrity_connection(&tx, audit_trust.as_ref())?;
            sql(tx.pragma_update(None, "user_version", 9))?;
            Self::integrity_connection(&tx, audit_trust.as_ref())?;
            boundary("batch-evidence-migration-before-commit");
            tx.commit().map_err(|_| Error::CommitUnknown)?;
            boundary("batch-evidence-migration-after-commit");
        }
        if version < 10 {
            let tx = sql(connection.transaction_with_behavior(TransactionBehavior::Immediate))?;
            Self::integrity_connection(&tx, audit_trust.as_ref())?;
            sql(tx.pragma_update(None, "user_version", 10))?;
            Self::integrity_connection(&tx, audit_trust.as_ref())?;
            boundary("projection-evidence-migration-before-commit");
            tx.commit().map_err(|_| Error::CommitUnknown)?;
            boundary("projection-evidence-migration-after-commit");
        }
        if version < 11 {
            let tx = sql(connection.transaction_with_behavior(TransactionBehavior::Immediate))?;
            Self::integrity_connection(&tx, audit_trust.as_ref())?;
            sql(tx.pragma_update(None, "user_version", 11))?;
            Self::integrity_connection(&tx, audit_trust.as_ref())?;
            boundary("read-journal-migration-before-commit");
            tx.commit().map_err(|_| Error::CommitUnknown)?;
            boundary("read-journal-migration-after-commit");
        }
        if version < 12 {
            let tx = sql(connection.transaction_with_behavior(TransactionBehavior::Immediate))?;
            Self::integrity_connection(&tx, audit_trust.as_ref())?;
            sql(tx.execute_batch(read_archive::SCHEMA))?;
            sql(tx.pragma_update(None, "user_version", 12))?;
            Self::integrity_connection(&tx, audit_trust.as_ref())?;
            boundary("read-archive-migration-before-commit");
            tx.commit().map_err(|_| Error::CommitUnknown)?;
            boundary("read-archive-migration-after-commit");
        }
        if version < 13 {
            let tx = sql(connection.transaction_with_behavior(TransactionBehavior::Immediate))?;
            Self::integrity_connection(&tx, audit_trust.as_ref())?;
            sql(tx.execute_batch(read_capture::SCHEMA))?;
            sql(tx.pragma_update(None, "user_version", 13))?;
            Self::integrity_connection(&tx, audit_trust.as_ref())?;
            boundary("capture-migration-before-commit");
            tx.commit().map_err(|_| Error::CommitUnknown)?;
            boundary("capture-migration-after-commit");
        }
        if version < 14 {
            let tx = sql(connection.transaction_with_behavior(TransactionBehavior::Immediate))?;
            Self::integrity_connection(&tx, audit_trust.as_ref())?;
            read_archive_retention::migrate(&tx)?;
            sql(tx.pragma_update(None, "user_version", 14))?;
            Self::integrity_connection(&tx, audit_trust.as_ref())?;
            boundary("retention-migration-before-commit");
            tx.commit().map_err(|_| Error::CommitUnknown)?;
            boundary("retention-migration-after-commit");
        }
        if version < 15 {
            let tx = sql(connection.transaction_with_behavior(TransactionBehavior::Immediate))?;
            // Validate the entire previous schema before adding the IO namespace.
            // No existing original, commit, evidence or signature is rewritten.
            Self::integrity_connection(&tx, audit_trust.as_ref())?;
            sql(tx.execute_batch(io_intent::SCHEMA))?;
            sql(tx.pragma_update(None, "user_version", 15))?;
            Self::integrity_connection(&tx, audit_trust.as_ref())?;
            boundary("io-intent-migration-before-commit");
            tx.commit().map_err(|_| Error::CommitUnknown)?;
            boundary("io-intent-migration-after-commit");
        }
        if version < 16 {
            let tx = sql(connection.transaction_with_behavior(TransactionBehavior::Immediate))?;
            // Validate the entire v15 schema before adding the reservation
            // namespace. No existing original, commit, evidence or signature is
            // rewritten; a fresh table starts with zero held quota.
            Self::integrity_connection(&tx, audit_trust.as_ref())?;
            sql(tx.execute_batch(io_intent::reservation_schema().as_str()))?;
            sql(tx.pragma_update(None, "user_version", 16))?;
            Self::integrity_connection(&tx, audit_trust.as_ref())?;
            boundary("io-reservation-migration-before-commit");
            tx.commit().map_err(|_| Error::CommitUnknown)?;
            boundary("io-reservation-migration-after-commit");
        }
        if version < 17 {
            let tx = sql(connection.transaction_with_behavior(TransactionBehavior::Immediate))?;
            // Validate the entire v16 schema before adding the protected IO
            // material namespace. No existing original, commit, evidence or
            // signature is rewritten; fresh tables start with zero stored
            // material and zero held material quota.
            Self::integrity_connection(&tx, audit_trust.as_ref())?;
            sql(tx.execute_batch(io_evidence::SCHEMA))?;
            sql(tx.pragma_update(None, "user_version", 17))?;
            Self::integrity_connection(&tx, audit_trust.as_ref())?;
            boundary("io-evidence-migration-before-commit");
            tx.commit().map_err(|_| Error::CommitUnknown)?;
            boundary("io-evidence-migration-after-commit");
        }
        if version < 18 {
            let tx = sql(connection.transaction_with_behavior(TransactionBehavior::Immediate))?;
            Self::integrity_connection(&tx, audit_trust.as_ref())?;
            sql(tx.execute_batch(service_config::SCHEMA))?;
            sql(tx.pragma_update(None, "user_version", 18))?;
            Self::integrity_connection(&tx, audit_trust.as_ref())?;
            boundary("service-config-migration-before-commit");
            tx.commit().map_err(|_| Error::CommitUnknown)?;
            boundary("service-config-migration-after-commit");
        }
        if version < 19 {
            let tx = sql(connection.transaction_with_behavior(TransactionBehavior::Immediate))?;
            Self::integrity_connection(&tx, audit_trust.as_ref())?;
            sql(tx.execute_batch(service_authority::SCHEMA))?;
            sql(tx.execute_batch(service_authority::IDENTITY_SCHEMA))?;
            service_authority::create_identity(&tx)?;
            sql(tx.pragma_update(None, "user_version", 19))?;
            Self::integrity_connection(&tx, audit_trust.as_ref())?;
            boundary("service-authority-migration-before-commit");
            tx.commit().map_err(|_| Error::CommitUnknown)?;
            boundary("service-authority-migration-after-commit");
        }
        if version < 20 {
            let tx = sql(connection.transaction_with_behavior(TransactionBehavior::Immediate))?;
            Self::integrity_connection(&tx, audit_trust.as_ref())?;
            sql(tx.execute_batch(outbound_authority::SCHEMA))?;
            sql(tx.pragma_update(None, "user_version", 20))?;
            Self::integrity_connection(&tx, audit_trust.as_ref())?;
            boundary("outbound-authority-migration-before-commit");
            tx.commit().map_err(|_| Error::CommitUnknown)?;
            boundary("outbound-authority-migration-after-commit");
        }
        if version < 21 {
            let tx = sql(connection.transaction_with_behavior(TransactionBehavior::Immediate))?;
            Self::integrity_connection(&tx, audit_trust.as_ref())?;
            sql(tx.execute_batch(tls_identity::SCHEMA))?;
            sql(tx.pragma_update(None, "user_version", 21))?;
            Self::integrity_connection(&tx, audit_trust.as_ref())?;
            boundary("tls-identity-migration-before-commit");
            tx.commit().map_err(|_| Error::CommitUnknown)?;
            boundary("tls-identity-migration-after-commit");
        }
        if version < 22 {
            let tx = sql(connection.transaction_with_behavior(TransactionBehavior::Immediate))?;
            Self::integrity_connection(&tx, audit_trust.as_ref())?;
            sql(tx.execute_batch(file_content::SCHEMA))?;
            sql(tx.pragma_update(None, "user_version", 22))?;
            Self::integrity_connection(&tx, audit_trust.as_ref())?;
            boundary("file-content-migration-before-commit");
            tx.commit().map_err(|_| Error::CommitUnknown)?;
            boundary("file-content-migration-after-commit");
        }
        if version < 23 {
            let tx = sql(connection.transaction_with_behavior(TransactionBehavior::Immediate))?;
            Self::integrity_connection(&tx, audit_trust.as_ref())?;
            sql(tx.execute_batch(file_content_receipt::SCHEMA))?;
            sql(tx.pragma_update(None, "user_version", 23))?;
            file_content_receipt::migrate(&tx, budget)?;
            Self::integrity_connection(&tx, audit_trust.as_ref())?;
            boundary("file-content-receipt-migration-before-commit");
            tx.commit().map_err(|_| Error::CommitUnknown)?;
            boundary("file-content-receipt-migration-after-commit");
        }
        if version < 24 {
            let tx = sql(connection.transaction_with_behavior(TransactionBehavior::Immediate))?;
            Self::integrity_connection(&tx, audit_trust.as_ref())?;
            channel_journal::create(&tx)?;
            sql(tx.pragma_update(None, "user_version", 24))?;
            Self::integrity_connection(&tx, audit_trust.as_ref())?;
            boundary("channel-journal-migration-before-commit");
            tx.commit().map_err(|_| Error::CommitUnknown)?;
            boundary("channel-journal-migration-after-commit");
        }
        if version < 25 {
            let tx = sql(connection.transaction_with_behavior(TransactionBehavior::Immediate))?;
            Self::integrity_connection(&tx, audit_trust.as_ref())?;
            sql(tx.execute_batch(agent_ledger::SCHEMA))?;
            sql(tx.pragma_update(None, "user_version", 25))?;
            Self::integrity_connection(&tx, audit_trust.as_ref())?;
            boundary("agent-ledger-migration-before-commit");
            tx.commit().map_err(|_| Error::CommitUnknown)?;
            boundary("agent-ledger-migration-after-commit");
        }
        if version < 26 {
            let tx = sql(connection.transaction_with_behavior(TransactionBehavior::Immediate))?;
            Self::integrity_connection(&tx, audit_trust.as_ref())?;
            blob_stage::create(&tx)?;
            sql(tx.pragma_update(None, "user_version", 26))?;
            Self::integrity_connection(&tx, audit_trust.as_ref())?;
            boundary("blob-stage-migration-before-commit");
            tx.commit().map_err(|_| Error::CommitUnknown)?;
            boundary("blob-stage-migration-after-commit");
        }
        if version < 27 {
            let tx = sql(connection.transaction_with_behavior(TransactionBehavior::Immediate))?;
            Self::integrity_connection(&tx, audit_trust.as_ref())?;
            blob_upload_journal::create(&tx)?;
            sql(tx.pragma_update(None, "user_version", 27))?;
            Self::integrity_connection(&tx, audit_trust.as_ref())?;
            boundary("blob-upload-journal-migration-before-commit");
            tx.commit().map_err(|_| Error::CommitUnknown)?;
            boundary("blob-upload-journal-migration-after-commit");
        }
        if version < 28 {
            let tx = sql(connection.transaction_with_behavior(TransactionBehavior::Immediate))?;
            Self::integrity_connection(&tx, audit_trust.as_ref())?;
            changes_history::create(&tx)?;
            sql(tx.pragma_update(None, "user_version", 28))?;
            Self::integrity_connection(&tx, audit_trust.as_ref())?;
            tx.commit().map_err(|_| Error::CommitUnknown)?;
        }
        // Rebuildable SQLite access index; no business-payload change.
        sql(connection.execute_batch(read_archive_budget::INDEX))?;
        sql(connection.pragma_update(None, "foreign_keys", true))?;
        sql(connection.pragma_update(None, "trusted_schema", false))?;
        if !exclusive {
            let mode: String =
                sql(connection.query_row("PRAGMA journal_mode=WAL", [], |r| r.get(0)))?;
            if mode != "wal" {
                return Err(Error::Invalid("WAL unavailable"));
            }
        }
        sql(connection.pragma_update(None, "synchronous", "FULL"))?;
        let store = Self::from_open_connection(
            connection,
            budget,
            audit_trust,
            !exclusive && vfs.is_none(),
            authority_native,
        )?;
        store.integrity_check()?;
        Ok(store)
    }
    /// Assemble connection-local helpers. Callers must verify this open before
    /// returning it; only the current bound WAL path has already done so.
    pub(super) fn from_open_connection(
        connection: Connection,
        budget: EventBudget,
        audit_trust: Option<crate::audit::TrustedLog>,
        snapshots: bool,
        authority_native: bool,
    ) -> Result<Self> {
        let snapshot_origin = card_snapshot::origin(&connection, snapshots)?;
        let authority_store_id = service_authority::store_identity(&connection)?;
        let service_authority_coordinator =
            service_authority_lock::ServiceAuthorityCoordinator::new(
                authority_store_id.unwrap_or([0; 32]),
                authority_store_id.is_some() && authority_native,
            );
        Ok(Self {
            service_authority_coordinator,
            snapshot_origin,
            snapshot_identity: std::sync::Arc::new(()),
            changes_liveness: std::sync::Arc::new(()),
            retention_budget: Default::default(),
            connection,
            budget,
            audit_trust,
        })
    }
}
