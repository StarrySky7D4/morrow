use std::{io::Read, path::{Path, PathBuf}};

use base64::{Engine as _, engine::general_purpose::STANDARD};
use morrow_core::{
    plugin_package::{MAX_PACKAGE_BYTES, Package, catalog::Catalog, registry::Registry},
    task::{MAX_VALUE_BYTES, Transform},
};
use serde::Deserialize;
use serde_json::{Value, json};

use crate::{Result, err, hex, pure_transform::{self, Runtime}, theme_runtime};

const PAGE_SIZE: usize = 12;
const MAX_INPUT_BASE64: usize = MAX_VALUE_BYTES.div_ceil(3) * 4;

#[derive(Default, Deserialize)]
#[serde(default, deny_unknown_fields)]
pub(crate) struct Request {
    revision: String,
    id: String,
    digest: String,
    after: String,
    enabled: bool,
    handler: String,
    input: String,
}

pub(crate) fn is_package_action(action: &str) -> bool {
    matches!(action, "plugin_inspect" | "plugin_import")
}

pub(crate) struct Workspace {
    catalog: Catalog,
    registry: Registry,
}

pub(crate) struct Session {
    root: PathBuf,
    workspace: Option<Workspace>,
}

impl Session {
    pub(crate) fn new(root: PathBuf) -> Self { Self { root, workspace: None } }

    pub(crate) fn get(&mut self) -> Result<&mut Workspace> {
        if self.workspace.is_none() { self.workspace = Some(Workspace::open(&self.root)?); }
        self.workspace.as_mut().ok_or_else(|| "PluginLibraryUnavailable".into())
    }
}

fn entry(package: &Package, enabled: bool) -> Value {
    let manifest = package.manifest();
    let handlers: Vec<Value> = manifest.transform_handlers.iter().map(|handler| json!({
        "name": handler.handler,
        "inputType": handler.input_type,
        "outputType": handler.output_type,
        "maxInputBytes": handler.max_input_bytes,
        "maxOutputBytes": handler.max_output_bytes,
    })).collect();
    json!({
        "id": manifest.package_id,
        "name": manifest.display_name,
        "version": manifest.package_version,
        "digest": hex(&package.digest()),
        "enabled": enabled,
        "handlers": handlers,
    })
}

fn validate_tool(package: &Package) -> Result<()> {
    if package.manifest().transform_handlers.iter().any(|handler| handler.handler == theme_runtime::DESCRIBE) {
        return Err("PluginThemeUseAppearance".into());
    }
    pure_transform::validate_profile(package)
}

impl Workspace {
    fn open(root: &Path) -> Result<Self> {
        if std::fs::symlink_metadata(root).is_ok_and(|metadata| !metadata.file_type().is_dir()) {
            return Err("PluginLibraryDirectoryType".into());
        }
        let catalog_path = root.join("packages");
        let catalog = Catalog::open(&catalog_path).map_err(err)?;
        let registry = Registry::open(&root.join("registry"), Catalog::open(&catalog_path).map_err(err)?).map_err(err)?;
        Ok(Self { catalog, registry })
    }

    fn revision(&self, request: &Request) -> Result<u64> {
        let revision = self.registry.revision();
        if request.revision != revision.to_string() { return Err("PluginLibraryRevisionChanged".into()); }
        Ok(revision)
    }

    fn selected(&self, request: &Request) -> Result<[u8; 32]> {
        let selection = self.registry.selection(&request.id).ok_or("PluginSelectionChanged")?;
        if request.digest != hex(&selection.digest) { return Err("PluginSelectionChanged".into()); }
        Ok(selection.digest)
    }

    fn list(&self, request: &Request) -> Result<Value> {
        if !request.after.is_empty() {
            self.revision(request)?;
            self.registry.selection(&request.after).ok_or("PluginPageChanged")?;
        }
        let mut remaining = self.registry.selections()
            .skip_while(|selection| selection.package_id.as_str() <= request.after.as_str());
        let mut entries = Vec::new();
        let mut after = None;
        for selection in remaining.by_ref().take(PAGE_SIZE) {
            let package = self.catalog.load(selection.digest).map_err(err)?;
            entries.push(entry(&package, selection.enabled));
            after = Some(selection.package_id.as_str());
        }
        let next = if remaining.next().is_some() { after } else { None };
        Ok(json!({"revision": self.registry.revision().to_string(), "entries": entries, "after": next}))
    }

