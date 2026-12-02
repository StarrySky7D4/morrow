use std::{
    collections::BTreeMap,
    fs::{self, File, OpenOptions},
    io::{Read, Write},
    path::{Path, PathBuf},
};

use base64::{Engine as _, engine::general_purpose::STANDARD};
use morrow_core::plugin_package::{MAX_PACKAGE_BYTES, Package, catalog::Catalog, registry::MAX_SELECTIONS};
use serde::{Deserialize, Serialize};
use serde_json::{Value, json};

use crate::{
    Result, err, hex,
    theme_runtime::{self, ARTWORK_CHUNK, ThemeRender},
    unhex,
};

const STATE_LIMIT: u64 = 1024 * 1024;

#[derive(Default, Deserialize)]
#[serde(default, deny_unknown_fields)]
pub(crate) struct ThemeRequest {
    pub(crate) revision: String,
    id: String,
    digest: String,
    offset: usize,
    override_materials: bool,
}

#[cfg(test)]
mod tests {
    use super::*;
    use sha2::Digest;

    const PACKAGE: &[u8] = include_bytes!("../tests/fixtures/theme/morrow-mid-autumn-1.0.0.morrowplugin");
    const ID: &str = "org.morrow.theme.mid-autumn";

    fn request(revision: u64, sha256: &str) -> ThemeRequest {
        ThemeRequest { revision: revision.to_string(), id: ID.into(), digest: sha256.into(), ..ThemeRequest::default() }
    }

    #[test]
    fn actual_windows_theme_import_previews_without_writing_and_remains_disabled_until_selected() {
        let root = tempfile::tempdir().unwrap();
        let mut themes = ThemeWorkspace::open(root.path()).unwrap();
        let preview = themes.import("theme_inspect", request(0, ""), &mut &PACKAGE[..]).unwrap();
        let sha256 = preview["digest"].as_str().unwrap();
        assert_eq!(preview["id"], ID);
        assert!(!root.path().join("themes.json").exists());
        assert!(themes.import("theme_import", request(0, &"0".repeat(64)), &mut &PACKAGE[..]).is_err());
        assert!(themes.import("theme_import", request(1, sha256), &mut &PACKAGE[..]).is_err());
        let imported = themes.import("theme_import", request(0, sha256), &mut &PACKAGE[..]).unwrap();
        assert!(imported["active"].is_null());
        assert_eq!(imported["revision"], "1");
        assert!(themes.execute("theme_activate", request(1, sha256)).is_err());
        let rendered = themes.execute("theme_prepare", request(1, sha256)).unwrap();
        assert_eq!(rendered["description"]["id"], ID);
        let art = &rendered["description"]["artwork"];
        let mut artwork = Vec::new();
        while artwork.len() < art["bytes"].as_u64().unwrap() as usize {
            let mut part = request(1, sha256);
            part.offset = artwork.len();
            let frame = themes.execute("theme_artwork", part).unwrap();
            assert_eq!(frame["digest"], sha256);
            assert_eq!(frame["offset"], artwork.len());
            artwork.extend(STANDARD.decode(frame["chunk"].as_str().unwrap()).unwrap());
        }
        assert_eq!(hex(&sha2::Sha256::digest(&artwork)), art["sha256"]);
        assert_eq!(themes.execute("theme_activate", request(1, sha256)).unwrap()["active"], ID);
        assert!(themes.execute("theme_remove", request(1, sha256)).is_err());
        let mut override_request = request(2, sha256);
        override_request.override_materials = true;
        themes.execute("theme_override", override_request).unwrap();
        drop(themes);

        let mut reopened = ThemeWorkspace::open(root.path()).unwrap();
        let view = reopened.execute("theme_list", ThemeRequest::default()).unwrap();
        assert_eq!(view["active"], ID);
        assert_eq!(view["entries"][0]["overrideMaterials"], true);
        assert_eq!(reopened.execute("theme_deactivate", request(3, sha256)).unwrap()["active"], Value::Null);
        let removed = reopened.execute("theme_remove", request(4, sha256)).unwrap();
        assert!(removed["entries"].as_array().unwrap().is_empty());
    }

    #[test]
    fn non_theme_and_guest_with_non_theme_import_cannot_become_active() {
        let root = tempfile::tempdir().unwrap();
        let mut themes = ThemeWorkspace::open(root.path()).unwrap();
        assert!(themes.import("theme_inspect", request(0, ""), &mut b"not a package".as_slice()).is_err());
        let package = Package::decode(PACKAGE).unwrap();
        let mut manifest = package.manifest().clone();
        manifest.requested_capabilities.push(morrow_core::plugin_package::proto::Capability::ReadContent as i32);
        let disallowed = Package::build(manifest, package.module()).unwrap();
        assert!(themes.import("theme_inspect", request(0, ""), &mut disallowed.archive()).is_err());

        let mut module = package.module().to_vec();
        let import = b"morrow_task_v1";
        let position = module.windows(import.len()).position(|name| name == import).unwrap();
        module[position..position + import.len()].copy_from_slice(b"morrow_file_v1");
        let mut manifest = package.manifest().clone();
        manifest.module_sha256 = sha2::Sha256::digest(&module).to_vec();
        let disallowed = Package::build(manifest, &module).unwrap();
        let sha256 = hex(&disallowed.digest());
        themes.import("theme_import", request(0, &sha256), &mut disallowed.archive()).unwrap();
        assert!(themes.execute("theme_prepare", request(1, &sha256)).is_err());
        assert!(themes.execute("theme_activate", request(1, &sha256)).is_err());
        assert!(themes.execute("theme_list", ThemeRequest::default()).unwrap()["active"].is_null());
    }
}

