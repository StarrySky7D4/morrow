//! Workbench ownership and sealing for the app's private content library.
use crate::{Result, err, hex};
use morrow_core::audit::{SigningKey, TrustedLog, sealing, sign};
use morrow_core::store::{AuditBindingState, EventBudget, Store};
use sha2::{Digest, Sha256};
use std::{
    fs::{File, Metadata, OpenOptions, TryLockError},
    io::{ErrorKind, Read, Write},
    path::{Path, PathBuf},
};
use zeroize::Zeroizing;

pub(crate) const DATABASE: &str = "hmos-development.sqlite";
pub(crate) const KEY_FILE: &str = "hmos-development.sqlite.audit-key";
const GUARD_FILE: &str = "hmos-development.sqlite.audit-lock";
const BOOTSTRAP_FILE: &str = "hmos-development.sqlite.audit-bootstrap";
const KEY_MAGIC: &[u8; 8] = b"HMOSAK01";
const SEED_BYTES: usize = 32;
const NONCE_BYTES: usize = 12;
const CIPHER_BYTES: usize = SEED_BYTES + 16;
pub(crate) const KEY_BYTES: usize = KEY_MAGIC.len() + NONCE_BYTES + CIPHER_BYTES;

fn metadata(path: &Path) -> Result<Option<Metadata>> {
    match std::fs::symlink_metadata(path) {
        Ok(item) if item.is_file() => Ok(Some(item)),
        Ok(_) => Err("LibraryProtectionInvalidPath".into()),
        Err(error) if error.kind() == ErrorKind::NotFound => Ok(None),
        Err(error) => Err(err(error)),
    }
}

pub(crate) fn private_file_options() -> OpenOptions {
    let mut options = OpenOptions::new();
    #[cfg(unix)]
    {
        use std::os::unix::fs::OpenOptionsExt;
        options.custom_flags(libc::O_NOFOLLOW).mode(0o600);
    }
    #[cfg(windows)]
    {
        use std::os::windows::fs::OpenOptionsExt;
        options.share_mode(3);
    }
    options
}

pub(crate) fn sync_directory(_path: &Path) -> std::io::Result<()> {
    #[cfg(unix)]
    File::open(_path)?.sync_all()?;
    Ok(())
}

pub(crate) struct LibraryOwner {
    database: PathBuf,
    key_file: PathBuf,
    _guard: File,
}

impl LibraryOwner {
    pub(crate) fn database_path(path: &Path) -> Result<PathBuf> {
        if path.file_name().and_then(|name| name.to_str()) != Some(DATABASE) {
            return Err("DevelopmentDatabaseRequired".into());
        }
        let parent = path
            .parent()
            .filter(|value| !value.as_os_str().is_empty())
            .unwrap_or(Path::new("."));
        Ok(parent.canonicalize().map_err(err)?.join(DATABASE))
    }

    pub(crate) fn acquire(path: &Path) -> Result<Self> {
        let database = Self::database_path(path)?;
        let key_file = database.with_file_name(KEY_FILE);
        let guard_path = database.with_file_name(GUARD_FILE);
        metadata(&guard_path)?;
        let guard = private_file_options()
            .read(true)
            .write(true)
            .create(true)
            .truncate(false)
            .open(guard_path)
            .map_err(err)?;
        guard.try_lock().map_err(|error| match error {
            TryLockError::WouldBlock => "LibraryOwnerBusy".into(),
            TryLockError::Error(error) => err(error),
        })?;
        #[cfg(unix)]
        {
            use std::os::unix::fs::MetadataExt;
            if guard.metadata().map_err(err)?.nlink() != 1
                || metadata(&database)?.is_some_and(|item| item.nlink() != 1)
            {
                return Err("LibraryProtectionInvalidPath".into());
            }
        }
        metadata(&database)?;
        metadata(&key_file)?;
        Ok(Self {
            database,
            key_file,
            _guard: guard,
        })
    }

    pub(crate) fn path(&self) -> &Path {
        &self.database
    }

    #[cfg(test)]
    pub(crate) fn duplicate_for_test(&self) -> Self {
        Self {
            database: self.database.clone(),
            key_file: self.key_file.clone(),
            _guard: self._guard.try_clone().unwrap(),
        }
    }

    pub(crate) fn key_staged(&self) -> Result<bool> {
        Ok(metadata(&self.key_file)?.is_some())
    }

    pub(crate) fn open(&self) -> Result<(Store, Option<LibraryAudit>)> {
        self.open_with(&DeviceProtector, supports_protection())
    }

