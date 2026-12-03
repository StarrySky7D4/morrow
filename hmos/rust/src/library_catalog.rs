//! App-owned library selection. The root lease spans each active workbench.
use crate::library_protection::{
    DATABASE, LibraryOwner, private_file_options, supports_protection, sync_directory,
};
use crate::{Result, err};
use morrow_core::audit::TrustedLog;
use morrow_core::store::{AuditBindingState, Store};
use serde::{Deserialize, Serialize};
use std::collections::BTreeSet;
use std::fs;
use std::io::{ErrorKind, Read, Write};
use std::path::{Path, PathBuf};

const SELECTOR: &str = "hmos-library-selection-v1.json";
const ORIGINAL: &str = "original";
const MAX_LIBRARIES: usize = 32;
const MAX_SELECTOR_BYTES: u64 = 64 * 1024;
const INVALID: &str = "LibrarySelectionInvalid";
const UNKNOWN: &str = "LibrarySelectionWriteUnknown";

#[derive(Clone, Copy, Debug, Deserialize, Serialize)]
#[serde(rename_all = "snake_case")]
pub(crate) enum LibraryKind {
    Created,
    Recovered,
    WindowsImport,
}

impl LibraryKind {
    fn parent(self) -> &'static str {
        match self {
            Self::Created | Self::WindowsImport => "libraries",
            Self::Recovered => "recovered",
        }
    }
}

#[derive(Deserialize, Serialize)]
#[serde(deny_unknown_fields)]
struct Target {
    folder: String,
    log_id: String,
    public_key: [u8; 32],
    kind: LibraryKind,
    name: String,
    // v127 used the original app paths for both of its recorded targets.
    legacy_files: bool,
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
struct LegacyTarget {
    folder: String,
    log_id: String,
    public_key: [u8; 32],
}

impl From<LegacyTarget> for Target {
    fn from(old: LegacyTarget) -> Self {
        Self {
            folder: old.folder,
            log_id: old.log_id,
            public_key: old.public_key,
            kind: LibraryKind::Recovered,
            name: String::new(),
            legacy_files: true,
        }
    }
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
struct LegacySelection {
    version: u32,
    current: Option<LegacyTarget>,
    previous: Option<LegacyTarget>,
}

#[derive(Deserialize)]
#[serde(untagged)]
enum StoredSelection {
    Current(Selection),
    Legacy(LegacySelection),
}

#[derive(Deserialize, Serialize)]
#[serde(deny_unknown_fields)]
pub(crate) struct Selection {
    version: u32,
    current: String,
    previous: Option<String>,
    libraries: Vec<Target>,
}

#[derive(Debug, Serialize)]
pub(crate) struct CatalogView {
    current: String,
    #[serde(skip_serializing_if = "Option::is_none")]
    active: Option<String>,
    supported: bool,
    entries: Vec<EntryView>,
}

#[derive(Debug, Serialize)]
struct EntryView {
    id: String,
    name: String,
    file_present: bool,
    #[serde(skip_serializing_if = "Option::is_none")]
    kind: Option<LibraryKind>,
}

pub(crate) fn directory(owner: &LibraryOwner) -> &Path {
    // The canonical database parent is established with the lease.
    owner.path().parent().unwrap()
}

fn valid_folder(folder: &str) -> bool {
    folder.strip_prefix("library-").is_some_and(|suffix| {
        suffix.len() == 6 && suffix.bytes().all(|byte| byte.is_ascii_alphanumeric())
    })
}

fn valid_name(name: &str) -> bool {
    name == name.trim() && name.chars().count() <= 60 && !name.chars().any(char::is_control)
}

fn check_directory(path: &Path) -> Result<()> {
    if !fs::symlink_metadata(path).is_ok_and(|info| info.is_dir())
        || path.canonicalize().map_err(|_| INVALID)? != path
    {
        return Err(INVALID.into());
    }
    Ok(())
}

fn database_present(path: &Path) -> bool {
    fs::symlink_metadata(path).is_ok_and(|info| info.is_file())
}

impl Target {
    fn path(&self, root: &LibraryOwner) -> PathBuf {
        directory(root)
            .join(self.kind.parent())
            .join(&self.folder)
            .join(DATABASE)
    }