#[derive(Clone, Deserialize, Serialize)]
#[serde(deny_unknown_fields)]
struct Installed {
    version: String,
    name: String,
    digest: String,
    override_materials: bool,
}

#[derive(Clone, Default, Deserialize, Serialize)]
#[serde(deny_unknown_fields)]
struct State {
    revision: u64,
    active: Option<String>,
    entries: BTreeMap<String, Installed>,
}

struct Prepared {
    id: String,
    digest: String,
    render: ThemeRender,
}

pub(crate) struct ThemeWorkspace {
    root: PathBuf,
    catalog: Catalog,
    _lease: File,
    state: State,
    prepared: Option<Prepared>,
}

pub(crate) struct Session {
    root: PathBuf,
    workspace: Option<ThemeWorkspace>,
}

impl Session {
    pub(crate) fn new(root: PathBuf) -> Self { Self { root, workspace: None } }

    pub(crate) fn get(&mut self) -> Result<&mut ThemeWorkspace> {
        if self.workspace.is_none() { self.workspace = Some(ThemeWorkspace::open(&self.root)?); }
        self.workspace.as_mut().ok_or_else(|| "ThemeWorkspaceUnavailable".into())
    }
}

fn checked_path(path: &Path, directory: bool) -> Result<bool> {
    match fs::symlink_metadata(path) {
        Ok(info) if directory && info.file_type().is_dir() || !directory && info.file_type().is_file() => Ok(true),
        Ok(_) => Err("ThemeWorkspaceFileType".into()),
        Err(error) if error.kind() == std::io::ErrorKind::NotFound => Ok(false),
        Err(error) => Err(err(error)),
    }
}

fn digest(value: &str) -> Result<[u8; 32]> {
    if value.len() != 64 { return Err("ThemeDigestInvalid".into()); }
    unhex(value)?.try_into().map_err(|_| "ThemeDigestInvalid".into())
}

fn installed(package: &Package) -> Installed {
    Installed { version: package.manifest().package_version.clone(), name: package.manifest().display_name.clone(),
        digest: hex(&package.digest()), override_materials: false }
}

impl ThemeWorkspace {
    pub(crate) fn open(root: &Path) -> Result<Self> {
        checked_path(root, true)?;
        fs::create_dir_all(root).map_err(err)?;
        let catalog = root.join("packages");
        checked_path(&catalog, true)?;
        let lock = root.join("themes.lock");
        checked_path(&lock, false)?;
        let lease = OpenOptions::new().read(true).write(true).create(true).truncate(false)
            .open(lock).map_err(err)?;
        lease.try_lock().map_err(|_| "ThemeWorkspaceBusy")?;
        let state_path = root.join("themes.json");
        let mut state = State::default();
        if checked_path(&state_path, false)? {
            let mut bytes = Vec::new();
            File::open(state_path).map_err(err)?.take(STATE_LIMIT + 1).read_to_end(&mut bytes).map_err(err)?;
            if bytes.len() as u64 > STATE_LIMIT { return Err("ThemeWorkspaceInvalid".into()); }
            state = serde_json::from_slice(&bytes).map_err(|_| "ThemeWorkspaceInvalid")?;
            if state.entries.len() > MAX_SELECTIONS
                || state.active.as_ref().is_some_and(|id| !state.entries.contains_key(id))
                || state.entries.values().any(|entry| digest(&entry.digest).is_err() || semver::Version::parse(&entry.version).is_err())
            { return Err("ThemeWorkspaceInvalid".into()); }
        }
        Ok(Self {
            root: root.into(), catalog: Catalog::open(&catalog).map_err(err)?, _lease: lease, state, prepared: None,
        })
    }

    fn revision(&self, request: &ThemeRequest) -> Result<()> {
        if request.revision == self.state.revision.to_string() { Ok(()) } else { Err("ThemeRevisionChanged".into()) }
    }

