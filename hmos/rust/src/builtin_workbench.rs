//! The built-in workbench has its own registry. An imported tool, even one with
//! the same package ID, must never change this library's write permissions.
use std::{
    collections::BTreeSet,
    path::{Path, PathBuf},
    sync::OnceLock,
};

use morrow_core::{
    dispatch::HostRuntime,
    lifecycle::GrantKind,
    plugin_package::{
        Package,
        catalog::Catalog,
        registry::{Registry, Selection},
    },
};
use serde_json::{Value, json};

use crate::{
    Result, err, hex,
    plugin_form::{self, Form},
    plugin_workspace::Request,
    pure_transform,
};

const ID: &str = "org.morrow.workbench";
const ARCHIVE: &[u8] = include_bytes!("../bundles/workbench.morrowplugin");

pub(crate) fn is_action(action: &str) -> bool {
    matches!(
        action,
        "builtin_state"
            | "builtin_configure"
            | "builtin_ui_open"
            | "builtin_ui_event"
            | "builtin_ui_close"
    )
}

fn grants() -> BTreeSet<GrantKind> {
    [
        GrantKind::CreateContent,
        GrantKind::EditContent,
        GrantKind::ReadContent,
    ]
    .into()
}

fn bundle() -> Result<&'static Package> {
    static BUNDLE: OnceLock<Result<Package>> = OnceLock::new();
    BUNDLE
        .get_or_init(|| {
            let package = Package::decode(ARCHIVE).map_err(err)?;
            if package.manifest().package_id != ID
                || package.capabilities() != &grants()
                || !plugin_form::supports(&package)
            {
                return Err("BuiltinPluginInvalid".into());
            }
            pure_transform::validate_profile(&package)?;
            pure_transform::validate_module(&package)?;
            Ok(package)
        })
        .as_ref()
        .map_err(Clone::clone)
}

pub(crate) struct Session {
    root: PathBuf,
    active: Option<Workbench>,
}

struct Workbench {
    registry: Registry,
    form: Option<Form>,
}

impl Session {
    pub(crate) fn new(root: PathBuf) -> Self {
        Self { root, active: None }
    }

    // Open lazily so a damaged or busy registry never prevents reading cards.
    fn get(&mut self) -> Result<&mut Workbench> {
        if self.active.is_none() {
            self.active = Some(Workbench::open(&self.root)?);
        }
        self.active
            .as_mut()
            .ok_or_else(|| "BuiltinPluginUnavailable".into())
    }

    pub(crate) fn ensure_writable(&mut self) -> Result<()> {
        let selected = self.get()?.selection()?;
        if !selected.enabled || !grants().is_subset(&selected.approved) {
            return Err("BuiltinPluginDisabled".into());
        }
        Ok(())
    }

    pub(crate) fn execute(
        &mut self,
        host: &mut HostRuntime,
        action: &str,
        request: Request,
        effect: &mut &'static str,
        audit_attention: bool,
    ) -> Result<Value> {
        let active = self.get()?;
        if action == "builtin_state" {
            return active.status(audit_attention);
        }
        let selection = active.selection()?;
        let digest = selection.digest;
        if request.id != ID
            || request.digest != hex(&digest)
            || request.revision != active.registry.revision().to_string()
        {
            return Err("BuiltinPluginChanged".into());
        }
        match action {
            "builtin_configure" => {
                let enable = request.enabled.ok_or("BuiltinPluginDecisionRequired")?;
                active.form = None;
                if enable {
                    active
                        .registry
                        .approve(ID, digest, grants(), active.registry.revision())
                        .map_err(err)?;
                    *effect = "committed";
                }
                active
                    .registry
                    .set_enabled(ID, digest, enable, active.registry.revision())
                    .map_err(err)?;
                *effect = "committed";
                active.status(audit_attention)
            }
            "builtin_ui_close" => {
                if active
                    .form
                    .as_ref()
                    .is_some_and(|form| form.matches(&request.form))
                {
                    active.form = None;
                }
                Ok(json!({ "revision": request.revision }))
            }
            "builtin_ui_open" | "builtin_ui_event" => {
                if !selection.enabled || !grants().is_subset(&selection.approved) {
                    return Err("BuiltinPluginDisabled".into());
                }
                let reply = if action == "builtin_ui_open" {
                    active.form = None;
                    let (package, _) = active.registry.resolve_enabled(ID).map_err(err)?;
                    let (form, reply) = Form::open(host, &active.registry, package, String::new())?;
                    active.form = Some(form);
                    reply
                } else {
                    active.form.as_mut().ok_or("PluginFormChanged")?.submit(
                        host,
                        &active.registry,
                        request.form,
                    )?
                };
                Ok(json!({ "revision": request.revision, "form": reply }))
            }
            _ => Err("BuiltinPluginAction".into()),
        }
    }
}