    fn verified_path(&self, root: &LibraryOwner) -> Result<PathBuf> {
        let path = self.path(root);
        check_directory(&directory(root).join(self.kind.parent()))?;
        check_directory(path.parent().unwrap())?;
        if !database_present(&path) {
            return Err("LibraryProtectionDatabaseMissing".into());
        }
        match Store::audit_binding_status(&path).map_err(err)? {
            AuditBindingState::Bound(binding)
                if binding.log_id == self.log_id && binding.public_key == self.public_key =>
            {
                Ok(path)
            }
            _ => Err(INVALID.into()),
        }
    }
}

impl Selection {
    pub(crate) fn read(root: &LibraryOwner) -> Result<Self> {
        let path = directory(root).join(SELECTOR);
        match fs::symlink_metadata(&path) {
            Ok(info) if info.is_file() && (1..=MAX_SELECTOR_BYTES).contains(&info.len()) => {}
            Err(error) if error.kind() == ErrorKind::NotFound => {
                return Ok(Self {
                    version: 2,
                    current: ORIGINAL.into(),
                    previous: None,
                    libraries: vec![],
                });
            }
            _ => return Err(INVALID.into()),
        }
        let mut bytes = Vec::new();
        private_file_options()
            .read(true)
            .open(path)
            .map_err(err)?
            .take(MAX_SELECTOR_BYTES + 1)
            .read_to_end(&mut bytes)
            .map_err(err)?;
        if bytes.len() as u64 > MAX_SELECTOR_BYTES {
            return Err(INVALID.into());
        }
        let value: StoredSelection = serde_json::from_slice(&bytes).map_err(|_| INVALID)?;
        let selection = match value {
            StoredSelection::Current(selection) => selection,
            StoredSelection::Legacy(old)
                if old.version == 1 && (old.current.is_some() || old.previous.is_some()) =>
            {
                let current = old
                    .current
                    .as_ref()
                    .map_or(ORIGINAL, |target| target.folder.as_str())
                    .to_owned();
                let previous = old
                    .previous
                    .as_ref()
                    .map_or(ORIGINAL, |target| target.folder.as_str())
                    .to_owned();
                Self {
                    version: 2,
                    current,
                    previous: Some(previous),
                    libraries: old
                        .current
                        .into_iter()
                        .chain(old.previous)
                        .map(Target::from)
                        .collect(),
                }
            }
            _ => return Err(INVALID.into()),
        };
        selection.validate()?;
        Ok(selection)
    }

    fn validate(&self) -> Result<()> {
        let mut ids = BTreeSet::from([ORIGINAL]);
        if self.version != 2
            || self.libraries.len() > MAX_LIBRARIES
            || self.libraries.iter().any(|target| {
                !valid_folder(&target.folder)
                    || !valid_name(&target.name)
                    || !ids.insert(&target.folder)
            })
            || !ids.contains(self.current.as_str())
            || self
                .previous
                .as_ref()
                .is_some_and(|id| id == &self.current || !ids.contains(id.as_str()))
        {
            return Err(INVALID.into());
        }
        Ok(())
    }

    fn write(&self, root: &LibraryOwner) -> Result<()> {
        self.validate()?;
        let parent = directory(root);
        let bytes = serde_json::to_vec(self).map_err(err)?;
        if bytes.len() as u64 > MAX_SELECTOR_BYTES {
            return Err(INVALID.into());
        }
        let mut staged = tempfile::NamedTempFile::new_in(parent).map_err(err)?;
        staged.write_all(&bytes).map_err(err)?;
        staged.as_file().sync_all().map_err(err)?;
        let path = parent.join(SELECTOR);
        let published = staged.persist(&path).map_err(|_| UNKNOWN)?;
        published.sync_all().map_err(|_| UNKNOWN)?;
        sync_directory(parent).map_err(|_| UNKNOWN)?;
        let mut actual = Vec::new();
        private_file_options()
            .read(true)
            .open(path)
            .map_err(|_| UNKNOWN)?
            .take(MAX_SELECTOR_BYTES + 1)
            .read_to_end(&mut actual)
            .map_err(|_| UNKNOWN)?;
        if actual != bytes {
            return Err(UNKNOWN.into());
        }
        Ok(())
    }