    fn commit(&mut self, mut next: State) -> Result<()> {
        next.revision = self.state.revision.checked_add(1).ok_or("ThemeWorkspaceLimit")?;
        let bytes = serde_json::to_vec(&next).map_err(err)?;
        if bytes.len() as u64 > STATE_LIMIT { return Err("ThemeWorkspaceLimit".into()); }
        let destination = self.root.join("themes.json");
        checked_path(&destination, false)?;
        let mut temporary = tempfile::NamedTempFile::new_in(&self.root).map_err(err)?;
        temporary.write_all(&bytes).map_err(err)?;
        temporary.as_file().sync_all().map_err(err)?;
        temporary.persist(destination).map_err(err)?;
        self.state = next;
        Ok(())
    }

    fn view(&self) -> Value {
        let entries: Vec<Value> = self.state.entries.iter().map(|(id, item)| json!({
            "id": id, "name": item.name, "version": item.version, "digest": item.digest,
            "overrideMaterials": item.override_materials,
        })).collect();
        json!({ "entries": entries, "active": self.state.active, "revision": self.state.revision.to_string() })
    }

    fn selected(&self, request: &ThemeRequest) -> Result<&Installed> {
        self.state.entries.get(&request.id).filter(|entry| entry.digest == request.digest)
            .ok_or_else(|| "ThemeSelectionChanged".into())
    }

    pub(crate) fn import(&mut self, action: &str, request: ThemeRequest, source: &mut impl Read) -> Result<Value> {
        self.revision(&request)?;
        let mut archive = Vec::new();
        source.take(MAX_PACKAGE_BYTES as u64 + 1).read_to_end(&mut archive).map_err(err)?;
        let package = Package::decode(&archive).map_err(|_| "ThemePackageInvalid")?;
        theme_runtime::validate_profile(&package)?;
        let id = &package.manifest().package_id;
        let mut entry = installed(&package);
        if action == "theme_inspect" {
            return Ok(json!({ "id": id, "digest": entry.digest, "version": entry.version, "name": entry.name }));
        }
        if request.id != *id || request.digest != entry.digest { return Err("ThemeSelectionChanged".into()); }
        if let Some(previous) = self.state.entries.get(id) {
            if previous.digest == entry.digest {
                self.catalog.load(package.digest()).map_err(err)?;
                return Ok(self.view());
            }
            let old = semver::Version::parse(&previous.version).map_err(err)?;
            let new = semver::Version::parse(&entry.version).map_err(err)?;
            if new.cmp_precedence(&old) != std::cmp::Ordering::Greater { return Err("ThemeUpgradeRequired".into()); }
            entry.override_materials = previous.override_materials;
        } else if self.state.entries.len() == MAX_SELECTIONS {
            return Err("ThemeWorkspaceLimit".into());
        }
        self.catalog.install(&package).map_err(err)?;
        let mut next = self.state.clone();
        if next.active.as_ref() == Some(id) { next.active = None; }
        next.entries.insert(id.clone(), entry);
        self.commit(next)?;
        Ok(self.view())
    }

    pub(crate) fn execute(&mut self, action: &str, request: ThemeRequest) -> Result<Value> {
        if action == "theme_list" { return Ok(self.view()); }
        self.revision(&request)?;
        self.selected(&request)?;
        match action {
            "theme_prepare" => {
                let package = self.catalog.load(digest(&request.digest)?).map_err(err)?;
                if package.manifest().package_id != request.id { return Err("ThemeSelectionChanged".into()); }
                let render = theme_runtime::render(&package)?;
                let result = json!({"id": request.id, "digest": request.digest, "description": render.description});
                self.prepared = Some(Prepared { id: request.id, digest: request.digest, render });
                return Ok(result);
            }
            "theme_artwork" => {
                let prepared = self.prepared.as_ref().filter(|p| p.id == request.id && p.digest == request.digest)
                    .ok_or("ThemeSelectionChanged")?;
                if request.offset >= prepared.render.artwork.len() || request.offset % ARTWORK_CHUNK != 0 {
                    return Err("ThemeArtworkInvalid".into());
                }
                let end = (request.offset + ARTWORK_CHUNK).min(prepared.render.artwork.len());
                return Ok(json!({ "id": request.id, "digest": request.digest, "offset": request.offset,
                    "chunk": STANDARD.encode(&prepared.render.artwork[request.offset..end]) }));
            }
            _ => {}
        }
        let mut next = self.state.clone();
        match action {
            "theme_activate" => {
                if !self.prepared.as_ref().is_some_and(|p| p.id == request.id && p.digest == request.digest) {
                    return Err("ThemeSelectionChanged".into());
                }
                next.active = Some(request.id);
            }
            "theme_deactivate" if next.active.as_ref() == Some(&request.id) => next.active = None,
            "theme_override" if next.active.as_ref() == Some(&request.id) => {
                next.entries.get_mut(&request.id).ok_or("ThemeSelectionChanged")?.override_materials = request.override_materials;
            }
            "theme_remove" => {
                next.entries.remove(&request.id);
                if next.active.as_ref() == Some(&request.id) { next.active = None; }
            }
            _ => return Err("ThemeSelectionChanged".into()),
        }
        self.commit(next)?;
        Ok(self.view())
    }
}