impl Workbench {
    fn open(root: &Path) -> Result<Self> {
        let package = bundle()?;
        let packages = root.join("packages");
        let registry_path = root.join("registry");
        for path in [root, &packages, &registry_path] {
            if std::fs::symlink_metadata(path).is_ok_and(|m| !m.file_type().is_dir()) {
                return Err("BuiltinPluginDirectoryType".into());
            }
        }
        let catalog = Catalog::open(&packages).map_err(err)?;
        let mut registry =
            Registry::open(&registry_path, Catalog::open(&packages).map_err(err)?).map_err(err)?;
        let fresh = registry.revision() == 0 && registry.selection(ID).is_none();
        catalog.install(package).map_err(err)?;
        let digest = package.digest();
        if registry.selection(ID).is_none_or(|s| s.digest != digest) {
            // Registry::select rejects a downgrade or same-version replacement.
            // Upgrades require explicit re-enabling. Only a pristine store gets defaults.
            registry.select(digest, registry.revision()).map_err(err)?;
        }
        if fresh {
            registry
                .approve(ID, digest, grants(), registry.revision())
                .map_err(err)?;
            registry
                .set_enabled(ID, digest, true, registry.revision())
                .map_err(err)?;
        }
        Ok(Self {
            registry,
            form: None,
        })
    }

    fn selection(&self) -> Result<&Selection> {
        self.registry
            .selection(ID)
            .ok_or_else(|| "BuiltinPluginUnavailable".into())
    }