    fn get(&self, id: &str) -> Result<Option<&Target>> {
        if id == ORIGINAL {
            return Ok(None);
        }
        self.libraries
            .iter()
            .find(|target| target.folder == id)
            .map(Some)
            .ok_or_else(|| "LibrarySelectionNotFound".into())
    }

    pub(crate) fn selected(&self, root: &LibraryOwner) -> Result<(PathBuf, String)> {
        match self.get(&self.current)? {
            Some(target) => Ok((
                target.verified_path(root)?,
                if target.legacy_files {
                    String::new()
                } else {
                    target.folder.clone()
                },
            )),
            None => Ok((root.path().to_owned(), String::new())),
        }
    }

    fn current_matches(&self, root: &LibraryOwner, active: &Path) -> bool {
        match self.get(&self.current) {
            Ok(Some(target)) => target.path(root) == active,
            Ok(None) => root.path() == active,
            Err(_) => false,
        }
    }

    pub(crate) fn require_no_pending(
        &self,
        root: &LibraryOwner,
        active: Option<&Path>,
    ) -> Result<()> {
        if active.is_some_and(|path| !self.current_matches(root, path)) {
            return Err("LibrarySelectionRestartRequired".into());
        }
        Ok(())
    }

    pub(crate) fn status(&self, root: &LibraryOwner, active: &Path) -> Result<(bool, bool)> {
        let pending = !self.current_matches(root, active);
        let can_switch = !pending
            && self.previous.as_ref().is_some_and(|id| match self.get(id) {
                Ok(Some(target)) => database_present(&target.path(root)),
                Ok(None) => database_present(root.path()),
                Err(_) => false,
            });
        Ok((pending, can_switch))
    }

    pub(crate) fn view(&self, root: &LibraryOwner, active: Option<&Path>) -> Result<CatalogView> {
        let mut entries = vec![EntryView {
            id: ORIGINAL.into(),
            name: String::new(),
            file_present: database_present(root.path()),
            kind: None,
        }];
        let mut active_id = active
            .filter(|path| *path == root.path())
            .map(|_| ORIGINAL.to_owned());
        for target in &self.libraries {
            let path = target.path(root);
            if active.is_some_and(|open| path == open) {
                active_id = Some(target.folder.clone());
            }
            entries.push(EntryView {
                id: target.folder.clone(),
                name: target.name.clone(),
                file_present: database_present(&path),
                kind: Some(target.kind),
            });
        }
        if active.is_some() && active_id.is_none() {
            return Err(INVALID.into());
        }
        Ok(CatalogView {
            current: self.current.clone(),
            active: active_id,
            supported: supports_protection(),
            entries,
        })
    }

    pub(crate) fn choose(
        &mut self,
        root: &LibraryOwner,
        active: Option<&Path>,
        id: &str,
    ) -> Result<()> {
        self.require_no_pending(root, active)?;
        if id == self.current {
            return Err("LibrarySelectionAlreadySelected".into());
        }
        match self.get(id)? {
            Some(target) => {
                let path = target.verified_path(root)?;
                LibraryOwner::acquire(&path)?.check_existing()?;
            }
            None => root.check_existing()?,
        }
        self.previous = Some(std::mem::replace(&mut self.current, id.to_owned()));
        self.write(root)
    }

    pub(crate) fn choose_previous(&mut self, root: &LibraryOwner, active: &Path) -> Result<()> {
        self.require_no_pending(root, Some(active))?;
        let id = self.previous.clone().ok_or("LibrarySelectionNoPrevious")?;
        self.choose(root, Some(active), &id)
    }

    pub(crate) fn stage(
        &self,
        root: &LibraryOwner,
        kind: LibraryKind,
    ) -> Result<tempfile::TempDir> {
        if self.libraries.len() == MAX_LIBRARIES {
            return Err("LibrarySelectionLimit".into());
        }
        let parent = directory(root).join(kind.parent());
        match fs::create_dir(&parent) {
            Ok(()) => sync_directory(directory(root)).map_err(err)?,
            Err(error) if error.kind() == ErrorKind::AlreadyExists => {}
            Err(error) => return Err(err(error)),
        }
        check_directory(&parent)?;
        tempfile::Builder::new()
            .prefix("library-")
            .rand_bytes(6)
            .tempdir_in(&parent)
            .map_err(err)
    }

