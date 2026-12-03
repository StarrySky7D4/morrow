//! HMOS-protected key files and Windows-format content library archives.
use crate::file_stream::{DigestWriter, FileMetadata};
use crate::library_protection::{
    DATABASE, KEY_BYTES, KEY_FILE, LibraryAudit, LibraryOwner, private_file_options, publish_key,
    sync_directory, trusted_archive_key,
};
use crate::{Result, err};
use morrow_core::audit::snapshot_proto::{Chunk, Manifest};
use morrow_core::store::{AuditBindingState, Store};
use prost::Message;
use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};
use std::fs::{self, File};
use std::io::{ErrorKind, Read, Seek, Write};
use std::path::{Path, PathBuf};

const MAGIC: &[u8; 8] = b"MORROWS1";
const CHUNK_BYTES: usize = 1024 * 1024;
const MAX_DATABASE: u64 = 8 * 1024 * 1024 * 1024;
const MAX_ARCHIVE: u64 = MAX_DATABASE + 64 * 1024 * 1024;
const INVALID_ARCHIVE: &str = "LibraryBackupInvalid";
const SELECTOR: &str = "hmos-library-selection-v1.json";
const SELECTOR_LIMIT: u64 = 4096;
const INVALID_SELECTION: &str = "LibrarySelectionInvalid";

fn frame(output: &mut impl Write, value: &impl Message) -> Result<()> {
    let bytes = lz4_flex::block::compress_prepend_size(&value.encode_to_vec());
    output
        .write_all(&(bytes.len() as u32).to_le_bytes())
        .map_err(err)?;
    output.write_all(&bytes).map_err(err)
}

fn read_frame<M: Message + Default>(file: &mut File, limit: usize) -> Result<M> {
    let mut size = [0; 4];
    file.read_exact(&mut size).map_err(|_| INVALID_ARCHIVE)?;
    let size = u32::from_le_bytes(size) as usize;
    if !(4..=limit + limit / 255 + 64).contains(&size) {
        return Err(INVALID_ARCHIVE.into());
    }
    let mut packed = vec![0; size];
    file.read_exact(&mut packed).map_err(|_| INVALID_ARCHIVE)?;
    let raw = u32::from_le_bytes(packed[..4].try_into().unwrap()) as usize;
    if !(1..=limit).contains(&raw) {
        return Err(INVALID_ARCHIVE.into());
    }
    let decoded =
        lz4_flex::block::decompress_size_prepended(&packed).map_err(|_| INVALID_ARCHIVE)?;
    if decoded.len() != raw {
        return Err(INVALID_ARCHIVE.into());
    }
    M::decode(decoded.as_slice()).map_err(|_| INVALID_ARCHIVE.into())
}

fn require_file(file: &mut File, limit: u64) -> Result<()> {
    let info = file.metadata().map_err(err)?;
    if !info.is_file() || info.len() == 0 || info.len() > limit {
        return Err(INVALID_ARCHIVE.into());
    }
    file.rewind().map_err(err)
}

fn read_manifest(file: &mut File) -> Result<Manifest> {
    require_file(file, MAX_ARCHIVE)?;
    let mut magic = [0; 8];
    file.read_exact(&mut magic).map_err(|_| INVALID_ARCHIVE)?;
    if &magic != MAGIC {
        return Err(INVALID_ARCHIVE.into());
    }
    let manifest: Manifest = read_frame(file, 128 * 1024)?;
    if manifest.version != 1
        || !(1..=MAX_DATABASE).contains(&manifest.database_bytes)
        || manifest.database_sha256.len() != 32
        || manifest.chunk_bytes != CHUNK_BYTES as u32
        || manifest.protected_key.len() > 65536
        || manifest.public_key.len() != 32
    {
        return Err(INVALID_ARCHIVE.into());
    }
    Ok(manifest)
}

