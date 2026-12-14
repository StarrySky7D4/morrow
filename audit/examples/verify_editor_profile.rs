//! Read-only check for the initial local selection in a closed Windows editor fixture.
//! Construct the only permitted record from the known directory and its own identity.
//! Never follow the path inside the selection, activate a registry or open a session.
#![deny(unsafe_code)]

#[cfg(windows)]
mod windows {
    use morrow_audit::{keys::Key, session::key_path};
    use prost::Message;
    use sha2::{Digest, Sha256};
    use std::{
        fs::{self, File},
        io::Read,
        os::windows::fs::{MetadataExt, OpenOptionsExt},
        path::Path,
    };

    mod proto {
        include!(concat!(env!("OUT_DIR"), "/morrow.library.rs"));
    }

    type Result<T> = std::result::Result<T, Box<dyn std::error::Error>>;

    fn regular(path: &Path) -> Result<()> {
        let metadata = fs::symlink_metadata(path)?;
        if !metadata.is_file() || metadata.file_attributes() & 0x400 != 0 {
            return Err("expected a regular editor fixture file".into());
        }
        Ok(())
    }

    pub fn verify(directory: &Path) -> Result<String> {
        let root = directory.canonicalize()?;
        if !matches!(
            root.file_name().and_then(|s| s.to_str()),
            Some("store" | "store-a" | "store-a-other")
        ) || fs::symlink_metadata(directory)?.file_attributes() & 0x400 != 0
        {
            return Err("expected a local editor fixture".into());
        }
        let database = root.join("workbench.db");
        let key = key_path(&database)?;
        let pointer = root.join("active-library.pb.lz4");
        for path in [&root.join("active-library.lock"), &database, &pointer, &key] {
            regular(path)?;
        }
        let mut bytes = Vec::new();
        let file = File::options()
            .read(true)
            .share_mode(1)
            .custom_flags(0x00200000) // FILE_FLAG_OPEN_REPARSE_POINT
            .open(pointer)?;
        let metadata = file.metadata()?;
        if !metadata.is_file() || metadata.file_attributes() & 0x400 != 0 {
            return Err("redirected library selection".into());
        }
        (&file).take(32769).read_to_end(&mut bytes)?;
        if metadata.len() != bytes.len() as u64
            || !(44..=32768).contains(&bytes.len())
            || &bytes[..8] != b"MORROWL1"
        {
            return Err("invalid library selection".into());
        }
        let trust = Key::load(&key)?.trust();
        let initial = proto::Selection {
            version: 1,
            generation: 1,
            directory: root.to_str().ok_or("invalid fixture path")?.into(),
            log_id: trust.id,
            public_key: trust.key.as_bytes().to_vec(),
            previous_directory: String::new(),
        }
        .encode_to_vec();
        if initial.len() > 16384
            || bytes[8..40] != Sha256::digest(&initial)[..]
            || bytes[40..] != lz4_flex::block::compress_prepend_size(&initial)
        {
            return Err("expected the original local library selection".into());
        }
        Ok(format!("{:x}", Sha256::digest(&bytes)))
    }

    #[cfg(test)]
    mod tests {
        use super::*;
        use morrow_audit::library::Registry;

        #[test]
        fn initial_selection_only() {
            let temp = tempfile::tempdir().unwrap();
            let root = temp.path().join("store");
            let other = temp.path().join("store-a-other");
            for directory in [&root, &other] {
                let mut registry = Registry::open(directory).unwrap();
                drop(registry.open_session(Default::default()).unwrap());
                drop(registry);
                verify(directory).unwrap();
            }
            let file = root.join("active-library.pb.lz4");
            let original = fs::read(&file).unwrap();
            fs::write(
                &file,
                fs::read(other.join("active-library.pb.lz4")).unwrap(),
            )
            .unwrap();
            assert!(verify(&root).is_err());
            fs::write(&file, &original).unwrap();
            let key = root.join("workbench.db.audit-key");
            let saved_key = fs::read(&key).unwrap();
            fs::copy(other.join("workbench.db.audit-key"), &key).unwrap();
            assert!(verify(&root).is_err());
            fs::write(&key, saved_key).unwrap();
            let mut corrupt = original.clone();
            corrupt[8] ^= 1;
            fs::write(&file, corrupt).unwrap();
            assert!(verify(&root).is_err());
            fs::write(&file, &original).unwrap();
            Registry::open(&root).unwrap().activate(&root).unwrap();
            assert!(verify(&root).is_err());
            fs::remove_file(&file).unwrap();
            assert!(verify(&root).is_err());
            assert!(!file.exists());
        }
    }
}

#[cfg(windows)]
fn main() -> Result<(), Box<dyn std::error::Error>> {
    let mut args = std::env::args_os().skip(1);
    let directory = args.next().ok_or("missing editor fixture")?;
    if args.next().is_some() {
        return Err("expected one editor fixture".into());
    }
    println!("{}", windows::verify(std::path::Path::new(&directory))?);
    Ok(())
}

#[cfg(not(windows))]
fn main() {
    panic!("Windows editor fixture required");
}
