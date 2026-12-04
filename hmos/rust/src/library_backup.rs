//! HMOS-protected key files and Windows-format content library archives.
#[cfg(unix)]
use crate::file_stream::{DigestWriter, FileMetadata};
#[cfg(unix)]
use crate::library_catalog::{LibraryKind, Selection, directory};
#[cfg(unix)]
use crate::library_protection::{
    DATABASE, KEY_BYTES, KEY_FILE, LibraryAudit, LibraryOwner, private_file_options, publish_key,
    trusted_archive_key,
};
use crate::{Result, err};
use morrow_core::audit::snapshot_proto::{Chunk, Manifest};
#[cfg(unix)]
use morrow_core::store::Store;
use prost::Message;
use sha2::{Digest, Sha256};
use std::fs::File;
use std::io::{Read, Seek, Write};
#[cfg(unix)]
use std::path::Path;

const MAGIC: &[u8; 8] = b"MORROWS1";
const CHUNK_BYTES: usize = 1024 * 1024;
const MAX_DATABASE: u64 = 8 * 1024 * 1024 * 1024;
const MAX_ARCHIVE: u64 = MAX_DATABASE + 64 * 1024 * 1024;
const INVALID_ARCHIVE: &str = "LibraryBackupInvalid";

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

pub(crate) fn read_manifest(file: &mut File) -> Result<Manifest> {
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
pub(crate) fn extract_database(input: &mut File, manifest: &Manifest, path: &Path) -> Result<()> {
    let mut output = private_file_options()
        .write(true)
        .create_new(true)
        .open(path)
        .map_err(err)?;
    read_chunks(input, manifest, &mut output)?;
    output.sync_all().map_err(err)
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

#[cfg(unix)]
fn require_sealed(store: &Store) -> Result<()> {
    if store.pending_usage().map_err(err)?.0 != 0 {
        return Err("LibraryBackupSealingPending".into());
    }
    Ok(())
}

#[cfg(unix)]
fn read_key(file: &mut File) -> Result<[u8; KEY_BYTES]> {
    require_file(file, KEY_BYTES as u64)?;
    let mut encoded = [0; KEY_BYTES];
    file.read_exact(&mut encoded).map_err(|_| INVALID_ARCHIVE)?;
    if file.read(&mut [0]).map_err(err)? != 0 {
        return Err(INVALID_ARCHIVE.into());
    }
    Ok(encoded)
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
    let staging = selection.stage(root, LibraryKind::Recovered)?;
    let database = staging.path().join(DATABASE);
    extract_database(input, &manifest, &database)?;
    if Store::audit_workspace_identity_at(&database).map_err(err)? != identity {
        return Err(INVALID_ARCHIVE.into());
    }
    let restored = Store::open_read_only_audited(&database, trust.clone()).map_err(err)?;
    require_sealed(&restored)?;
    crate::library_appearance_backup::read(&restored, "")?;
    drop(restored);
    publish_key(&staging.path().join(KEY_FILE), &manifest.protected_key)?;
    selection.register(root, staging, LibraryKind::Recovered, String::new(), trust)
}

#[cfg(unix)]
pub(crate) fn restore_key(root: &LibraryOwner, input: &mut File) -> Result<()> {
    let encoded = read_key(input)?;
    let (path, _) = Selection::read(root)?.selected(root)?;
    if path == root.path() {
        return root.restore_key(&encoded);
    }
    LibraryOwner::acquire(&path)?.restore_key(&encoded)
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
}
