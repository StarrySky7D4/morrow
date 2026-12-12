//! Explicit Windows library selection. The read-only probe is eligibility
//! information only. No proof of database integrity crosses connections.
use super::{
    APPLICATION_ID, EventBudget, SCHEMA_VERSION, Store, binding, boundary, card_snapshot,
    native_service_authority_supported, read_archive_budget, service_authority, sql,
};
use crate::{Error, Result, audit::TrustedLog};
use rusqlite::{Connection, OpenFlags, TransactionBehavior, config::DbConfig};
use std::{
    fs::{self, File},
    os::windows::fs::{MetadataExt, OpenOptionsExt},
    path::{Path, PathBuf},
    time::Duration,
};

/// A single-use candidate for explicit activation. The caller
/// must independently load protected trust and hold both leases for open.
pub struct ActivationCandidate {
    path: PathBuf,
    trust: TrustedLog,
    // None means the original full read-only check already ran and the
    // normal audited open (including migration checks) is still required.
    store_id: Option<[u8; 32]>,
    // Allow SQLite reads and writes, but prevent file replacement between
    // the probe and the verified open.
    _pin: File,
}

fn ordinary(file: &fs::Metadata) -> bool {
    const REPARSE_POINT: u32 = 0x400;
    file.is_file() && file.file_attributes() & REPARSE_POINT == 0
}

// No recovery or checkpointing on behalf of a candidate with pending data.
// This is only a routing constraint. Both connections still use normal SQLite.
fn clean_files(path: &Path) -> Result<bool> {
    match fs::symlink_metadata(path) {
        Ok(file) if ordinary(&file) => {}
        Ok(_) => return Err(Error::Integrity),
        Err(e) if e.kind() == std::io::ErrorKind::NotFound => return Err(Error::NotFound),
        Err(_) => return Err(Error::Io),
    }
    let mut clean = true;
    for suffix in ["-wal", "-journal", "-shm"] {
        let mut name = path.as_os_str().to_owned();
        name.push(suffix);
        match fs::symlink_metadata(name) {
            Ok(file) if !ordinary(&file) => return Err(Error::Integrity),
            Ok(file) => clean &= suffix == "-shm" || file.len() == 0,
            Err(e) if e.kind() == std::io::ErrorKind::NotFound => {}
            Err(_) => return Err(Error::Io),
        }
    }
    Ok(clean)
}

fn current_identity(db: &Connection, path: &Path, trust: &TrustedLog) -> Result<Option<[u8; 32]>> {
    let app: i64 = sql(db.query_row("PRAGMA application_id", [], |r| r.get(0)))?;
    let version: i64 = sql(db.query_row("PRAGMA user_version", [], |r| r.get(0)))?;
    if app != APPLICATION_ID || !(5..=SCHEMA_VERSION).contains(&version) {
        return Err(Error::UnsupportedVersion);
    }
    if version != SCHEMA_VERSION {
        return Ok(None);
    }
    // Both identity lookups must resolve to real tables, not views,
    // virtual tables or shadowing temporary objects.
    let physical: bool = sql(db.query_row(
        "SELECT count(*)=2 AND NOT EXISTS(
           SELECT 1 FROM temp.sqlite_schema WHERE name COLLATE NOCASE IN
             ('audit_identity','service_authority_identity'))
         FROM main.sqlite_schema WHERE type='table' AND rootpage>0
           AND name IN ('audit_identity','service_authority_identity')",
        [],
        |r| r.get(0),
    ))?;
    if !physical {
        return Err(Error::Integrity);
    }
    let mode: String = sql(db.query_row("PRAGMA journal_mode", [], |r| r.get(0)))?;
    if mode != "wal" {
        return Ok(None);
    }
    let Some(binding) = binding::read(db)? else {
        return Ok(None);
    };
    if binding.log_id != trust.id || binding.public_key != *trust.key.as_bytes() {
        return Err(Error::Integrity);
    }
    if card_snapshot::origin(db, true)?.as_deref() != Some(path)
        || !native_service_authority_supported(db, path, None)?
    {
        return Err(Error::Integrity);
    }
    service_authority::store_identity(db)
}

impl ActivationCandidate {
    /// Preserve the full read-only check for earlier formats and pending
    /// journals. A metadata error never selects a less restrictive route.
    pub fn inspect(path: &Path, trust: &TrustedLog) -> Result<Self> {
        let clean = clean_files(path)?;
        let pin = File::options()
            .read(true)
            .share_mode(3)
            .custom_flags(0x00200000) // FILE_FLAG_OPEN_REPARSE_POINT
            .open(path)
            .map_err(|_| Error::Io)?;
        if !ordinary(&pin.metadata().map_err(|_| Error::Io)?) {
            return Err(Error::Integrity);
        }
        let path = path.canonicalize().map_err(|_| Error::Io)?;
        let store_id = {
            let db = sql(Connection::open_with_flags(
                &path,
                OpenFlags::SQLITE_OPEN_READ_ONLY | OpenFlags::SQLITE_OPEN_NO_MUTEX,
            ))?;
            sql(db.busy_timeout(Duration::ZERO))?;
            let snapshot = sql(db.unchecked_transaction())?;
            current_identity(&snapshot, &path, trust)?.filter(|_| clean)
        };
        if store_id.is_none() {
            Store::open_read_only_audited(&path, trust.clone())?;
        }
        Ok(Self {
            path,
            trust: trust.clone(),
            store_id,
            _pin: pin,
        })
    }