fn read_chunks(file: &mut File, manifest: &Manifest, mut target: impl Write) -> Result<()> {
    let mut remaining = manifest.database_bytes;
    let mut hash = Sha256::new();
    for index in 0..manifest.database_bytes.div_ceil(CHUNK_BYTES as u64) {
        let chunk: Chunk = read_frame(file, CHUNK_BYTES + 64)?;
        let expected = remaining.min(CHUNK_BYTES as u64) as usize;
        if u64::from(chunk.index) != index || chunk.payload.len() != expected {
            return Err(INVALID_ARCHIVE.into());
        }
        target.write_all(&chunk.payload).map_err(err)?;
        hash.update(&chunk.payload);
        remaining -= expected as u64;
    }
    if file.read(&mut [0]).map_err(err)? != 0
        || hash.finalize().as_slice() != manifest.database_sha256
    {
        return Err(INVALID_ARCHIVE.into());
    }
    Ok(())
}

#[cfg(unix)]
pub(crate) fn export(
    store: &Store,
    owner: &LibraryOwner,
    audit: &LibraryAudit,
    output: &mut File,
    snapshot: bool,
) -> Result<FileMetadata> {
    let encoded = owner.backup_key(store, audit)?;
    if !snapshot {
        output.write_all(&encoded).map_err(err)?;
        output.sync_all().map_err(err)?;
        if read_key(output)? != encoded {
            return Err(INVALID_ARCHIVE.into());
        }
        return Ok(FileMetadata::new(
            KEY_BYTES as u64,
            &Sha256::digest(encoded),
        ));
    }
    require_sealed(store)?;
    let staging = tempfile::tempdir_in(directory(owner)).map_err(err)?;
    let database = staging.path().join(DATABASE);
    store.snapshot_to(&database, MAX_DATABASE).map_err(err)?;
    let trust = audit.trust();
    require_sealed(&Store::open_read_only_audited(&database, trust.clone()).map_err(err)?)?;
    let mut source = File::open(database).map_err(err)?;
    let length = source.metadata().map_err(err)?.len();
    let mut digest = Sha256::new();
    std::io::copy(&mut source, &mut digest).map_err(err)?;
    source.rewind().map_err(err)?;
    let manifest = Manifest {
        version: 1,
        database_bytes: length,
        database_sha256: digest.finalize().to_vec(),
        chunk_bytes: CHUNK_BYTES as u32,
        protected_key: encoded.to_vec(),
        log_id: trust.id.clone(),
        public_key: trust.key.as_bytes().to_vec(),
    };
    let mut archive = DigestWriter::new(&mut *output, MAX_ARCHIVE);
    archive.write_all(MAGIC).map_err(err)?;
    frame(&mut archive, &manifest)?;
    let mut remaining = length;
    for index in 0..length.div_ceil(CHUNK_BYTES as u64) {
        let mut bytes = vec![0; remaining.min(CHUNK_BYTES as u64) as usize];
        source.read_exact(&mut bytes).map_err(err)?;
        remaining -= bytes.len() as u64;
        frame(
            &mut archive,
            &Chunk {
                index: index as u32,
                payload: bytes,
            },
        )?;
    }
    let metadata = archive.finish()?;
    output.sync_all().map_err(err)?;
    if read_manifest(output)? != manifest {
        return Err(INVALID_ARCHIVE.into());
    }
    read_chunks(output, &manifest, std::io::sink())?;
    Ok(metadata)
}

fn require_sealed(store: &Store) -> Result<()> {
    if store.pending_usage().map_err(err)?.0 != 0 {
        return Err("LibraryBackupSealingPending".into());
    }
    Ok(())
}

fn read_key(file: &mut File) -> Result<[u8; KEY_BYTES]> {
    require_file(file, KEY_BYTES as u64)?;
    let mut encoded = [0; KEY_BYTES];
    file.read_exact(&mut encoded).map_err(|_| INVALID_ARCHIVE)?;
    if file.read(&mut [0]).map_err(err)? != 0 {
        return Err(INVALID_ARCHIVE.into());
    }
    Ok(encoded)
}