    pub(crate) fn import(&mut self, action: &str, request: Request, reader: &mut impl Read) -> Result<Value> {
        let revision = self.revision(&request)?;
        let mut bytes = Vec::new();
        reader.take(MAX_PACKAGE_BYTES as u64 + 1).read_to_end(&mut bytes).map_err(err)?;
        let package = Package::decode(&bytes).map_err(|_| "PluginPackageInvalid")?;
        validate_tool(&package)?;
        if action == "plugin_inspect" {
            return Ok(json!({"revision": request.revision, "preview": entry(&package, false)}));
        }
        if request.id != package.manifest().package_id || request.digest != hex(&package.digest()) {
            return Err("PluginSelectionChanged".into());
        }
        self.catalog.install(&package).map_err(err)?;
        self.registry.select(package.digest(), revision).map_err(err)?;
        Ok(json!({"revision": self.registry.revision().to_string()}))
    }

    fn transform(&self, request: Request, digest: [u8; 32]) -> Result<Value> {
        let (package, selection) = self.registry.resolve_enabled(&request.id).map_err(err)?;
        if selection.digest != digest { return Err("PluginSelectionChanged".into()); }
        validate_tool(&package)?;
        let handler = package.manifest().transform_handlers.iter()
            .find(|handler| handler.handler == request.handler).ok_or("PluginTransformUnknown")?;
        if request.input.len() > MAX_INPUT_BASE64 { return Err("PluginTransformInputLimit".into()); }
        let input = STANDARD.decode(request.input).map_err(|_| "PluginTransformInputInvalid")?;
        if input.len() > MAX_VALUE_BYTES.min(handler.max_input_bytes as usize) {
            return Err("PluginTransformInputLimit".into());
        }
        let transform = Transform {
            handler: handler.handler.clone(), input_type: handler.input_type.clone(),
            output_type: handler.output_type.clone(), input,
        };
        let output = Runtime::new(&package)?.invoke("plugin-transform", transform, MAX_VALUE_BYTES)?;
        Ok(json!({"id": request.id, "digest": request.digest, "handler": request.handler,
            "revision": request.revision, "output": STANDARD.encode(&output), "bytes": output.len()}))
    }