    /// Preserve explicit selection's original corruption-before-busy error.
    /// Only used on failed lease acquisition, never as a writable-open retry.
    pub fn check_contention(&self) -> Result<()> {
        if self.store_id.is_some() {
            clean_files(&self.path)?;
            Store::open_read_only_audited(&self.path, self.trust.clone())?;
        }
        Ok(())
    }

    /// Consume the candidate after reloading the key under the database
    /// lease. Never downgrade a current candidate to migration on a race.
    pub fn open(self, path: &Path, budget: EventBudget, trust: TrustedLog) -> Result<Store> {
        if self.trust.id != trust.id
            || self.trust.key != trust.key
            || self.path != path.canonicalize().map_err(|_| Error::Io)?
        {
            return Err(Error::Integrity);
        }
        let clean = clean_files(&self.path)?;
        let Some(store_id) = self.store_id else {
            return Store::open_audited(&self.path, budget, false, trust);
        };
        if !clean {
            self.check_contention()?;
            return Err(Error::StorageBusy);
        }
        let mut db = sql(Connection::open_with_flags(
            &self.path,
            OpenFlags::SQLITE_OPEN_READ_WRITE | OpenFlags::SQLITE_OPEN_NO_MUTEX,
        ))?;
        sql(db.busy_timeout(Duration::ZERO))?;
        // An invalid candidate must not checkpoint on dropping a failed open.
        let no_checkpoint = DbConfig::SQLITE_DBCONFIG_NO_CKPT_ON_CLOSE;
        sql(db.set_db_config(no_checkpoint, true))?;
        if sql(db.is_readonly("main"))? {
            return Err(Error::Storage);
        }
        sql(db.pragma_update(None, "foreign_keys", true))?;
        sql(db.pragma_update(None, "trusted_schema", false))?;
        sql(db.pragma_update(None, "synchronous", "FULL"))?;
        let tx = match sql(db.transaction_with_behavior(TransactionBehavior::Immediate)) {
            Err(Error::StorageBusy) => {
                self.check_contention()?;
                return Err(Error::StorageBusy);
            }
            result => result?,
        };
        if current_identity(&tx, &self.path, &trust)? != Some(store_id) {
            return Err(Error::Integrity);
        }
        Store::integrity_connection(&tx, Some(&trust))?;
        // The current format must already be bound. No missing identity can
        // be initialized here, even if the candidate changed during selection.
        if current_identity(&tx, &self.path, &trust)? != Some(store_id) {
            return Err(Error::Integrity);
        }
        sql(tx.set_db_config(no_checkpoint, false))?;
        sql(tx.execute_batch(read_archive_budget::INDEX))?;
        boundary("binding-before-commit");
        tx.commit().map_err(|_| Error::CommitUnknown)?;
        boundary("binding-after-commit");
        Store::from_open_connection(db, budget, Some(trust), true, true)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn fixture() -> (tempfile::TempDir, PathBuf, TrustedLog) {
        let dir = tempfile::tempdir().unwrap();
        let path = dir.path().join("workbench.db");
        let trust = TrustedLog {
            id: "activation-probe".into(),
            key: ed25519_dalek::SigningKey::from_bytes(&[19; 32]).verifying_key(),
        };
        drop(Store::open_audited(&path, Default::default(), true, trust.clone()).unwrap());
        (dir, path, trust)
    }

    #[test]
    fn activation_never_migrates_or_binds_after_a_probe_race() {
        for change in [
            "PRAGMA application_id=1",
            "PRAGMA user_version=5",
            "PRAGMA journal_mode=DELETE",
            "DROP TRIGGER identity_no_delete; DELETE FROM audit_identity",
        ] {
            let (_dir, path, trust) = fixture();
            let candidate = ActivationCandidate::inspect(&path, &trust).unwrap();
            let db = Connection::open(&path).unwrap();
            db.execute_batch("DROP INDEX read_archive_preparations")
                .unwrap();
            db.execute_batch(change).unwrap();
            drop(db);
            let before = fs::read(&path).unwrap();
            assert!(
                candidate
                    .open(&path, Default::default(), trust.clone())
                    .is_err()
            );
            assert_eq!(fs::read(&path).unwrap(), before);
            let reprobe = ActivationCandidate::inspect(&path, &trust);
            if change == "PRAGMA journal_mode=DELETE" {
                assert!(reprobe.unwrap().store_id.is_none());
            } else {
                assert!(!reprobe.is_ok_and(|c| c.store_id.is_some()));
            }
        }
    }

    #[test]
    fn activation_pins_independent_trust_and_store_identity() {
        let (_dir, path, trust) = fixture();
        let inspect = || ActivationCandidate::inspect(&path, &trust).unwrap();
        let mut other = trust.clone();
        other.id.push('x');
        assert!(matches!(
            ActivationCandidate::inspect(&path, &other),
            Err(Error::Integrity)
        ));
        assert!(matches!(
            inspect().open(&path, Default::default(), other),
            Err(Error::Integrity)
        ));
        let candidate = inspect();
        let db = Connection::open(&path).unwrap();
        db.execute_batch("DELETE FROM service_authority_identity")
            .unwrap();
        service_authority::create_identity(&db).unwrap();
        drop(db);
        assert!(matches!(
            candidate.open(&path, Default::default(), trust),
            Err(Error::Integrity)
        ));
    }

    #[test]
    fn activation_returns_busy_on_contention_and_preserves_pending_wal() {
        let (_dir, path, trust) = fixture();
        let candidate = ActivationCandidate::inspect(&path, &trust).unwrap();
        let writer = Connection::open(&path).unwrap();
        writer.execute_batch("BEGIN IMMEDIATE").unwrap();
        assert!(matches!(
            candidate.open(&path, Default::default(), trust.clone()),
            Err(Error::StorageBusy)
        ));
        writer
            .execute_batch("DROP INDEX read_archive_preparations; COMMIT")
            .unwrap();
        let wal = path.with_file_name("workbench.db-wal");
        let before = fs::read(&wal).unwrap();
        assert!(!before.is_empty());
        assert!(
            ActivationCandidate::inspect(&path, &trust)
                .unwrap()
                .store_id
                .is_none()
        );
        assert_eq!(fs::read(&wal).unwrap(), before);
    }

    #[test]
    fn activation_rejects_an_identical_copy_and_pins_the_original_path() {
        let (dir, path, trust) = fixture();
        let copy = dir.path().join("copy.db");
        let moved = dir.path().join("moved.db");
        fs::copy(&path, &copy).unwrap();
        let candidate = ActivationCandidate::inspect(&path, &trust).unwrap();
        assert!(fs::rename(&path, &moved).is_err());
        assert!(matches!(
            candidate.open(&copy, Default::default(), trust),
            Err(Error::Integrity)
        ));
        fs::rename(&path, &moved).unwrap();
        assert_eq!(fs::read(&copy).unwrap(), fs::read(&moved).unwrap());
    }

    #[test]
    fn activation_rejects_a_view_with_matching_audit_bytes() {
        let (_dir, path, trust) = fixture();
        let candidate = ActivationCandidate::inspect(&path, &trust).unwrap();
        Connection::open(&path)
            .unwrap()
            .execute_batch(
                "ALTER TABLE audit_identity RENAME TO hidden_identity;
             CREATE VIEW audit_identity AS SELECT slot,payload FROM hidden_identity",
            )
            .unwrap();
        assert!(matches!(
            candidate.open(&path, Default::default(), trust.clone()),
            Err(Error::Integrity)
        ));
        assert!(matches!(
            ActivationCandidate::inspect(&path, &trust),
            Err(Error::Integrity)
        ));
    }

    #[test]
    fn activation_distinguishes_metadata_errors_from_an_ordinary_pending_journal() {
        let (_dir, path, trust) = fixture();
        let invalid = path.with_file_name("bad\0name");
        assert_eq!(clean_files(&invalid), Err(Error::Io));
        assert!(matches!(
            ActivationCandidate::inspect(&invalid, &trust),
            Err(Error::Io)
        ));
        assert_eq!(clean_files(&path), Ok(true));
        fs::write(path.with_file_name("workbench.db-journal"), b"pending").unwrap();
        assert_eq!(clean_files(&path), Ok(false));
        fs::create_dir(path.with_file_name("workbench.db-shm")).unwrap();
        assert_eq!(clean_files(&path), Err(Error::Integrity));
    }

    #[test]
    fn activation_checks_every_sidecar_even_after_a_nonempty_wal() {
        let dir = tempfile::tempdir().unwrap();
        let missing = dir.path().join("missing.db");
        assert_eq!(clean_files(&missing), Err(Error::NotFound));
        assert_eq!(clean_files(dir.path()), Err(Error::Integrity));
        for suffix in ["-wal", "-journal", "-shm"] {
            let (_dir, path, trust) = fixture();
            let candidate = ActivationCandidate::inspect(&path, &trust).unwrap();
            let sidecar = path.with_file_name(format!("workbench.db{suffix}"));
            if suffix != "-wal" {
                fs::write(path.with_file_name("workbench.db-wal"), b"pending").unwrap();
            }
            if sidecar.exists() {
                fs::remove_file(&sidecar).unwrap();
            }
            fs::create_dir(&sidecar).unwrap();
            assert!(matches!(
                ActivationCandidate::inspect(&path, &trust),
                Err(Error::Integrity)
            ));
            assert!(matches!(
                candidate.open(&path, Default::default(), trust),
                Err(Error::Integrity)
            ));
        }
    }
}
