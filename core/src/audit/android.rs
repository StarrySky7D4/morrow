//! Audited ownership for one app-private Android library. Android protects the seed.
use super::{SigningKey, TrustedLog, sealing, sign};
use crate::{
    dispatch::HostRuntime,
    store::{AuditBindingState, Store},
};
use std::{fs::symlink_metadata, io::ErrorKind, path::Path};

pub struct AndroidAuditSession {
    runtime: HostRuntime,
    trust: TrustedLog,
    signing_key: SigningKey,
}

fn existing_file(path: &Path) -> sealing::Result<bool> {
    match symlink_metadata(path) {
        Ok(metadata) if metadata.is_file() => Ok(true),
        Ok(_) => Err("Android library requires ordinary files".into()),
        Err(error) if error.kind() == ErrorKind::NotFound => Ok(false),
        Err(error) => Err(error.into()),
    }
}

impl AndroidAuditSession {
    /// The caller holds the Android app-private owner lease for this entire session.
    pub fn open(root: &Path, seed: &[u8; 32], create: bool) -> sealing::Result<Self> {
        if !root.is_absolute() || !root.is_dir() {
            return Err("Android library directory is unavailable".into());
        }
        let root = root.canonicalize()?;
        let database = root.join("workbench.db");
        match (create, existing_file(&database)?) {
            (true, true) => return Err("Android library already exists".into()),
            (false, false) => return Err("Android library database is missing".into()),
            _ => {}
        }

        let signing_key = SigningKey::from_bytes(seed);
        let public = signing_key.verifying_key();
        let key_id: String = public
            .as_bytes()
            .iter()
            .map(|b| format!("{b:02x}"))
            .collect();
        let trust = TrustedLog {
            id: format!("android-{key_id}"),
            key: public,
        };
        if !create {
            let AuditBindingState::Bound(binding) = Store::audit_binding_status(&database)? else {
                return Err("Android library audit binding is missing".into());
            };
            if binding.log_id != trust.id || binding.public_key != *trust.key.as_bytes() {
                return Err("Android library audit key mismatch".into());
            }
        }
        let store =
            Store::open_android_audited(&database, Default::default(), create, trust.clone())?;
        Ok(Self {
            runtime: HostRuntime::new(store)?,
            trust,
            signing_key,
        })
    }

    pub fn runtime_ref(&self) -> &HostRuntime {
        &self.runtime
    }

    pub fn runtime(&mut self) -> &mut HostRuntime {
        &mut self.runtime
    }

    pub fn flush(&mut self, max_batches: u32) -> sealing::Result<sealing::Progress> {
        sealing::flush(
            self.runtime.store_local_mut(),
            &self.trust,
            max_batches,
            |segment| sign(segment, &self.trust, &self.signing_key),
            || {},
        )
    }
}