    fn open_with(
        &self,
        protector: &impl KeyProtector,
        protect_new: bool,
    ) -> Result<(Store, Option<LibraryAudit>)> {
        let new_library = metadata(&self.database)?.is_none();
        if self.key_staged()? {
            if new_library {
                return Err("LibraryProtectionDatabaseMissing".into());
            }
            let identity = Store::audit_workspace_identity_at(&self.database).map_err(err)?;
            let audit = self.read_key(&identity, protector)?;
            let store = Store::open_audited(
                &self.database,
                EventBudget::default(),
                false,
                audit.trust.clone(),
            )
            .map_err(err)?;
            return Ok((store, Some(audit)));
        }
        if !new_library
            && matches!(
                Store::audit_binding_status(&self.database).map_err(err)?,
                AuditBindingState::Bound(_) | AuditBindingState::LegacySealed
            )
        {
            return Err("LibraryProtectionKeyMissing".into());
        }
        let bootstrap = self.database.with_file_name(BOOTSTRAP_FILE);
        let mut protection_required = metadata(&bootstrap)?.is_some();
        if new_library && protect_new && !protection_required {
            // Record the required mode before creating a fresh database. An
            // interrupted key setup must not turn this into a legacy library.
            let marker = private_file_options()
                .write(true)
                .create_new(true)
                .open(&bootstrap)
                .map_err(err)?;
            marker.sync_all().map_err(err)?;
            #[cfg(unix)]
            File::open(
                self.database
                    .parent()
                    .ok_or("LibraryProtectionInvalidPath")?,
            )
            .and_then(|directory| directory.sync_all())
            .map_err(err)?;
            protection_required = true;
        }
        let store = Store::open(&self.database, EventBudget::default()).map_err(err)?;
        if !protection_required {
            return Ok((store, None));
        }
        let identity = store.audit_workspace_identity().map_err(err)?;
        let audit = self.write_key(&identity, protector)?;
        drop(store);
        let store = Store::open_audited(
            &self.database,
            EventBudget::default(),
            false,
            audit.trust.clone(),
        )
        .map_err(err)?;
        Ok((store, Some(audit)))
    }

    pub(crate) fn stage(&self, store: &Store) -> Result<()> {
        if !supports_protection() {
            return Err("LibraryProtectionUnavailable".into());
        }
        store.integrity_check().map_err(err)?;
        let identity = store.audit_workspace_identity().map_err(err)?;
        self.write_key(&identity, &DeviceProtector)?;
        Ok(())
    }

    pub(crate) fn verify_staged(&self, store: &Store) -> Result<bool> {
        if !self.key_staged()? {
            return Ok(false);
        }
        let identity = store.audit_workspace_identity().map_err(err)?;
        self.read_key(&identity, &DeviceProtector)?;
        Ok(true)
    }

    pub(crate) fn check_existing(&self) -> Result<()> {
        if metadata(&self.database)?.is_none() {
            return Err("LibraryProtectionDatabaseMissing".into());
        }
        let binding = Store::audit_binding_status(&self.database).map_err(err)?;
        if self.key_staged()? {
            let identity = Store::audit_workspace_identity_at(&self.database).map_err(err)?;
            let audit = self.read_key(&identity, &DeviceProtector)?;
            drop(Store::open_read_only_audited(&self.database, audit.trust).map_err(err)?);
        } else if matches!(
            binding,
            AuditBindingState::Bound(_) | AuditBindingState::LegacySealed
        ) {
            return Err("LibraryProtectionKeyMissing".into());
        }
        Ok(())
    }

    #[cfg(unix)]
    pub(crate) fn backup_key(
        &self,
        store: &Store,
        audit: &LibraryAudit,
    ) -> Result<[u8; KEY_BYTES]> {
        let identity = store.audit_workspace_identity().map_err(err)?;
        let encoded = self.read_key_bytes()?;
        let current = decode_key(&identity, &encoded, &DeviceProtector)?;
        if current.trust.id != audit.trust.id || current.trust.key != audit.trust.key {
            return Err("LibraryProtectionInvalidKey".into());
        }
        Ok(encoded)
    }