#[derive(Deserialize, Serialize)]
#[serde(deny_unknown_fields)]
struct Selection {
    version: u32,
    current: Option<Target>,
    previous: Option<Target>,
}

#[derive(Deserialize, Serialize)]
#[serde(deny_unknown_fields)]
struct Target {
    folder: String,
    log_id: String,
    public_key: [u8; 32],
}

fn directory(owner: &LibraryOwner) -> &Path {
    // LibraryOwner canonicalizes the parent when acquiring the lease.
    owner.path().parent().unwrap()
}

impl Target {
    fn valid_name(&self) -> bool {
        self.folder.strip_prefix("library-").is_some_and(|suffix| {
            suffix.len() == 6 && suffix.bytes().all(|byte| byte.is_ascii_alphanumeric())
        })
    }

    fn path(&self, root: &LibraryOwner) -> PathBuf {
        directory(root)
            .join("recovered")
            .join(&self.folder)
            .join(DATABASE)
    }

    fn verified_path(&self, root: &LibraryOwner) -> Result<PathBuf> {
        let path = self.path(root);
        check_directory(&directory(root).join("recovered"))?;
        check_directory(path.parent().unwrap())?;
        require_database(&path)?;
        match Store::audit_binding_status(&path).map_err(err)? {
            AuditBindingState::Bound(binding)
                if binding.log_id == self.log_id && binding.public_key == self.public_key =>
            {
                Ok(path)
            }
            _ => Err(INVALID_SELECTION.into()),
        }
    }
}

fn check_directory(path: &Path) -> Result<()> {
    if !fs::symlink_metadata(path).map_err(err)?.is_dir()
        || path.canonicalize().map_err(err)? != path
    {
        return Err(INVALID_SELECTION.into());
    }
    Ok(())
}

fn require_database(path: &Path) -> Result<()> {
    if !fs::symlink_metadata(path).is_ok_and(|info| info.is_file()) {
        return Err("LibraryProtectionDatabaseMissing".into());
    }
    Ok(())
}

impl Selection {
    fn read(root: &LibraryOwner) -> Result<Self> {
        let path = directory(root).join(SELECTOR);
        match fs::symlink_metadata(&path) {
            Ok(info) if info.is_file() && (1..=SELECTOR_LIMIT).contains(&info.len()) => {}
            Err(error) if error.kind() == ErrorKind::NotFound => {
                return Ok(Self {
                    version: 1,
                    current: None,
                    previous: None,
                });
            }
            _ => return Err(INVALID_SELECTION.into()),
        }
        let mut bytes = Vec::new();
        private_file_options()
            .read(true)
            .open(path)
            .map_err(err)?
            .take(SELECTOR_LIMIT + 1)
            .read_to_end(&mut bytes)
            .map_err(err)?;
        if bytes.len() as u64 > SELECTOR_LIMIT {
            return Err(INVALID_SELECTION.into());
        }
        let value: Self = serde_json::from_slice(&bytes).map_err(|_| INVALID_SELECTION)?;
        if value.version != 1
            || (value.current.is_none() && value.previous.is_none())
            || value
                .current
                .iter()
                .chain(value.previous.iter())
                .any(|target| !target.valid_name())
            || value
                .current
                .as_ref()
                .zip(value.previous.as_ref())
                .is_some_and(|(a, b)| a.folder == b.folder)
        {
            return Err(INVALID_SELECTION.into());
        }
        Ok(value)
    }