    fn status(&self, audit_attention: bool) -> Result<Value> {
        let selected = self.selection()?;
        let approved = grants().is_subset(&selected.approved);
        Ok(json!({
            "id": ID, "revision": self.registry.revision().to_string(), "digest": hex(&selected.digest),
            "approved": approved, "enabled": selected.enabled, "available": true,
            "writable": selected.enabled && approved && !audit_attention,
        }))
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use morrow_core::store::{EventBudget, Store};

    fn request(state: &Value, form: Value) -> Request {
        serde_json::from_value(json!({
            "id": ID, "revision": state["revision"], "digest": state["digest"], "form": form
        }))
        .unwrap()
    }

    #[test]
    fn shipped_guest_renders_validates_and_forgets_the_previous_session() {
        let temp = tempfile::tempdir().unwrap();
        let mut session = Session::new(temp.path().join("builtin"));
        let store = Store::open(&temp.path().join("store"), EventBudget::default()).unwrap();
        let mut host = HostRuntime::new(store).unwrap();
        let mut effect = "not_committed";
        let state = session
            .execute(
                &mut host,
                "builtin_state",
                Request::default(),
                &mut effect,
                false,
            )
            .unwrap();
        assert_eq!(state["writable"], true);
        let mut run = |action: &str, form: Value| {
            session.execute(&mut host, action, request(&state, form), &mut effect, false)
        };
        let first = run("builtin_ui_open", json!({})).unwrap()["form"].clone();
        assert_eq!(first["nodes"][2]["text"], "", "{first}");
        let second = run("builtin_ui_open", json!({})).unwrap()["form"].clone();
        let event = |view: &Value| {
            json!({ "view": view["view"], "generation": view["generation"],
            "revision": view["revision"], "serial": "1", "node": "text", "action": "text.edit",
            "kind": "editText", "text": "abc" })
        };
        assert_ne!(first["generation"], second["generation"]);
        assert_eq!(
            run("builtin_ui_event", event(&first)).unwrap_err(),
            "PluginFormChanged"
        );
        run("builtin_ui_close", event(&first)).unwrap();
        let change = run("builtin_ui_event", event(&second)).unwrap();
        let nodes = &change["form"]["nodes"];
        assert_eq!(nodes[4]["text"], "ABC", "{change}");
        assert!(nodes[3]["text"].as_str().unwrap().starts_with("3 个字符"));
        assert_eq!(
            run("builtin_ui_event", event(&second)).unwrap()["form"]["failure"]["kind"],
            "rejected"
        );
        run("builtin_ui_close", event(&second)).unwrap();
        assert!(run("builtin_ui_event", event(&second)).is_err());
        assert_eq!(
            run("builtin_ui_open", json!({})).unwrap()["form"]["nodes"][2]["text"],
            ""
        );
        assert_eq!(effect, "not_committed");
    }

    #[test]
    fn configuration_pins_selection_requires_a_decision_and_preserves_disable_on_reopen() {
        let temp = tempfile::tempdir().unwrap();
        let root = temp.path().join("builtin");
        let mut session = Session::new(root.clone());
        let store = Store::open(&temp.path().join("store"), EventBudget::default()).unwrap();
        let mut host = HostRuntime::new(store).unwrap();
        let mut effect = "not_committed";
        let state = session
            .execute(
                &mut host,
                "builtin_state",
                Request::default(),
                &mut effect,
                true,
            )
            .unwrap();
        assert_eq!(state["writable"], false);
        assert_eq!(state["enabled"], true);
        let disable = || {
            let mut req = request(&state, json!({}));
            req.enabled = Some(false);
            req
        };
        let mut wrong_digest = disable();
        wrong_digest.digest = "0".repeat(64);
        let mut wrong_id = disable();
        wrong_id.id = "other".into();
        for invalid in [request(&state, json!({})), wrong_digest, wrong_id] {
            assert!(
                session
                    .execute(&mut host, "builtin_configure", invalid, &mut effect, false)
                    .is_err()
            );
            assert_eq!(effect, "not_committed");
        }
        session
            .execute(&mut host, "builtin_ui_open", disable(), &mut effect, false)
            .unwrap();
        let disabled = session
            .execute(
                &mut host,
                "builtin_configure",
                disable(),
                &mut effect,
                false,
            )
            .unwrap();
        assert!(session.get().unwrap().form.is_none());
        assert_eq!(disabled["approved"], true);
        assert_eq!(disabled["enabled"], false);
        assert_eq!(effect, "committed");
        assert_eq!(
            session
                .execute(
                    &mut host,
                    "builtin_configure",
                    disable(),
                    &mut effect,
                    false
                )
                .unwrap_err(),
            "BuiltinPluginChanged"
        );
        drop(session);
        let mut reopened = Session::new(root);
        assert_eq!(
            reopened.ensure_writable().unwrap_err(),
            "BuiltinPluginDisabled"
        );
        assert!(
            reopened
                .execute(
                    &mut host,
                    "builtin_ui_open",
                    request(&disabled, json!({})),
                    &mut effect,
                    false
                )
                .is_err()
        );
        let mut other = Session::new(temp.path().join("other"));
        other.ensure_writable().unwrap();
        let mut enabled = request(&disabled, json!({}));
        enabled.enabled = Some(true);
        reopened
            .execute(&mut host, "builtin_configure", enabled, &mut effect, false)
            .unwrap();
        reopened.ensure_writable().unwrap();
    }
}