    #[cfg(unix)]
    pub(crate) fn restore_key(&self, encoded: &[u8]) -> Result<()> {
        let AuditBindingState::Bound(binding) =
            Store::audit_binding_status(&self.database).map_err(err)?
        else {
            return Err("LibraryBackupOriginalBindingRequired".into());
        };
        let identity = Store::audit_workspace_identity_at(&self.database).map_err(err)?;
        let audit = decode_key(&identity, encoded, &DeviceProtector)?;
        if binding.log_id != audit.trust.id || binding.public_key != *audit.trust.key.as_bytes() {
            return Err("LibraryProtectionInvalidKey".into());
        }
        drop(Store::open_read_only_audited(&self.database, audit.trust).map_err(err)?);
        if self.key_staged()? {
            return if self.read_key_bytes()?.as_slice() == encoded {
                Ok(())
            } else {
                Err("LibraryBackupKeyExists".into())
            };
        }
        publish_key(&self.key_file, encoded)
    }

    fn read_key_bytes(&self) -> Result<[u8; KEY_BYTES]> {
        let mut file = private_file_options()
            .read(true)
            .open(&self.key_file)
            .map_err(err)?;
        let info = file.metadata().map_err(err)?;
        if !info.is_file() || info.len() != KEY_BYTES as u64 {
            return Err("LibraryProtectionInvalidKey".into());
        }
        let mut encoded = [0; KEY_BYTES];
        file.read_exact(&mut encoded).map_err(err)?;
        Ok(encoded)
    }

    fn read_key(&self, identity: &[u8; 32], protector: &impl KeyProtector) -> Result<LibraryAudit> {
        decode_key(identity, &self.read_key_bytes()?, protector)
    }

    fn write_key(
        &self,
        identity: &[u8; 32],
        protector: &impl KeyProtector,
    ) -> Result<LibraryAudit> {
        if self.key_staged()? {
            return self.read_key(identity, protector);
        }
        let mut seed = Zeroizing::new([0; SEED_BYTES]);
        let mut nonce = [0; NONCE_BYTES];
        getrandom::fill(&mut seed[..]).map_err(err)?;
        getrandom::fill(&mut nonce).map_err(err)?;
        let mut ciphertext = [0; CIPHER_BYTES];
        protector.crypt(true, &nonce, &scope(identity), &seed[..], &mut ciphertext)?;
        let expected = LibraryAudit::new(&seed, identity);
        let encoded = [KEY_MAGIC.as_slice(), &nonce, &ciphertext].concat();
        publish_key(&self.key_file, &encoded)?;
        let actual = self
            .read_key(identity, protector)
            .map_err(|_| "LibraryProtectionWriteUnknown")?;
        if actual.trust.key != expected.trust.key {
            return Err("LibraryProtectionWriteUnknown".into());
        }
        Ok(actual)
    }
}

pub(crate) fn publish_key(path: &Path, encoded: &[u8]) -> Result<()> {
    let parent = path.parent().ok_or("LibraryProtectionInvalidPath")?;
    let mut staged = tempfile::NamedTempFile::new_in(parent).map_err(err)?;
    staged.write_all(encoded).map_err(err)?;
    staged.as_file().sync_all().map_err(err)?;
    staged.persist_noclobber(path).map_err(|error| {
        if error.error.kind() == ErrorKind::AlreadyExists {
            "LibraryBackupKeyExists"
        } else {
            "LibraryProtectionWriteUnknown"
        }
    })?;
    sync_directory(parent).map_err(|_| "LibraryProtectionWriteUnknown")?;
    let mut actual = Vec::with_capacity(KEY_BYTES + 1);
    private_file_options()
        .read(true)
        .open(path)
        .map_err(|_| "LibraryProtectionWriteUnknown")?
        .take((KEY_BYTES + 1) as u64)
        .read_to_end(&mut actual)
        .map_err(|_| "LibraryProtectionWriteUnknown")?;
    if actual != encoded {
        return Err("LibraryProtectionWriteUnknown".into());
    }
    Ok(())
}

#[cfg(unix)]
pub(crate) fn trusted_archive_key(
    log_id: &str,
    public_key: &[u8],
    encoded: &[u8],
) -> Result<([u8; 32], TrustedLog)> {
    let suffix = log_id
        .strip_prefix("hmos-audit-")
        .filter(|value| value.len() == 64)
        .ok_or("LibraryBackupDifferentPlatform")?;
    let identity: [u8; 32] = crate::unhex(suffix)?
        .try_into()
        .map_err(|_| "LibraryProtectionInvalidKey")?;
    let audit = decode_key(&identity, encoded, &DeviceProtector)?;
    if audit.trust.id != log_id || audit.trust.key.as_bytes() != public_key {
        return Err("LibraryProtectionInvalidKey".into());
    }
    Ok((identity, audit.trust))
}