    pub(crate) fn register(
        &mut self,
        root: &LibraryOwner,
        staging: tempfile::TempDir,
        kind: LibraryKind,
        name: String,
        trust: TrustedLog,
    ) -> Result<()> {
        let folder = staging
            .path()
            .file_name()
            .and_then(|name| name.to_str())
            .ok_or(INVALID)?
            .to_owned();
        if self.libraries.iter().any(|target| target.folder == folder) {
            return Err(INVALID.into());
        }
        sync_directory(staging.path()).map_err(err)?;
        sync_directory(staging.path().parent().ok_or(INVALID)?).map_err(err)?;
        // Do not remove a verified directory once its publication is attempted.
        let _retained = staging.keep();
        self.libraries.push(Target {
            folder: folder.clone(),
            name,
            kind,
            log_id: trust.id,
            public_key: *trust.key.as_bytes(),
            legacy_files: false,
        });
        self.previous = Some(std::mem::replace(&mut self.current, folder));
        self.write(root)
    }

    pub(crate) fn create(
        &mut self,
        root: &LibraryOwner,
        active: Option<&Path>,
        requested_name: &str,
    ) -> Result<()> {
        self.require_no_pending(root, active)?;
        let name = requested_name.trim();
        if name.is_empty() || !valid_name(name) {
            return Err("LibrarySelectionNameInvalid".into());
        }
        if !supports_protection() {
            return Err("LibraryProtectionUnavailable".into());
        }
        let staging = self.stage(root, LibraryKind::Created)?;
        let database = staging.path().join(DATABASE);
        let owner = LibraryOwner::acquire(&database)?;
        let (store, audit) = owner.open()?;
        let trust = audit.ok_or("LibraryProtectionUnavailable")?.trust().clone();
        drop(store);
        drop(owner);
        drop(Store::open_read_only_audited(&database, trust.clone()).map_err(err)?);
        private_file_options()
            .read(true)
            .write(true)
            .open(database)
            .and_then(|file| file.sync_all())
            .map_err(err)?;
        self.register(root, staging, LibraryKind::Created, name.to_owned(), trust)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn v127_copies_are_retained_and_invalid_targets_cannot_escape() {
        let dir = tempfile::tempdir().unwrap();
        let root = LibraryOwner::acquire(&dir.path().join(DATABASE)).unwrap();
        let mut selection = Selection::read(&root).unwrap();
        assert_eq!(selection.selected(&root).unwrap().0, root.path());
        let original_saved = serde_json::json!({
            "version": 1,
            "current": {"folder":"library-Test01","log_id":"test","public_key": vec![0;32]},
            "previous": {"folder":"library-Test02","log_id":"test","public_key": vec![0;32]},
        });
        let file = directory(&root).join(SELECTOR);
        fs::write(&file, serde_json::to_vec(&original_saved).unwrap()).unwrap();
        selection = Selection::read(&root).unwrap();
        assert_eq!(selection.current, "library-Test01");
        assert_eq!(selection.previous.as_deref(), Some("library-Test02"));
        assert!(selection.libraries.iter().all(|target| target.legacy_files));
        assert_eq!(selection.status(&root, root.path()).unwrap(), (true, false));
        assert_eq!(
            selection
                .choose(&root, Some(root.path()), ORIGINAL)
                .unwrap_err(),
            "LibrarySelectionRestartRequired"
        );
        assert!(selection.selected(&root).is_err());
        selection.write(&root).unwrap();
        assert_eq!(Selection::read(&root).unwrap().libraries.len(), 2);

        let mut invalid = original_saved;
        invalid["current"]["folder"] = "../outside".into();
        fs::write(&file, serde_json::to_vec(&invalid).unwrap()).unwrap();
        assert_eq!(Selection::read(&root).err().unwrap(), INVALID);
    }
}