    fn write(&self, root: &LibraryOwner) -> Result<()> {
        let directory = directory(root);
        let bytes = serde_json::to_vec(self).map_err(err)?;
        let mut staged = tempfile::NamedTempFile::new_in(directory).map_err(err)?;
        staged.write_all(&bytes).map_err(err)?;
        staged.as_file().sync_all().map_err(err)?;
        let path = directory.join(SELECTOR);
        const UNKNOWN: &str = "LibrarySelectionWriteUnknown";
        let published = staged.persist(&path).map_err(|_| UNKNOWN)?;
        published.sync_all().map_err(|_| UNKNOWN)?;
        sync_directory(directory).map_err(|_| UNKNOWN)?;
        if fs::read(path).map_err(|_| UNKNOWN)? != bytes {
            return Err(UNKNOWN.into());
        }
        Ok(())
    }

    fn current_path(&self, root: &LibraryOwner) -> PathBuf {
        self.current
            .as_ref()
            .map_or_else(|| root.path().to_owned(), |target| target.path(root))
    }

    fn require_no_pending(&self, root: &LibraryOwner, active: Option<&Path>) -> Result<()> {
        if active.is_some_and(|path| self.current_path(root) != path) {
            return Err("LibrarySelectionRestartRequired".into());
        }
        Ok(())
    }
}

pub(crate) fn selected_path(root: &LibraryOwner) -> Result<PathBuf> {
    Selection::read(root)?.current.map_or_else(
        || Ok(root.path().to_owned()),
        |target| target.verified_path(root),
    )
}

pub(crate) fn status(root: &LibraryOwner, active: &Path) -> Result<(bool, bool)> {
    let value = Selection::read(root)?;
    let pending = value.current_path(root) != active;
    let has_previous = match &value.previous {
        Some(target) => target.path(root).is_file(),
        None => value.current.is_some() && root.path().is_file(),
    };
    Ok((pending, !pending && has_previous))
}

#[cfg(unix)]
pub(crate) fn restore_snapshot(
    root: &LibraryOwner,
    active: Option<&Path>,
    input: &mut File,
) -> Result<()> {
    let mut selection = Selection::read(root)?;
    selection.require_no_pending(root, active)?;
    let manifest = read_manifest(input)?;
    let (identity, trust) = trusted_archive_key(
        &manifest.log_id,
        &manifest.public_key,
        &manifest.protected_key,
    )?;
    let recovered = directory(root).join("recovered");
    match fs::create_dir(&recovered) {
        Ok(()) => sync_directory(directory(root)).map_err(err)?,
        Err(error) if error.kind() == ErrorKind::AlreadyExists => {}
        Err(error) => return Err(err(error)),
    }
    check_directory(&recovered)?;
    let staging = tempfile::Builder::new()
        .prefix("library-")
        .rand_bytes(6)
        .tempdir_in(&recovered)
        .map_err(err)?;
    let database = staging.path().join(DATABASE);
    let mut output = private_file_options()
        .write(true)
        .create_new(true)
        .open(&database)
        .map_err(err)?;
    read_chunks(input, &manifest, &mut output)?;
    output.sync_all().map_err(err)?;
    drop(output);
    if Store::audit_workspace_identity_at(&database).map_err(err)? != identity {
        return Err(INVALID_ARCHIVE.into());
    }
    require_sealed(&Store::open_read_only_audited(&database, trust.clone()).map_err(err)?)?;
    publish_key(&staging.path().join(KEY_FILE), &manifest.protected_key)?;
    let target = Target {
        folder: staging
            .path()
            .file_name()
            .unwrap()
            .to_str()
            .unwrap()
            .to_owned(),
        log_id: trust.id,
        public_key: *trust.key.as_bytes(),
    };
    sync_directory(&recovered).map_err(err)?;
    // Once selecting the verified copy, retain it even if publication is uncertain.
    let _kept = staging.keep();
    selection.previous = selection.current.replace(target);
    selection.write(root)
}

#[cfg(unix)]
pub(crate) fn restore_key(root: &LibraryOwner, input: &mut File) -> Result<()> {
    let encoded = read_key(input)?;
    let path = selected_path(root)?;
    if path == root.path() {
        return root.restore_key(&encoded);
    }
    LibraryOwner::acquire(&path)?.restore_key(&encoded)
}