fn decode_key(
    identity: &[u8; 32],
    encoded: &[u8],
    protector: &impl KeyProtector,
) -> Result<LibraryAudit> {
    if encoded.len() != KEY_BYTES || !encoded.starts_with(KEY_MAGIC) {
        return Err("LibraryProtectionInvalidKey".into());
    }
    let nonce = encoded[KEY_MAGIC.len()..KEY_MAGIC.len() + NONCE_BYTES]
        .try_into()
        .unwrap();
    let ciphertext = &encoded[KEY_MAGIC.len() + NONCE_BYTES..];
    let mut seed = Zeroizing::new([0; SEED_BYTES]);
    protector.crypt(false, &nonce, &scope(identity), ciphertext, &mut seed[..])?;
    Ok(LibraryAudit::new(&seed, identity))
}

fn scope(identity: &[u8; 32]) -> [u8; 32] {
    let mut hash = Sha256::new();
    hash.update(b"Morrow/HMOS/library-audit-key/v1\0");
    hash.update(identity);
    hash.finalize().into()
}

pub(crate) struct LibraryAudit {
    key: SigningKey,
    trust: TrustedLog,
}

impl LibraryAudit {
    fn new(seed: &[u8; SEED_BYTES], identity: &[u8; 32]) -> Self {
        let key = SigningKey::from_bytes(seed);
        let trust = TrustedLog {
            id: format!("hmos-audit-{}", hex(identity)),
            key: key.verifying_key(),
        };
        Self { key, trust }
    }

    pub(crate) fn trust(&self) -> &TrustedLog {
        &self.trust
    }

    pub(crate) fn flush(&self, store: &mut Store, max_batches: u32) -> Result<()> {
        sealing::flush(
            store,
            &self.trust,
            max_batches,
            |segment| sign(segment, &self.trust, &self.key),
            || {},
        )
        .map(|_| ())
        .map_err(err)
    }
}

trait KeyProtector {
    fn crypt(
        &self,
        encrypt: bool,
        nonce: &[u8; NONCE_BYTES],
        aad: &[u8; 32],
        input: &[u8],
        output: &mut [u8],
    ) -> Result<()>;
}

pub(crate) fn supports_protection() -> bool {
    cfg!(target_env = "ohos")
}

struct DeviceProtector;

#[cfg(target_env = "ohos")]
unsafe extern "C" {
    fn morrow_huks_library_audit_key(
        encrypt: i32,
        nonce: *const u8,
        aad: *const u8,
        input: *const u8,
        input_size: u32,
        output: *mut u8,
        output_size: u32,
    ) -> i32;
}