    pub(crate) fn execute(&mut self, action: &str, request: Request) -> Result<Value> {
        if action == "plugin_list" { return self.list(&request); }
        let revision = self.revision(&request)?;
        let digest = self.selected(&request)?;
        match action {
            "plugin_enable" => {
                if request.enabled { Runtime::new(&self.catalog.load(digest).map_err(err)?)?; }
                self.registry.set_enabled(&request.id, digest, request.enabled, revision).map_err(err)?;
            }
            "plugin_remove" => self.registry.remove(&request.id, revision).map_err(err)?,
            "plugin_transform" => return self.transform(request, digest),
            _ => return Err("UnknownPluginAction".into()),
        }
        Ok(json!({"revision": self.registry.revision().to_string()}))
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    const GUESTS: [&[u8]; 3] = [
        include_bytes!("../tests/fixtures/transforms/rust-transform.mplugin"),
        include_bytes!("../tests/fixtures/transforms/c-transform.mplugin"),
        include_bytes!("../tests/fixtures/transforms/cpp-transform.mplugin"),
    ];

    fn selected(workspace: &Workspace, package: &Package) -> Request {
        Request {
            revision: workspace.registry.revision().to_string(),
            id: package.manifest().package_id.clone(),
            digest: hex(&package.digest()),
            ..Request::default()
        }
    }

    fn input(workspace: &Workspace, package: &Package, handler: &str, bytes: &[u8]) -> Request {
        Request { handler: handler.into(), input: STANDARD.encode(bytes), ..selected(workspace, package) }
    }

    #[test]
    fn windows_guest_packages_require_confirmation_and_enable_before_returning_exact_bytes() {
        let root = tempfile::tempdir().unwrap();
        let mut workspace = Workspace::open(root.path()).unwrap();
        for (index, archive) in GUESTS.into_iter().enumerate() {
            let package = Package::decode(archive).unwrap();
            let expected_revision = workspace.registry.revision();
            let preview = workspace.import("plugin_inspect", selected(&workspace, &package), &mut &archive[..]).unwrap();
            assert_eq!(preview["preview"]["digest"], hex(&package.digest()));
            assert_eq!(workspace.registry.revision(), expected_revision);
            assert_eq!(workspace.registry.selections().count(), index);
            let stale = Request { revision: (expected_revision + 1).to_string(), ..selected(&workspace, &package) };
            assert!(workspace.import("plugin_import", stale, &mut &archive[..]).is_err());
            let changed = Request { digest: "00".repeat(32), ..selected(&workspace, &package) };
            assert!(workspace.import("plugin_import", changed, &mut &archive[..]).is_err());
            workspace.import("plugin_import", selected(&workspace, &package), &mut &archive[..]).unwrap();
            assert!(workspace.execute("plugin_transform", input(&workspace, &package, "bytes.reverse", b"abc")).is_err());
            workspace.execute("plugin_enable", Request { enabled: true, ..selected(&workspace, &package) }).unwrap();
            let out = workspace.execute("plugin_transform", input(&workspace, &package, "bytes.reverse", b"abc")).unwrap();
            assert_eq!(out["output"], STANDARD.encode(b"cba"));
            let out = workspace.execute("plugin_transform", input(&workspace, &package, "bytes.reverse", &[0, 0xff, 0x42])).unwrap();
            assert_eq!(out["output"], STANDARD.encode([0x42, 0xff, 0]));
            assert!(workspace.execute("plugin_transform", input(&workspace, &package, "bytes.require-ascii", &[0xff])).is_err());
        }
        drop(workspace);

        let mut workspace = Workspace::open(root.path()).unwrap();
        let entries = workspace.execute("plugin_list", Request::default()).unwrap();
        assert_eq!(entries["entries"].as_array().unwrap().len(), 3);
        assert!(entries["entries"].as_array().unwrap().iter().all(|entry| entry["enabled"] == true));
        let package = Package::decode(GUESTS[0]).unwrap();
        workspace.execute("plugin_enable", selected(&workspace, &package)).unwrap();
        assert!(workspace.execute("plugin_transform", input(&workspace, &package, "bytes.reverse", b"abc")).is_err());
        workspace.execute("plugin_remove", selected(&workspace, &package)).unwrap();
        assert_eq!(workspace.registry.selections().count(), 2);
    }

    #[test]
    fn catalog_pages_bind_the_same_revision_and_keep_themes_in_their_existing_workspace() {
        let root = tempfile::tempdir().unwrap();
        let mut workspace = Workspace::open(root.path()).unwrap();
        let theme = include_bytes!("../tests/fixtures/theme/morrow-mid-autumn-1.0.0.morrowplugin");
        let package = Package::decode(theme).unwrap();
        let error = workspace.import("plugin_inspect", selected(&workspace, &package), &mut &theme[..]).unwrap_err();
        assert_eq!(error, "PluginThemeUseAppearance");
        let sample = Package::decode(GUESTS[0]).unwrap();
        for index in 0..=PAGE_SIZE {
            let mut manifest = sample.manifest().clone();
            manifest.package_id = format!("org.morrow.tools.sample-{index:02}");
            let package = Package::build(manifest, sample.module()).unwrap();
            workspace.import("plugin_import", selected(&workspace, &package), &mut package.archive()).unwrap();
        }
        let first = workspace.execute("plugin_list", Request::default()).unwrap();
        assert_eq!(first["entries"].as_array().unwrap().len(), PAGE_SIZE);
        let after = first["after"].as_str().unwrap().to_owned();
        let revision = first["revision"].as_str().unwrap().to_owned();
        let next = workspace.execute("plugin_list", Request { after: after.clone(), revision, ..Request::default() }).unwrap();
        assert_eq!(next["entries"].as_array().unwrap().len(), 1);
        assert!(next["after"].is_null());
        assert!(workspace.execute("plugin_list", Request { after, revision: "0".into(), ..Request::default() }).is_err());
    }
}