pub(crate) fn switch_previous(root: &LibraryOwner, active: &Path) -> Result<()> {
    let mut selection = Selection::read(root)?;
    selection.require_no_pending(root, Some(active))?;
    if let Some(target) = &selection.previous {
        let path = target.verified_path(root)?;
        LibraryOwner::acquire(&path)?.check_existing()?;
    } else if selection.current.is_some() {
        root.check_existing()?;
    } else {
        return Err("LibrarySelectionNoPrevious".into());
    }
    std::mem::swap(&mut selection.current, &mut selection.previous);
    selection.write(root)
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::io::SeekFrom;

    #[test]
    fn archive_checks_chunk_order_digest_and_eof() {
        let first = vec![0x7a; CHUNK_BYTES];
        let last = b"last SQLite bytes";
        let mut digest = Sha256::new();
        digest.update(&first);
        digest.update(last);
        let mut manifest = Manifest {
            version: 1,
            database_bytes: (first.len() + last.len()) as u64,
            database_sha256: digest.finalize().to_vec(),
            chunk_bytes: CHUNK_BYTES as u32,
            public_key: vec![0; 32],
            ..Manifest::default()
        };
        let mut file = tempfile::tempfile().unwrap();
        file.write_all(MAGIC).unwrap();
        frame(&mut file, &manifest).unwrap();
        let first_chunk = file.stream_position().unwrap();
        frame(
            &mut file,
            &Chunk {
                index: 0,
                payload: first.clone(),
            },
        )
        .unwrap();
        let last_chunk = file.stream_position().unwrap();
        frame(
            &mut file,
            &Chunk {
                index: 1,
                payload: last.to_vec(),
            },
        )
        .unwrap();
        let mut data = Vec::new();
        assert_eq!(read_manifest(&mut file).unwrap(), manifest);
        read_chunks(&mut file, &manifest, &mut data).unwrap();
        assert_eq!(data, [first.as_slice(), last].concat());

        manifest.database_sha256[0] ^= 1;
        file.seek(SeekFrom::Start(first_chunk)).unwrap();
        assert!(read_chunks(&mut file, &manifest, std::io::sink()).is_err());
        manifest.database_sha256[0] ^= 1;
        file.write_all(&[0xff]).unwrap();
        file.seek(SeekFrom::Start(first_chunk)).unwrap();
        assert!(read_chunks(&mut file, &manifest, std::io::sink()).is_err());

        file.set_len(last_chunk).unwrap();
        file.seek(SeekFrom::Start(last_chunk)).unwrap();
        frame(
            &mut file,
            &Chunk {
                index: 0,
                payload: last.to_vec(),
            },
        )
        .unwrap();
        file.seek(SeekFrom::Start(first_chunk)).unwrap();
        assert!(read_chunks(&mut file, &manifest, std::io::sink()).is_err());
    }

    #[test]
    fn selection_blocks_switch_until_restart_and_rejects_path_escape() {
        let dir = tempfile::tempdir().unwrap();
        let root = LibraryOwner::acquire(&dir.path().join(DATABASE)).unwrap();
        assert_eq!(selected_path(&root).unwrap(), root.path());
        let mut selection = Selection::read(&root).unwrap();
        selection.current = Some(Target {
            folder: "library-Test01".into(),
            log_id: "test".into(),
            public_key: [0; 32],
        });
        selection.write(&root).unwrap();
        let current = Selection::read(&root).unwrap().current_path(&root);
        assert_ne!(current, root.path());
        assert_eq!(status(&root, root.path()).unwrap(), (true, false));
        assert_eq!(
            switch_previous(&root, root.path()).unwrap_err(),
            "LibrarySelectionRestartRequired"
        );
        assert!(selected_path(&root).is_err());
        selection.current.as_mut().unwrap().folder = "../outside".into();
        selection.write(&root).unwrap();
        assert_eq!(selected_path(&root).unwrap_err(), INVALID_SELECTION);
    }
}