impl KeyProtector for DeviceProtector {
    fn crypt(
        &self,
        _encrypt: bool,
        _nonce: &[u8; NONCE_BYTES],
        _aad: &[u8; 32],
        _input: &[u8],
        _output: &mut [u8],
    ) -> Result<()> {
        #[cfg(target_env = "ohos")]
        // The fixed-size envelope reads/writes only the supplied buffers.
        if unsafe {
            morrow_huks_library_audit_key(
                i32::from(_encrypt),
                _nonce.as_ptr(),
                _aad.as_ptr(),
                _input.as_ptr(),
                _input.len() as u32,
                _output.as_mut_ptr(),
                _output.len() as u32,
            )
        } == 1
        {
            return Ok(());
        }
        Err("LibraryProtectionKeyUnavailable".into())
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    struct TestProtector([u8; 32]);

    impl KeyProtector for TestProtector {
        fn crypt(
            &self,
            encrypt: bool,
            nonce: &[u8; NONCE_BYTES],
            aad: &[u8; 32],
            input: &[u8],
            output: &mut [u8],
        ) -> Result<()> {
            use ring::aead::{AES_256_GCM, Aad, LessSafeKey, Nonce, UnboundKey};
            let key = LessSafeKey::new(UnboundKey::new(&AES_256_GCM, &self.0).map_err(err)?);
            let mut original = Zeroizing::new(input.to_vec());
            let nonce = Nonce::assume_unique_for_key(*nonce);
            if encrypt {
                key.seal_in_place_append_tag(nonce, Aad::from(aad), &mut *original)
                    .map_err(err)?;
                output.copy_from_slice(&original);
            } else {
                let plain = key
                    .open_in_place(nonce, Aad::from(aad), &mut original)
                    .map_err(err)?;
                output.copy_from_slice(plain);
            }
            Ok(())
        }
    }

    #[test]
    fn the_live_owner_excludes_a_second_open_and_releases_the_lock_on_close() {
        let root = tempfile::tempdir().unwrap();
        let path = root.path().join(DATABASE);
        let owner = LibraryOwner::acquire(&path).unwrap();
        assert!(matches!(LibraryOwner::acquire(&path), Err(error) if error == "LibraryOwnerBusy"));
        drop(owner);
        assert!(LibraryOwner::acquire(&path).is_ok());
    }

    #[test]
    fn interrupted_fresh_protection_remains_required_after_reopen() {
        struct Unavailable;
        impl KeyProtector for Unavailable {
            fn crypt(
                &self,
                _: bool,
                _: &[u8; NONCE_BYTES],
                _: &[u8; 32],
                _: &[u8],
                _: &mut [u8],
            ) -> Result<()> {
                Err("LibraryProtectionKeyUnavailable".into())
            }
        }
        let root = tempfile::tempdir().unwrap();
        let path = root.path().join(DATABASE);
        let owner = LibraryOwner::acquire(&path).unwrap();
        assert!(owner.open_with(&Unavailable, true).is_err());
        assert!(root.path().join(BOOTSTRAP_FILE).is_file());
        drop(owner);
        let owner = LibraryOwner::acquire(&path).unwrap();
        let (store, audit) = owner.open_with(&TestProtector([81; 32]), false).unwrap();
        assert!(audit.is_some());
        store.integrity_check().unwrap();
    }

    #[test]
    fn staged_key_seals_the_original_pending_events_on_reopen_and_cannot_open_another_library() {
        let root = tempfile::tempdir().unwrap();
        let path = root.path().join(DATABASE);
        drop(Store::open(&path, EventBudget::default()).unwrap());
        let mut engine = crate::Engine::open(&path).unwrap();
        let request = serde_json::from_value(serde_json::json!({"action":"create", "id":"audit-fixture",
            "operation":"audit-original", "title":"Audit fixture", "category":"灵感", "stage":"待整理"})).unwrap();
        engine.execute(request).unwrap();
        let protector = TestProtector([41; 32]);
        let store = engine.host.store_local();
        let original = store.pending(0, 8).unwrap();
        assert_eq!(original.len(), 1);
        let identity = store.audit_workspace_identity().unwrap();
        let identity_key = engine.owner.write_key(&identity, &protector).unwrap();
        let key = std::fs::read(root.path().join(KEY_FILE)).unwrap();
        assert_eq!(key.len(), KEY_BYTES);
        assert_eq!(
            engine
                .owner
                .write_key(&identity, &protector)
                .unwrap()
                .trust
                .key,
            identity_key.trust.key
        );
        assert_eq!(std::fs::read(root.path().join(KEY_FILE)).unwrap(), key);
        drop(engine);

        let owner = LibraryOwner::acquire(&path).unwrap();
        assert!(owner.open_with(&TestProtector([42; 32]), false).is_err());
        let (mut store, audit) = owner.open_with(&protector, false).unwrap();
        let audit = audit.unwrap();
        assert_eq!(audit.trust.key, identity_key.trust.key);
        assert_eq!(store.pending(0, 8).unwrap(), original);
        audit.flush(&mut store, 4).unwrap();
        assert!(store.pending(0, 8).unwrap().is_empty());
        let segment = morrow_core::audit::verify(
            &store.last_sealed_segment().unwrap().unwrap(),
            &audit.trust,
        )
        .unwrap();
        assert_eq!(segment.segment().events.len(), 1);
        assert!(store.card("audit-fixture").unwrap().is_some());
        store.integrity_check().unwrap();
        drop(store);
        drop(owner);

        let other = tempfile::tempdir().unwrap();
        let other_path = other.path().join(DATABASE);
        drop(Store::open(&other_path, EventBudget::default()).unwrap());
        std::fs::write(other.path().join(KEY_FILE), key).unwrap();
        assert!(
            LibraryOwner::acquire(&other_path)
                .unwrap()
                .open_with(&protector, false)
                .is_err()
        );
        assert_eq!(
            Store::audit_binding_status(&other_path).unwrap(),
            AuditBindingState::Unbound
        );
        std::fs::rename(root.path().join(KEY_FILE), root.path().join("held-key")).unwrap();
        assert!(
            matches!(LibraryOwner::acquire(&path).unwrap().open_with(&protector, false),
            Err(error) if error == "LibraryProtectionKeyMissing")
        );
    }
}
