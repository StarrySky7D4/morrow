use std::{collections::BTreeSet, io::Read, path::{Path, PathBuf}, time::Instant};

use base64::{Engine as _, engine::general_purpose::STANDARD};
use morrow_core::{
    Error,
    changes_metadata::{BookmarkState, ChangesCursor},
    dispatch::HostRuntime,
    lifecycle::GrantKind,
    plugin_package::{MAX_PACKAGE_BYTES, Package, catalog::Catalog, io::IoCapability, registry::{Registry, Selection}},
    task::{MAX_VALUE_BYTES, Transform, TransformResult},
    transaction::Lookup,
};
use serde::Deserialize;
use serde_json::{Value, json};

use crate::{Result, err, hex, plugin_card_task, plugin_changes_page, plugin_content_task, plugin_credentials, plugin_directory_task, plugin_edit_proposal::{self, Proposal}, plugin_endpoints,
    plugin_file_task, plugin_http_task, plugin_oauth, plugin_service, plugin_service_run, plugin_watch_task,
    plugin_form::{self, Form}, pure_transform::{self, Runtime}, theme_runtime};

const PAGE_SIZE: usize = 12;
const MAX_INPUT_BASE64: usize = MAX_VALUE_BYTES.div_ceil(3) * 4;
const CHANGES_HANDLER: &str = plugin_changes_page::HANDLER;
const PERMISSIONS: [(GrantKind, &str); 7] = [
    (GrantKind::Rename, "rename"),
    (GrantKind::ReadSummary, "summary"),
    (GrantKind::QueryOperation, "operation"),
    (GrantKind::ReadAttachment, "attachment"),
    (GrantKind::CreateContent, "create-content"),
    (GrantKind::EditContent, "edit-content"),
    (GrantKind::ReadContent, "read-content"),
];

#[derive(Default, Deserialize)]
#[serde(default, deny_unknown_fields)]
pub(crate) struct Request {
    pub(crate) revision: String,
    pub(crate) id: String,
    pub(crate) digest: String,
    after: String,
    pub(crate) enabled: Option<bool>,
    approved: Option<Vec<String>>,
    #[serde(rename = "approvedIo")]
    approved_io: Option<Vec<String>>,
    endpoint: Option<plugin_endpoints::Request>,
    credential: Option<plugin_credentials::Request>,
    oauth: Option<plugin_oauth::Request>,
    #[serde(rename = "serviceAdmin")]
    service_admin: Option<plugin_service::Request>,
    #[serde(rename = "serviceRun")]
    service_run: Option<plugin_service_run::Request>,
    #[serde(rename = "httpTask")]
    http_task: Option<plugin_http_task::Request>,
    #[serde(rename = "fileTask")]
    file_task: Option<plugin_file_task::Request>,
    #[serde(rename = "directoryTask")]
    directory_task: Option<plugin_directory_task::Request>,
    #[serde(rename = "watchTask")]
    watch_task: Option<plugin_watch_task::Request>,
    #[serde(rename = "watchApproved")]
    watch_approved: Option<bool>,
    #[serde(rename = "reviewedChanges")]
    reviewed_changes: Option<ReviewedChanges>,
    #[serde(rename = "changesPage")]
    changes_page: Option<plugin_changes_page::Request>,
    #[serde(rename = "changesWaitMs")]
    changes_wait_ms: Option<u64>,
    #[serde(rename = "changesSubmission")]
    changes_submission: String,
    handler: String,
    input: String,
    pub(crate) form: plugin_form::Request,
    #[serde(rename = "cardTask")]
    card_task: Option<plugin_card_task::Request>,
    #[serde(rename = "editProof")]
    edit_proof: String,
    #[serde(rename = "contentTask")]
    content_task: Option<plugin_content_task::Request>,
    #[serde(rename = "contentReview")]
    content_review: String,
    slot: String,
    #[serde(rename = "providerId")]
    provider_id: String,
    #[serde(rename = "providerDigest")]
    provider_digest: String,
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
struct ReviewedChanges {
    cards: Vec<String>,
    bookmark: Option<String>,
}

impl Request {
    pub(crate) fn changes_run_submission(&self, action: &str) -> Option<&str> {
        match action {
            plugin_changes_page::RUN => self.changes_page.as_ref().map(|page| page.submission.as_str()),
            plugin_changes_page::WAIT_CLAIM => Some(&self.changes_submission),
            _ => None,
        }
    }
}

fn decode_changes_bookmark(raw: &str) -> Result<ChangesCursor> {
    if raw.len() != ChangesCursor::BYTES * 2 || !raw.bytes().all(|byte| byte.is_ascii_hexdigit()) {
        return Err("PluginChangesBookmarkInvalid".into());
    }
    let mut bytes = [0; ChangesCursor::BYTES];
    for (index, byte) in bytes.iter_mut().enumerate() {
        *byte = u8::from_str_radix(&raw[index * 2..index * 2 + 2], 16)
            .map_err(|_| "PluginChangesBookmarkInvalid")?;
    }
    ChangesCursor::decode(&bytes).map_err(|_| "PluginChangesBookmarkInvalid".into())
}

pub(crate) fn is_package_action(action: &str) -> bool {
    matches!(action, "plugin_inspect" | "plugin_import")
}

pub(crate) fn is_selected_source_start(action: &str) -> bool {
    matches!(action, plugin_file_task::START | plugin_directory_task::START | plugin_watch_task::START)
}

pub(crate) struct Workspace {
    catalog: Catalog,
    registry: Registry,
    form: Option<Form>,
    edit: Option<Proposal>,
    content_review: Option<plugin_content_task::Review>,
    http: plugin_http_task::Session,
    oauth: plugin_oauth::Session,
    service: plugin_service_run::Session,
    file: plugin_file_task::Session,
    directory: plugin_directory_task::Session,
    watch: plugin_watch_task::Session,
    changes: plugin_changes_page::Session,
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

fn provider_entry(package: &Package, enabled: bool) -> Value {
    let manifest = package.manifest();
    json!({"id": manifest.package_id, "name": manifest.display_name, "version": manifest.package_version,
        "digest": hex(&package.digest()), "enabled": enabled})
}

fn permission_names(permissions: &BTreeSet<GrantKind>) -> Vec<&'static str> {
    PERMISSIONS.iter().filter_map(|(kind, name)| permissions.contains(kind).then_some(*name)).collect()
}

fn parse_permissions(names: &[String]) -> Result<BTreeSet<GrantKind>> {
    let mut approved = BTreeSet::new();
    for name in names {
        let kind = PERMISSIONS.iter().find(|(_, label)| *label == name).ok_or("PluginApprovalInvalid")?.0;
        if !approved.insert(kind) { return Err("PluginApprovalInvalid".into()); }
    }
    Ok(approved)
}

const IO_PERMISSIONS: [(IoCapability, &str); 11] = [
    (IoCapability::FileRead, "file-read"),
    (IoCapability::FileList, "file-list"),
    (IoCapability::FileCreate, "file-create"),
    (IoCapability::FileReplace, "file-replace"),
    (IoCapability::FileDelete, "file-delete"),
    (IoCapability::FileRename, "file-rename"),
    (IoCapability::HttpRequest, "http-request"),
    (IoCapability::HttpListen, "http-listen"),
    (IoCapability::HttpPublish, "http-publish"),
    (IoCapability::CredentialUse, "credential-use"),
    (IoCapability::WebSocketConnect, "websocket-connect"),
];

fn io_permission_names(permissions: &BTreeSet<IoCapability>) -> Vec<&'static str> {
    IO_PERMISSIONS.iter().filter_map(|(cap, label)| permissions.contains(cap).then_some(*label)).collect()
}

fn parse_io_permissions(names: &[String]) -> Result<BTreeSet<IoCapability>> {
    let mut approved = BTreeSet::new();
    for name in names {
        let capability = IO_PERMISSIONS.iter().find(|(_, label)| *label == name).ok_or("PluginIoApprovalInvalid")?.0;
        if !approved.insert(capability) { return Err("PluginIoApprovalInvalid".into()); }
    }
    Ok(approved)
}

fn supports_changes_watch(package: &Package) -> bool {
    package.is_changes_metadata() && package.manifest().channel_declaration.as_ref()
        .is_some_and(|declaration| declaration.handlers.iter().any(|handler| handler == CHANGES_HANDLER))
}

fn entry(package: &Package, selection: Option<&Selection>, runnable: bool, dependencies: Vec<Value>) -> Value {
    let manifest = package.manifest();
    let io_only = package.io_declaration().is_some();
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
        "enabled": selection.is_some_and(|selection| selection.enabled),
        "runnable": runnable && !io_only && !package.is_changes_metadata(),
        "declared": permission_names(package.capabilities()),
        "approved": selection.map_or_else(Vec::new, |selection| permission_names(&selection.approved)),
        "ioOnly": io_only,
        "supportsChangesWatch": supports_changes_watch(package),
        "maxChangesPageSize": plugin_changes_page::limit(package),
        "maxChangesWaitMs": plugin_changes_page::wait_limit_ms(package),
        "supportsHttp": plugin_http_task::supports(package),
        "serviceHandlers": plugin_service::handlers(package),
        "supportsServiceRun": plugin_service_run::supports(package),
        "serviceEndpointLimit": plugin_service_run::endpoint_limit(package),
        "fileHandlers": plugin_file_task::handlers(package),
        "directoryHandlers": plugin_directory_task::handlers(package),
        "watch": package.fs_watch_declaration().map(|declaration| json!({
            "handlers": declaration.handlers, "maxFrames": declaration.max_frames,
            "maxWireBytes": declaration.max_wire_bytes, "maxWindowMs": declaration.max_window_ms,
            "approved": selection.is_some_and(|selection| selection.approved_fs_watch),
        })),
        "declaredIo": io_permission_names(package.io_capabilities()),
        "approvedIo": selection.map_or_else(Vec::new, |selection| io_permission_names(&selection.approved_io)),
        "supportsForm": !io_only && plugin_form::supports(package),
        "supportsContentTask": plugin_content_task::supports(package),
        "commandOnly": !io_only && manifest.transform_handlers.is_empty(),
        "handlers": handlers,
        "dependencies": dependencies,
    })
}

fn validate_tool(package: &Package) -> Result<()> {
    if package.manifest().transform_handlers.iter().any(|handler| handler.handler == theme_runtime::DESCRIBE) {
        return Err("PluginThemeUseAppearance".into());
    }
    if package.manifest().transform_handlers.is_empty() {
        Runtime::validate_command_package(package)
    } else {
        pure_transform::validate_profile(package)
    }
}

impl Workspace {
    fn open(root: &Path) -> Result<Self> {
        if std::fs::symlink_metadata(root).is_ok_and(|metadata| !metadata.file_type().is_dir()) {
            return Err("PluginLibraryDirectoryType".into());
        }
        let catalog_path = root.join("packages");
        let catalog = Catalog::open(&catalog_path).map_err(err)?;
        let registry = Registry::open(&root.join("registry"), Catalog::open(&catalog_path).map_err(err)?).map_err(err)?;
        Ok(Self { catalog, registry, form: None, edit: None, content_review: None, http: plugin_http_task::Session::default(),
            oauth: plugin_oauth::Session::default(), service: plugin_service_run::Session::default(),
            file: plugin_file_task::Session::default(), directory: plugin_directory_task::Session::default(),
            watch: plugin_watch_task::Session::default(), changes: plugin_changes_page::Session::default() })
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

    fn dependencies(&self, package: &Package, installed: bool) -> Result<Vec<Value>> {
        let id = &package.manifest().package_id;
        package.manifest().dependencies.iter().map(|requirement| {
            let mut provider = None;
            if let Some(lock) = self.registry.dependency(id, &requirement.slot)
                .filter(|lock| installed && lock.caller_digest == package.digest())
            {
                let selection = self.registry.selection(&lock.provider_id).ok_or("PluginDependencyUnavailable")?;
                let selected = self.catalog.load(lock.provider_digest).map_err(err)?;
                provider = Some(provider_entry(&selected, selection.enabled));
            }
            Ok(json!({"slot": requirement.slot, "handler": requirement.handler, "inputType": requirement.input_type,
                "outputType": requirement.output_type, "versionRange": requirement.provider_version,
                "optional": requirement.optional, "provider": provider}))
        }).collect()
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
            let runnable = selection.enabled && (
                package.manifest().dependencies.iter().all(|requirement| requirement.optional)
                    || self.registry.resolve_enabled(&selection.package_id).is_ok()
            );
            entries.push(entry(&package, Some(selection), runnable, self.dependencies(&package, true)?));
            after = Some(selection.package_id.as_str());
        }
        let next = if remaining.next().is_some() { after } else { None };
        let active_form = self.form.as_ref().map(|form| &form.package().manifest().package_id);
        Ok(json!({"revision": self.registry.revision().to_string(), "entries": entries, "after": next, "activeForm": active_form}))
    }

    fn candidates(&self, request: &Request, digest: [u8; 32]) -> Result<Value> {
        let caller = self.catalog.load(digest).map_err(err)?;
        caller.dependency(&request.slot).map_err(|_| "PluginDependencyRequestInvalid")?;
        if !request.after.is_empty() {
            self.registry.selection(&request.after).ok_or("PluginPageChanged")?;
        }
        let mut selections = self.registry.selections()
            .skip_while(|selection| selection.package_id.as_str() <= request.after.as_str());
        let mut candidates = Vec::new();
        let mut after = None;
        for selection in selections.by_ref().take(PAGE_SIZE) {
            after = Some(selection.package_id.as_str());
            if selection.package_id == request.id { continue; }
            let provider = self.catalog.load(selection.digest).map_err(err)?;
            if validate_tool(&provider).is_ok() && caller.check_dependency(&request.slot, &provider).is_ok() {
                candidates.push(provider_entry(&provider, selection.enabled));
            }
        }
        let next = if selections.next().is_some() { after } else { None };
        Ok(json!({"revision": request.revision, "candidates": candidates, "after": next}))
    }

    fn card_catalog(&self, request: &Request) -> Result<Value> {
        if !request.after.is_empty() {
            self.revision(request)?;
            self.registry.selection(&request.after).ok_or("PluginPageChanged")?;
        }
        let mut selections = self.registry.selections()
            .skip_while(|selection| selection.package_id.as_str() <= request.after.as_str());
        let mut entries = Vec::new();
        let mut after = None;
        for selection in selections.by_ref().take(PAGE_SIZE) {
            after = Some(selection.package_id.as_str());
            if !selection.enabled || selection.approved.is_empty() { continue; }
            let package = self.catalog.load(selection.digest).map_err(err)?;
            let mut commands = plugin_card_task::available(&selection.approved);
            if !commands.is_empty() && Runtime::validate_command_package(&package).is_err() {
                commands.clear();
            }
            let mut edit_handlers = Vec::new();
            if plugin_edit_proposal::approved(&selection.approved) {
                edit_handlers.extend(plugin_edit_proposal::handlers(&package).map(|handler| &handler.handler));
                if !edit_handlers.is_empty() && self.registry.resolve_enabled(&selection.package_id).is_err() {
                    edit_handlers.clear();
                }
            }
            if commands.is_empty() && edit_handlers.is_empty() { continue; }
            let mut entry = provider_entry(&package, true);
            entry["commands"] = json!(commands);
            entry["editHandlers"] = json!(edit_handlers);
            entries.push(entry);
        }
        let next = if selections.next().is_some() { after } else { None };
        Ok(json!({"revision": self.registry.revision().to_string(), "entries": entries, "after": next}))
    }

    pub(crate) fn card_task(
        &mut self, host: &mut HostRuntime, action: &str, request: Request, started: Instant, effect: &mut &'static str,
    ) -> Result<Value> {
        if action == "plugin_card_catalog" { return self.card_catalog(&request); }
        let task = request.card_task.as_ref().ok_or("PluginCardTaskRequired")?;
        if action == "plugin_card_status" { return plugin_card_task::status(host, task); }
        if action == "plugin_card_edit_cancel" {
            if self.edit.as_ref().is_some_and(|edit| edit.matches(task, &request.edit_proof)) { self.edit = None; }
            return Ok(json!({ "card": task.card, "operation": task.operation }));
        }
        if action == "plugin_card_edit_commit"
            && host.store_local().lookup_for_card(&task.card, &task.operation).map_err(err)? != Lookup::Absent
        {
            return Err("PluginCardCheckReceipt".into());
        }
        self.revision(&request)?;
        let digest = self.selected(&request)?;
        let (package, selection) = self.registry.resolve_enabled(&request.id).map_err(err)?;
        if selection.digest != digest { return Err("PluginSelectionChanged".into()); }
        match action {
            "plugin_card_run" => plugin_card_task::run(host, started, &Runtime::new(package)?, &selection.approved, task, effect),
            "plugin_card_edit_preview" => {
                let (proposal, preview) = Proposal::prepare(host, started, &self.registry, &Runtime::new(package)?,
                    &selection.approved, task, &request.handler)?;
                self.edit = Some(proposal);
                Ok(preview)
            }
            "plugin_card_edit_commit" => {
                let edit = self.edit.as_ref().filter(|edit| edit.matches(task, &request.edit_proof))
                    .ok_or("PluginCardEditChanged")?;
                let result = edit.commit(host, started, &self.registry, &package, &selection.approved, task, effect)?;
                self.edit = None;
                Ok(result)
            }
            _ => Err("UnknownPluginAction".into()),
        }
    }

    pub(crate) fn content_task(
        &mut self, host: &mut HostRuntime, action: &str, request: Request, started: Instant, effect: &mut &'static str,
    ) -> Result<Value> {
        if action == "plugin_content_cancel" {
            self.content_review.take_if(|review| review.has_token(&request.content_review));
            return Ok(json!({}));
        }
        let revision = self.revision(&request)?;
        let digest = self.selected(&request)?;
        let (package, selection) = self.registry.resolve_enabled(&request.id).map_err(err)?;
        if selection.digest != digest { return Err("PluginSelectionChanged".into()); }
        match action {
            "plugin_content_review" => {
                let task = request.content_task.ok_or("PluginContentTaskRequired")?;
                let (review, preview) = plugin_content_task::Review::prepare(&package, &selection.approved, revision, task)?;
                self.content_review = Some(review);
                Ok(preview)
            }
            "plugin_content_run" => {
                if request.content_task.is_some() { return Err("PluginContentReviewChanged".into()); }
                let review = self.content_review.take_if(|review| review.matches(&request.content_review, digest, revision))
                    .ok_or("PluginContentReviewChanged")?;
                review.run(host, started, &Runtime::new(package)?, &selection.approved, effect)
            }
            _ => Err("UnknownPluginAction".into()),
        }
    }

    fn bind_dependency(&mut self, request: &Request, digest: [u8; 32], revision: u64) -> Result<()> {
        let provider = self.registry.selection(&request.provider_id).ok_or("PluginSelectionChanged")?;
        if request.provider_digest != hex(&provider.digest) || request.id == request.provider_id {
            return Err("PluginSelectionChanged".into());
        }
        self.registry.approve_dependency(&request.id, digest, &request.slot, &request.provider_id, provider.digest, revision)
            .map_err(|error| match error {
                Error::Invalid(_) | Error::UnsupportedVersion => "PluginDependencyIncompatible".into(),
                error => err(error),
            })
    }

    fn configure(&mut self, request: &Request, digest: [u8; 32], revision: u64) -> Result<Option<&'static str>> {
        let approved = request.approved.as_deref().map(parse_permissions).transpose()?;
        if request.enabled.unwrap_or(false) {
            let package = self.catalog.load(digest).map_err(err)?;
            let declared = package.capabilities().clone();
            if package.is_changes_metadata() {
                pure_transform::validate_module(&package)?;
            } else {
                let _runtime = if package.fs_watch_declaration().is_some() {
                    Runtime::new_watch(package)?
                } else if plugin_http_task::supports(&package) {
                    Runtime::new_http(package)?
                } else if !plugin_file_task::handlers(&package).is_empty() {
                    Runtime::new_io(package)?
                } else if !plugin_directory_task::handlers(&package).is_empty() {
                    Runtime::new_directory(package)?
                } else if plugin_service_run::supports(&package) {
                    Runtime::new_service(package)?
                } else if package.io_declaration().is_some() {
                    return Err("PluginIoRuntimeUnavailable".into());
                } else { Runtime::new(package)? };
            }
            if let Some(approved) = approved {
                if !approved.is_subset(&declared) {
                    return Err("PluginApprovalInvalid".into());
                }
                self.registry.approve(&request.id, digest, approved, revision).map_err(err)?;
            }
        } else if let Some(approved) = approved {
            let current = self.registry.selection(&request.id).ok_or("PluginSelectionChanged")?;
            if approved != current.approved { return Err("PluginApprovalInvalid".into()); }
        }
        let approval_revision = self.registry.revision();
        match self.registry.set_enabled(&request.id, digest, request.enabled.unwrap_or(false), approval_revision) {
            Ok(()) => Ok(None),
            Err(_) if approval_revision != revision => Ok(Some("PluginApprovalSavedEnableFailed")),
            Err(error) => Err(err(error)),
        }
    }

    pub(crate) fn import(&mut self, action: &str, request: Request, reader: &mut impl Read) -> Result<Value> {
        let revision = self.revision(&request)?;
        let mut bytes = Vec::new();
        reader.take(MAX_PACKAGE_BYTES as u64 + 1).read_to_end(&mut bytes).map_err(err)?;
        let package = Package::decode(&bytes).map_err(|_| "PluginPackageInvalid")?;
        if package.io_declaration().is_some() || package.is_changes_metadata() {
            pure_transform::validate_module(&package)?;
        } else {
            validate_tool(&package)?;
        }
        if action == "plugin_inspect" {
            let dependencies = self.dependencies(&package, false)?;
            return Ok(json!({"revision": request.revision, "preview": entry(&package, None, false, dependencies)}));
        }
        if request.id != package.manifest().package_id || request.digest != hex(&package.digest()) {
            return Err("PluginSelectionChanged".into());
        }
        let close_form = self.form_uses(&request.id) && self.registry.selection(&request.id)
            .is_some_and(|selection| selection.digest != package.digest());
        self.catalog.install(&package).map_err(err)?;
        let replaced = self.registry.selection(&request.id).is_some_and(|selection| selection.digest != package.digest());
        if replaced {
            self.http.revoke(&request.id);
            self.oauth.revoke(&request.id);
            self.service.stop_for(&request.id);
        }
        self.registry.select(package.digest(), revision).map_err(err)?;
        self.oauth.invalidate(self.registry.revision());
        if replaced { self.revoke_selected_sources(&request.id); }
        if close_form { self.form = None; }
        Ok(json!({"revision": self.registry.revision().to_string()}))
    }

    fn enabled_package(&self, id: &str, digest: [u8; 32]) -> Result<Package> {
        let (package, selection) = self.registry.resolve_enabled(id).map_err(err)?;
        if selection.digest != digest { return Err("PluginSelectionChanged".into()); }
        if package.is_changes_metadata() { return Err("PluginChangesChannelRequired".into()); }
        if package.io_declaration().is_some() { return Err("PluginIoRuntimeUnavailable".into()); }
        validate_tool(&package)?;
        Ok(package)
    }

    fn changes_checkpoint(&self, host: &HostRuntime, request: Request, digest: [u8; 32]) -> Result<Value> {
        let scope = request.reviewed_changes.ok_or("PluginChangesSelectionRequired")?;
        let (package, selection) = self.registry.resolve_enabled(&request.id).map_err(err)?;
        if selection.digest != digest || !supports_changes_watch(&package) {
            return Err("PluginChangesSelectionChanged".into());
        }
        let bookmark = scope.bookmark.as_deref().map(decode_changes_bookmark).transpose()?;
        let progress = host.store_local().inspect_reviewed_changes(digest, &scope.cards, bookmark).map_err(err)?;
        let state = match progress.bookmark {
            BookmarkState::NotSupplied => "notSupplied",
            BookmarkState::Current => "current",
            BookmarkState::Retained => "retained",
            BookmarkState::Unavailable => "unavailable",
        };
        Ok(json!({"revision": request.revision, "id": request.id, "digest": request.digest,
            "bookmarkState": state, "pending": progress.pending,
            "latest": progress.latest.map(|cursor| hex(&cursor.encode()))}))
    }

    fn selected_changes_package(&self, request: &Request) -> Result<(u64, Package)> {
        let revision = self.revision(request)?;
        let digest = self.selected(request)?;
        let (package, selection) = self.registry.resolve_enabled(&request.id).map_err(err)?;
        if selection.digest != digest || !supports_changes_watch(&package) {
            return Err("PluginChangesSelectionChanged".into());
        }
        Ok((revision, package))
    }

    pub(crate) fn run_changes_page(
        &mut self, host: &mut HostRuntime, request: Request, effect: &mut &'static str,
        control: &plugin_changes_page::RunControl,
    ) -> Result<Value> {
        let (revision, package) = self.selected_changes_package(&request)?;
        let digest = package.digest();
        let scope = request.reviewed_changes.ok_or("PluginChangesSelectionRequired")?;
        let page = request.changes_page.ok_or("PluginChangesPageRequired")?;
        let submission = page.submission.clone();
        let bookmark = scope.bookmark.as_deref().map(decode_changes_bookmark).transpose()?;
        let run = self.changes.run(host, package, page, &scope.cards, bookmark, effect, control)?;
        Self::changes_page_reply(host, &request.id, digest, revision, &submission, &scope.cards, run)
    }

    fn start_changes_wait(&mut self, host: &HostRuntime, request: Request) -> Result<Value> {
        let (revision, package) = self.selected_changes_package(&request)?;
        let scope = request.reviewed_changes.ok_or("PluginChangesSelectionRequired")?;
        let page = request.changes_page.ok_or("PluginChangesPageRequired")?;
        let wait_ms = request.changes_wait_ms.ok_or("PluginChangesWaitLimit")?;
        let bookmark = scope.bookmark.as_deref().map(decode_changes_bookmark).transpose()?;
        serde_json::to_value(self.changes.start_wait(host, &package, revision, page, scope.cards, bookmark, wait_ms)?)
            .map_err(err)
    }

    pub(crate) fn claim_changes_wait(
        &mut self, host: &mut HostRuntime, request: Request, effect: &mut &'static str,
        control: &plugin_changes_page::RunControl,
    ) -> Result<Value> {
        let key = request.changes_submission;
        let page = self.changes.claim_wait(host, &self.registry, &key, effect, control)?;
        Self::changes_page_reply(host, &page.id, page.digest, page.revision, &key, &page.cards, page.outcome)
    }

    fn changes_page_reply(
        host: &HostRuntime, id: &str, digest: [u8; 32], revision: u64, submission: &str,
        cards: &[String], run: plugin_changes_page::Outcome,
    ) -> Result<Value> {
        let progress = host.store_local().inspect_reviewed_changes(digest, cards, None).map_err(err)?;
        if run.latest != progress.latest { return Err("PluginChangesReceiptUnknown".into()); }
        Ok(json!({
            "revision": revision.to_string(), "id": id, "digest": hex(&digest), "submission": submission,
            "offered": run.offered, "acknowledged": run.acknowledged, "complete": run.complete, "pending": progress.pending,
            "stopped": run.stopped,
            "latest": run.latest.map(|cursor| hex(&cursor.encode())),
            "guest": run.guest.map(|output| json!({"type": output.type_id, "output": STANDARD.encode(output.bytes)})),
        }))
    }

    fn transform(&self, host: &mut HostRuntime, request: Request, digest: [u8; 32]) -> Result<Value> {
        if matches!(request.handler.as_str(), plugin_form::OPEN | plugin_form::EDIT) { return Err("PluginFormRequired".into()); }
        let package = self.enabled_package(&request.id, digest)?;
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
        let result = Runtime::new(package)?.invoke_registered(host, &self.registry, "plugin-transform", transform, MAX_VALUE_BYTES)?;
        let TransformResult::Output(output) = result else { return Err("PureTransformResultInvalid".into()); };
        Ok(json!({"id": request.id, "digest": request.digest, "handler": request.handler,
            "revision": request.revision, "output": STANDARD.encode(&output.bytes), "bytes": output.bytes.len()}))
    }

    // A registry mutation must close a form before it can run against altered dependencies.
    fn form_uses(&self, changed: &str) -> bool {
        let Some(form) = &self.form else { return false; };
        let root = form.package();
        let root_id = root.manifest().package_id.as_str();
        let mut seen = BTreeSet::from([root_id.to_owned()]);
        let mut pending = vec![(root_id.to_owned(), root.digest())];
        while let Some((id, digest)) = pending.pop() {
            if id == changed { return true; }
            let loaded;
            let package = if id == root_id {
                root
            } else {
                let Ok(provider) = self.catalog.load(digest) else { return true; };
                loaded = provider;
                &loaded
            };
            for requirement in &package.manifest().dependencies {
                if let Some(lock) = self.registry.dependency(&id, &requirement.slot) {
                    if seen.insert(lock.provider_id.clone()) {
                        pending.push((lock.provider_id.clone(), lock.provider_digest));
                    }
                }
            }
        }
        false
    }

    fn submit_form(&mut self, host: &mut HostRuntime, request: Request) -> Result<Value> {
        let digest = self.selected(&request)?;
        let form = self.form.as_mut().ok_or("PluginFormChanged")?;
        if form.package().manifest().package_id != request.id || form.package().digest() != digest {
            return Err("PluginFormChanged".into());
        }
        let reply = form.submit(host, &self.registry, request.form)?;
        Ok(json!({"revision": self.registry.revision().to_string(), "form": reply}))
    }

    fn close_form(&mut self, request: Request) -> Result<Value> {
        if let Some(form) = self.form.as_ref().filter(|form| form.matches(&request.form)) {
            if form.package().manifest().package_id != request.id || hex(&form.package().digest()) != request.digest {
                return Err("PluginFormChanged".into());
            }
            self.form = None;
        }
        Ok(json!({"revision": self.registry.revision().to_string()}))
    }

    pub(crate) fn execute(&mut self, host: &mut HostRuntime, action: &str, request: Request) -> Result<Value> {
        match action {
            "plugin_list" => return self.list(&request),
            plugin_changes_page::WAIT_START => return self.start_changes_wait(host, request),
            plugin_changes_page::WAIT_STATUS | plugin_changes_page::WAIT_CANCEL => {
                let key = request.changes_submission;
                if key.len() != 32 || !key.bytes().all(|byte| byte.is_ascii_hexdigit()) {
                    return Err("PluginChangesSubmissionInvalid".into());
                }
                let status = self.changes.wait_status(host, &self.registry, &key, action == plugin_changes_page::WAIT_CANCEL);
                return serde_json::to_value(status).map_err(err);
            }
            "plugin_ui_event" => return self.submit_form(host, request),
            "plugin_ui_close" => return self.close_form(request),
            _ => {}
        }
        let revision = self.revision(&request)?;
        let digest = self.selected(&request)?;
        match action {
            "plugin_io_approve" => {
                let names = request.approved_io.as_deref().ok_or("PluginIoApprovalInvalid")?;
                let approved = parse_io_permissions(names)?;
                let approve_file = approved.contains(&IoCapability::FileRead);
                let approve_directory = approved.contains(&IoCapability::FileList);
                if !approved.contains(&IoCapability::HttpRequest) { self.http.revoke(&request.id); }
                else if !approved.contains(&IoCapability::CredentialUse) { self.http.revoke_credential(&request.id); }
                if !approved.contains(&IoCapability::HttpRequest) || !approved.contains(&IoCapability::CredentialUse) {
                    self.oauth.revoke(&request.id);
                }
                self.service.update_approvals(&request.id, &approved);
                self.registry.approve_io(&request.id, digest, approved, revision).map_err(|error| match error {
                    Error::Invalid(_) => "PluginIoApprovalInvalid".into(),
                    error => err(error),
                })?;
                self.oauth.invalidate(self.registry.revision());
                if !approve_file { self.file.revoke(&request.id); }
                if !approve_directory {
                    self.directory.revoke(&request.id);
                    self.watch.revoke(&request.id);
                }
                return Ok(json!({"revision": self.registry.revision().to_string()}));
            }
            "plugin_watch_approve" => {
                let approved = request.watch_approved.ok_or("PluginWatchApprovalInvalid")?;
                self.registry.approve_fs_watch(&request.id, digest, approved, revision).map_err(err)?;
                self.oauth.invalidate(self.registry.revision());
                if !approved { self.watch.revoke(&request.id); }
                return Ok(json!({"revision": self.registry.revision().to_string()}));
            }
            "plugin_dependency_candidates" => return self.candidates(&request, digest),
            "plugin_changes_checkpoint" => return self.changes_checkpoint(host, request, digest),
            "plugin_transform" => return self.transform(host, request, digest),
            "plugin_ui_open" => {
                let (form, reply) = Form::open(host, &self.registry, self.enabled_package(&request.id, digest)?, request.input)?;
                self.form = Some(form);
                return Ok(json!({"revision": revision.to_string(), "form": reply}));
            }
            _ => {}
        }
        let close_form = self.form_uses(&request.id);
        let configuration_failure = match action {
            "plugin_enable" => {
                if !request.enabled.unwrap_or(false) { self.http.revoke(&request.id); self.oauth.revoke(&request.id); }
                if !request.enabled.unwrap_or(false) || request.approved.is_some() { self.service.stop_for(&request.id); }
                let failure = self.configure(&request, digest, revision)?;
                if !request.enabled.unwrap_or(false) { self.revoke_selected_sources(&request.id); }
                failure
            }
            "plugin_remove" => {
                self.http.revoke(&request.id);
                self.oauth.revoke(&request.id);
                self.service.stop_for(&request.id);
                self.registry.remove(&request.id, revision).map_err(err)?;
                self.revoke_selected_sources(&request.id);
                None
            }
            "plugin_dependency_bind" => {
                self.bind_dependency(&request, digest, revision)?;
                None
            }
            "plugin_dependency_unbind" => {
                self.registry.remove_dependency(&request.id, &request.slot, revision).map_err(err)?;
                None
            }
            _ => return Err("UnknownPluginAction".into()),
        };
        self.oauth.invalidate(self.registry.revision());
        if close_form && revision != self.registry.revision() { self.form = None; }
        Ok(json!({"revision": self.registry.revision().to_string(), "configurationFailure": configuration_failure}))
    }

    pub(crate) fn endpoint(
        &self, host: &mut HostRuntime, action: &str, request: Request, effect: &mut &'static str,
    ) -> Result<Value> {
        let endpoint = request.endpoint.ok_or("PluginEndpointRequestRequired")?;
        plugin_endpoints::execute(host, &self.catalog, &self.registry, action, &request.revision, endpoint, effect)
    }

    pub(crate) fn credential(
        &self, host: &mut HostRuntime, action: &str, request: Request, effect: &mut &'static str,
    ) -> Result<Value> {
        let credential = request.credential.ok_or("PluginCredentialRequestRequired")?;
        plugin_credentials::execute(host.store_local_mut(), action, credential, effect)
    }

    pub(crate) fn oauth(
        &mut self, host: &mut HostRuntime, action: &str, request: Request, effect: &mut &'static str,
    ) -> Result<Value> {
        if action == "plugin_oauth_credentials" {
            return plugin_oauth::endpoint_choices(host.store_local_mut(), &self.registry);
        }
        let scope = plugin_oauth::Scope {
            revision: crate::draft_bridge::number(&request.revision)?,
            digest: plugin_endpoints::fixed_digest(&request.digest)?,
            package: request.id,
        };
        let command = request.oauth.ok_or("PluginOAuthRequestRequired")?;
        self.oauth.execute(host.store_local_mut(), &mut self.registry, action, scope, command, effect)
    }

    pub(crate) fn service_admin(
        &self, host: &mut HostRuntime, action: &str, request: Request, effect: &mut &'static str,
    ) -> Result<Value> {
        let args = request.service_admin.ok_or("PluginServiceRequestRequired")?;
        plugin_service::execute(host.store_local_mut(), &self.catalog, &self.registry, action, args, effect)
    }

    pub(crate) fn service_run(
        &mut self, host: &mut HostRuntime, action: &str, request: Request, effect: &mut &'static str,
    ) -> Result<Value> {
        let input = request.service_run.ok_or("PluginServiceRunRequestRequired")?;
        let other = self.http.occupied() || self.file.occupied() || self.directory.occupied() || self.watch.occupied();
        self.service.handle(host, &self.registry, action, input, other, effect)
    }

    pub(crate) fn service_tls(&mut self, action: &str, request: Request, reader: &mut impl Read) -> Result<Value> {
        let input = request.service_run.ok_or("PluginServiceRunRequestRequired")?;
        self.service.select_tls(action, input, reader)
    }

    pub(crate) fn service_session(&mut self) -> &mut plugin_service_run::Session {
        &mut self.service
    }

    pub(crate) fn http(
        &mut self, host: &mut HostRuntime, action: &str, mut request: Request, effect: &mut &'static str,
    ) -> Result<Value> {
        let task = request.http_task.take().ok_or("PluginHttpRequestRequired")?;
        if action != "plugin_http_start" {
            let mut reply = self.http.control(action, task)?;
            reply["otherSession"] = json!(self.file.occupied() || self.directory.occupied() || self.watch.occupied() || self.service.occupied());
            return Ok(reply);
        }
        if self.file.occupied() || self.directory.occupied() || self.watch.occupied() || self.service.occupied() { return Err("PluginIoOtherSession".into()); }
        self.revision(&request)?;
        let digest = self.selected(&request)?;
        let (package, selection) = self.registry.resolve_enabled(&request.id).map_err(err)?;
        if selection.digest != digest { return Err("PluginSelectionChanged".into()); }
        if !plugin_http_task::supports(&package) || !selection.approved_io.contains(&IoCapability::HttpRequest) {
            return Err("PluginEndpointHttpApprovalRequired".into());
        }
        let reply = self.http.start(host.store_local_mut(), package, task, &selection)?;
        *effect = "committed";
        Ok(reply)
    }

    pub(crate) fn start_file(&mut self, mut request: Request, source: std::fs::File) -> Result<Value> {
        if self.http.occupied() || self.directory.occupied() || self.watch.occupied() || self.service.occupied() { return Err("PluginIoOtherSession".into()); }
        self.revision(&request)?;
        let digest = self.selected(&request)?;
        let (package, selection) = self.registry.resolve_enabled(&request.id).map_err(err)?;
        if selection.digest != digest { return Err("PluginSelectionChanged".into()); }
        if !selection.approved_io.contains(&IoCapability::FileRead) {
            return Err("PluginFileApprovalRequired".into());
        }
        let task = request.file_task.take().ok_or("PluginFileRequestRequired")?;
        self.file.start(package, &request.handler, task, source)
    }

    pub(crate) fn file_control(&mut self, action: &str, request: Request) -> Result<Value> {
        let task = request.file_task.ok_or("PluginFileRequestRequired")?;
        self.file.control(action, task, self.http.occupied() || self.directory.occupied() || self.watch.occupied() || self.service.occupied())
    }

    pub(crate) fn start_directory(&mut self, mut request: Request, source: std::fs::File) -> Result<Value> {
        if self.file.occupied() || self.http.occupied() || self.watch.occupied() || self.service.occupied() { return Err("PluginIoOtherSession".into()); }
        self.revision(&request)?;
        let digest = self.selected(&request)?;
        let (package, selection) = self.registry.resolve_enabled(&request.id).map_err(err)?;
        if selection.digest != digest { return Err("PluginSelectionChanged".into()); }
        if !selection.approved_io.contains(&IoCapability::FileList) {
            return Err("PluginDirectoryApprovalRequired".into());
        }
        let task = request.directory_task.take().ok_or("PluginDirectoryRequestRequired")?;
        self.directory.start(package, &request.handler, task, source)
    }

    pub(crate) fn directory_control(&mut self, action: &str, request: Request) -> Result<Value> {
        let task = request.directory_task.ok_or("PluginDirectoryRequestRequired")?;
        self.directory.control(action, task, self.http.occupied() || self.file.occupied() || self.watch.occupied() || self.service.occupied())
    }

    pub(crate) fn start_watch(&mut self, request: Request, folder: std::fs::File) -> Result<Value> {
        if self.http.occupied() || self.file.occupied() || self.directory.occupied() || self.service.occupied() {
            return Err("PluginIoOtherSession".into());
        }
        self.revision(&request)?;
        let digest = self.selected(&request)?;
        let (package, selection) = self.registry.resolve_enabled(&request.id).map_err(err)?;
        if selection.digest != digest { return Err("PluginSelectionChanged".into()); }
        if !selection.approved_fs_watch || !selection.approved_io.contains(&IoCapability::FileList) {
            return Err("PluginWatchApprovalRequired".into());
        }
        let task = request.watch_task.ok_or("PluginWatchRequestRequired")?;
        self.watch.start(package, &request.handler, task, folder)
    }

    pub(crate) fn watch_control(&mut self, action: &str, request: Request) -> Result<Value> {
        let task = request.watch_task.ok_or("PluginWatchRequestRequired")?;
        self.watch.control(action, task, self.http.occupied() || self.file.occupied() || self.directory.occupied() || self.service.occupied())
    }

    fn revoke_selected_sources(&mut self, id: &str) {
        self.file.revoke(id);
        self.directory.revoke(id);
        self.watch.revoke(id);
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::plugin_changes_page::RunControl;
    use morrow_core::{plugin_package::proto::Capability, store::{EventBudget, Store}};

    struct Fixture {
        workspace: Workspace,
        host: HostRuntime,
        started: Instant,
    }

    impl Fixture {
        fn open(root: &Path) -> Result<Self> {
            let store = Store::open(&root.join("workbench"), EventBudget::default()).map_err(err)?;
            Ok(Self { workspace: Workspace::open(root)?, host: HostRuntime::new(store).map_err(err)?, started: Instant::now() })
        }

        fn execute(&mut self, action: &str, request: Request) -> Result<Value> {
            self.workspace.execute(&mut self.host, action, request)
        }

        fn import(&mut self, action: &str, request: Request, reader: &mut impl Read) -> Result<Value> {
            self.workspace.import(action, request, reader)
        }

        fn card_task(&mut self, action: &str, request: Request) -> Result<Value> {
            self.workspace.card_task(&mut self.host, action, request, self.started, &mut "not_committed")
        }
    }

    const GUESTS: [&[u8]; 3] = [
        include_bytes!("../tests/fixtures/transforms/rust-transform.mplugin"),
        include_bytes!("../tests/fixtures/transforms/c-transform.mplugin"),
        include_bytes!("../tests/fixtures/transforms/cpp-transform.mplugin"),
    ];
    const DEPENDENCY_GUESTS: [&[u8]; 3] = [
        include_bytes!("../tests/fixtures/dependencies/rust-dependency.mplugin"),
        include_bytes!("../tests/fixtures/dependencies/c-dependency.mplugin"),
        include_bytes!("../tests/fixtures/dependencies/cpp-dependency.mplugin"),
    ];
    const PROVIDER_ARCHIVE: &[u8] = include_bytes!("../tests/fixtures/dependencies/rust-provider.mplugin");
    const WRAP: &str = "bytes.dependency-wrap";

    fn selected(workspace: &Fixture, package: &Package) -> Request {
        Request {
            revision: workspace.workspace.registry.revision().to_string(),
            id: package.manifest().package_id.clone(),
            digest: hex(&package.digest()),
            ..Request::default()
        }
    }

    fn input(workspace: &Fixture, package: &Package, handler: &str, bytes: &[u8]) -> Request {
        Request { handler: handler.into(), input: STANDARD.encode(bytes), ..selected(workspace, package) }
    }

    fn install_enabled(workspace: &mut Fixture, package: &Package) {
        workspace.import("plugin_import", selected(workspace, package), &mut package.archive()).unwrap();
        workspace.execute("plugin_enable", Request { enabled: Some(true), ..selected(workspace, package) }).unwrap();
    }

    fn binding(workspace: &Fixture, caller: &Package, provider: &Package) -> Request {
        Request { slot: "reverse".into(), provider_id: provider.manifest().package_id.clone(),
            provider_digest: hex(&provider.digest()), ..selected(workspace, caller) }
    }

    #[test]
    fn changes_checkpoints_follow_the_reviewed_plugin_and_cards() {
        use morrow_core::{content::CardRecord, plugin_package::proto::TransformHandler};
        let root = tempfile::tempdir().unwrap();
        let mut fixture = Fixture::open(root.path()).unwrap();
        let module = b"\0asm\x01\0\0\0";
        let manifest = Package::manifest_for_changes_metadata("test.changes", "1.0.0", module, vec![TransformHandler {
            handler: CHANGES_HANDLER.into(), input_type: "morrow.channel.directory.v1".into(),
            output_type: "bytes".into(), max_input_bytes: 4096, max_output_bytes: 4096,
        }]);
        let package = Package::build(manifest, module).unwrap();
        let install = selected(&fixture, &package);
        fixture.import("plugin_import", install, &mut package.archive()).unwrap();
        let checkpoint = "plugin_changes_checkpoint";
        let request = |fixture: &Fixture, cards: &[&str], bookmark: Option<String>| Request {
            reviewed_changes: Some(ReviewedChanges { cards: cards.iter().map(|id| (*id).into()).collect(), bookmark }),
            ..selected(fixture, &package)
        };
        assert!(fixture.execute(checkpoint, request(&fixture, &["reviewed"], None)).is_err());

        fixture.execute("plugin_enable", Request { enabled: Some(true), ..selected(&fixture, &package) }).unwrap();
        let list = fixture.execute("plugin_list", Request::default()).unwrap();
        assert_eq!(list["entries"][0]["supportsChangesWatch"], true);
        assert_eq!(list["entries"][0]["runnable"], false);
        assert_eq!(fixture.execute("plugin_transform", input(&fixture, &package, CHANGES_HANDLER, b""))
            .unwrap_err(), "PluginChangesChannelRequired");

        for id in ["different", "reviewed"] {
            let card = CardRecord::new(id, "text", 1, "title", b"body".to_vec()).unwrap();
            fixture.host.store_local_mut().create_local(&format!("create-{id}"), &card).unwrap();
            let reply = fixture.execute(checkpoint, request(&fixture, &["reviewed"], None)).unwrap();
            assert_eq!(reply, json!({
                "revision": selected(&fixture, &package).revision, "id": "test.changes",
                "digest": hex(&package.digest()), "pending": id == "reviewed",
                "bookmarkState": "notSupplied", "latest": null,
            }));
        }
        let foreign = ChangesCursor { epoch: [1; 32], sequence: 1, metadata: [2; 32] };
        let reply = fixture.execute(checkpoint, request(&fixture, &["reviewed"], Some(hex(&foreign.encode())))).unwrap();
        assert_eq!(reply["bookmarkState"], "unavailable");
        assert!(reply["latest"].is_null());
        assert!(fixture.execute(checkpoint, request(&fixture, &["reviewed", "reviewed"], None)).is_err());
        assert!(fixture.execute(checkpoint, request(&fixture, &["reviewed"], Some("01".into()))).is_err());

        let mut unrelated = request(&fixture, &["reviewed"], None);
        unrelated.digest = "00".repeat(32);
        assert_eq!(fixture.execute(checkpoint, unrelated).unwrap_err(), "PluginSelectionChanged");
        let stale = request(&fixture, &["reviewed"], None);
        fixture.execute("plugin_enable", Request { enabled: Some(false), ..selected(&fixture, &package) }).unwrap();
        assert_eq!(fixture.execute(checkpoint, stale).unwrap_err(), "PluginLibraryRevisionChanged");
        assert!(fixture.execute(checkpoint, request(&fixture, &["reviewed"], None)).is_err());
    }

    #[test]
    fn windows_changes_guest_acknowledges_only_reviewed_pages_and_resumes_across_epochs() {
        use morrow_core::{changes_metadata::{Metadata, reviewed_subscription}, channel::Frame, content::CardRecord};
        let root = tempfile::tempdir().unwrap();
        let archive = include_bytes!("../tests/fixtures/changes-metadata/rust-changes.mplugin");
        let package = Package::decode(archive).unwrap();
        let mut fixture = Fixture::open(root.path()).unwrap();
        install_enabled(&mut fixture, &package);
        for id in ["a", "ignored", "b"] {
            let record = CardRecord::new(id, "text", 1, "private title", b"private body".to_vec()).unwrap();
            fixture.host.store_local_mut().create_local(&format!("create-{id}"), &record).unwrap();
        }
        let cards = vec!["a".into(), "b".into()];
        let sub = reviewed_subscription(fixture.host.store_local().changes_scope_digest(package.digest(), &cards).unwrap());
        let request = |fixture: &Fixture, n: u8, bookmark: Option<&str>| {
            let selected = selected(fixture, &package);
            serde_json::from_value(json!({
                "revision": selected.revision, "id": selected.id, "digest": selected.digest,
                "reviewedChanges": {"cards": cards, "bookmark": bookmark},
                "changesPage": {"pageSize": 1, "submission": format!("{n:032x}")},
            })).unwrap()
        };
        let mut last: Option<String> = None;
        let mut previous_epoch = None;
        for (n, id) in [(1, "a"), (2, "b")] {
            let mut effect = "not_committed";
            let input = request(&fixture, n, last.as_deref());
            let reply = fixture.workspace.run_changes_page(&mut fixture.host, input, &mut effect, &RunControl::default()).unwrap();
            assert_eq!(effect, "committed");
            assert_eq!(reply["complete"], true);
            assert_eq!(reply["stopped"], false);
            assert_eq!(reply["acknowledged"], 1);
            assert_eq!(reply["pending"], n == 1);
            assert_eq!(reply["guest"]["output"], STANDARD.encode(1u64.to_le_bytes()));
            let encoded = reply["latest"].as_str().unwrap();
            let cursor = decode_changes_bookmark(encoded).unwrap();
            assert_ne!(previous_epoch, Some(cursor.epoch));
            let ack = fixture.host.store_local().channel_ack_receipt(&sub, &cursor.epoch, cursor.sequence).unwrap().unwrap();
            let frame = Frame::decode(&ack.frame_wire).unwrap();
            let metadata = Metadata::decode(&frame.bytes).unwrap();
            assert_eq!(metadata.card_id, id);
            assert_eq!(metadata.operation_id, format!("create-{id}"));
            assert!(!frame.bytes.windows(b"private body".len()).any(|bytes| bytes == b"private body"));
            assert_eq!(fixture.host.store_local().reviewed_changes_cursor(&sub).unwrap(), Some(cursor));
            previous_epoch = Some(cursor.epoch);
            if n == 2 {
                let stale = request(&fixture, 3, last.as_deref());
                let mut stale_effect = "not_committed";
                assert_eq!(fixture.workspace.run_changes_page(&mut fixture.host, stale, &mut stale_effect, &RunControl::default()).unwrap_err(),
                    "PluginChangesBookmarkChanged");
                assert_eq!(stale_effect, "not_committed");
            }
            last = Some(encoded.to_owned());
        }
        let duplicate = request(&fixture, 2, last.as_deref());
        let mut effect = "not_committed";
        assert_eq!(fixture.workspace.run_changes_page(&mut fixture.host, duplicate, &mut effect, &RunControl::default()).unwrap_err(),
            "PluginChangesSubmissionUsed");
        let empty = request(&fixture, 4, None);
        let reply = fixture.workspace.run_changes_page(&mut fixture.host, empty, &mut effect, &RunControl::default()).unwrap();
        assert_eq!(reply["complete"], true);
        assert_eq!(reply["offered"], 0);
        assert_eq!(reply["latest"], last.unwrap());
        assert_eq!(effect, "not_committed");
    }

    fn wait_request(fixture: &Fixture, package: &Package, key: &str, cards: &[&str], wait_ms: u64) -> Request {
        Request {
            reviewed_changes: Some(ReviewedChanges { cards: cards.iter().map(|card| (*card).into()).collect(), bookmark: None }),
            changes_page: Some(plugin_changes_page::Request { submission: key.into(), page_size: 1 }),
            changes_wait_ms: Some(wait_ms),
            ..selected(fixture, package)
        }
    }

    fn wait_key(key: &str) -> Request {
        Request { changes_submission: key.into(), ..Request::default() }
    }

    #[test]
    fn stopping_before_guest_entry_consumes_the_direct_approval_and_the_wait_claim() {
        use morrow_core::content::CardRecord;
        use plugin_changes_page::{WAIT_START, WAIT_STATUS};
        let root = tempfile::tempdir().unwrap();
        let mut fixture = Fixture::open(root.path()).unwrap();
        let package = Package::decode(include_bytes!("../tests/fixtures/changes-metadata/rust-changes.mplugin")).unwrap();
        install_enabled(&mut fixture, &package);
        let card = CardRecord::new("chosen", "text", 1, "title", b"body".to_vec()).unwrap();
        fixture.host.store_local_mut().create_local("create-chosen", &card).unwrap();
        let direct = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa";
        let wait = "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb";
        let mut effect = "not_committed";
        let stopped = RunControl::default();
        assert!(stopped.stop());
        for (control, expected) in [(&stopped, "PluginChangesPageStopped"), (&RunControl::default(), "PluginChangesSubmissionUsed")] {
            let request = wait_request(&fixture, &package, direct, &["chosen"], 30_000);
            assert_eq!(fixture.workspace.run_changes_page(&mut fixture.host, request, &mut effect, control).unwrap_err(), expected);
        }
        let request = wait_request(&fixture, &package, wait, &["chosen"], 30_000);
        assert_eq!(fixture.execute(WAIT_START, request).unwrap()["phase"], "available");
        assert_eq!(fixture.workspace.claim_changes_wait(&mut fixture.host, wait_key(wait), &mut effect, &stopped).unwrap_err(),
            "PluginChangesPageStopped");
        assert_eq!(fixture.workspace.claim_changes_wait(&mut fixture.host, wait_key(wait), &mut effect, &RunControl::default()).unwrap_err(),
            "PluginChangesWaitUnavailable");
        assert_eq!(fixture.execute(WAIT_STATUS, wait_key(wait)).unwrap()["phase"], "claimed");
        let progress = fixture.host.store_local().inspect_reviewed_changes(package.digest(), &["chosen".into()], None).unwrap();
        assert!(progress.pending && progress.latest.is_none());
        assert_eq!(effect, "not_committed");
    }

    #[test]
    fn a_reviewed_wait_reads_only_the_original_next_page_on_one_claim() {
        use morrow_core::content::CardRecord;
        use plugin_changes_page::{WAIT_START, WAIT_STATUS};
        let archive = include_bytes!("../tests/fixtures/changes-metadata/rust-changes.mplugin");
        let package = Package::decode(archive).unwrap();
        let root = tempfile::tempdir().unwrap();
        let mut fixture = Fixture::open(root.path()).unwrap();
        install_enabled(&mut fixture, &package);
        let key = "11111111111111111111111111111111";
        assert_eq!(fixture.execute(WAIT_START, wait_request(&fixture, &package, key, &["chosen"], 30_000))
            .unwrap()["phase"], "waiting");
        let mut effect = "not_committed";
        let add = |fixture: &mut Fixture, id: &str| {
            let card = CardRecord::new(id, "text", 1, "title", b"body".to_vec()).unwrap();
            fixture.host.store_local_mut().create_local(&format!("create-{id}"), &card).unwrap();
        };
        add(&mut fixture, "unselected");
        assert_eq!(fixture.execute(WAIT_STATUS, wait_key(key)).unwrap()["phase"], "waiting");
        add(&mut fixture, "chosen");
        for _ in 0..2 {
            assert_eq!(fixture.execute(WAIT_STATUS, wait_key(key)).unwrap()["phase"], "available");
        }
        let cards = vec!["chosen".into()];
        assert!(fixture.host.store_local().inspect_reviewed_changes(package.digest(), &cards, None).unwrap().latest.is_none());
        let direct = wait_request(&fixture, &package, "22222222222222222222222222222222", &["chosen"], 30_000);
        assert_eq!(fixture.workspace.run_changes_page(&mut fixture.host, direct, &mut effect, &RunControl::default()).unwrap_err(), "PluginChangesWaitBusy");
        let reply = fixture.workspace.claim_changes_wait(&mut fixture.host, wait_key(key), &mut effect, &RunControl::default()).unwrap();
        assert_eq!(reply["submission"], key);
        assert_eq!(reply["acknowledged"], 1);
        assert_eq!(reply["complete"], true);
        assert_eq!(reply["pending"], false);
        assert_eq!(effect, "committed");
        effect = "not_committed";
        assert_eq!(fixture.workspace.claim_changes_wait(&mut fixture.host, wait_key(key), &mut effect, &RunControl::default()).unwrap_err(),
            "PluginChangesWaitUnavailable");
        assert_eq!(effect, "not_committed");
        assert_eq!(fixture.execute(WAIT_STATUS, wait_key(key)).unwrap()["phase"], "claimed");
        assert_eq!(fixture.execute(WAIT_START, wait_request(&fixture, &package, key, &["chosen"], 30_000)).unwrap_err(),
            "PluginChangesSubmissionUsed");
        let next = "33333333333333333333333333333333";
        assert_eq!(fixture.execute(WAIT_START, wait_request(&fixture, &package, next, &["later"], 30_000))
            .unwrap()["phase"], "waiting");
        add(&mut fixture, "later");
        // Another authorized reader advances the same original subscription before claim.
        let mut other_reader = plugin_changes_page::Session::default();
        let outcome = other_reader.run(&mut fixture.host, Package::decode(archive).unwrap(),
            plugin_changes_page::Request { submission: "44444444444444444444444444444444".into(), page_size: 1 },
            &["later".into()], None, &mut effect, &RunControl::default()).unwrap();
        assert_eq!(outcome.acknowledged, 1);
        assert_eq!(fixture.execute(WAIT_STATUS, wait_key(next)).unwrap()["phase"], "changed");
        assert!(fixture.workspace.claim_changes_wait(&mut fixture.host, wait_key(next), &mut effect, &RunControl::default()).is_err());
    }

    #[test]
    fn cancelled_expired_or_changed_waits_cannot_be_revived() {
        use morrow_core::content::CardRecord;
        use plugin_changes_page::{WAIT_CANCEL, WAIT_START, WAIT_STATUS};
        let archive = include_bytes!("../tests/fixtures/changes-metadata/rust-changes.mplugin");
        let package = Package::decode(archive).unwrap();
        let root = tempfile::tempdir().unwrap();
        let mut fixture = Fixture::open(root.path()).unwrap();
        install_enabled(&mut fixture, &package);
        let cancel = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa";
        let expired = "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb";
        let changed = "cccccccccccccccccccccccccccccccc";
        let card = CardRecord::new("chosen", "text", 1, "title", b"body".to_vec()).unwrap();
        fixture.host.store_local_mut().create_local("create-chosen", &card).unwrap();
        for (key, ms, phase) in [(cancel, 30_000, "cancelled"), (expired, 1_000, "expired"), (changed, 30_000, "changed")] {
            assert_eq!(fixture.execute(WAIT_START, wait_request(&fixture, &package, key, &["chosen"], ms))
                .unwrap()["phase"], "available");
            let action = match phase {
                "cancelled" => WAIT_CANCEL,
                "expired" => { std::thread::sleep(std::time::Duration::from_millis(1_020)); WAIT_STATUS }
                _ => {
                    for enabled in [false, true] {
                        fixture.execute("plugin_enable", Request { enabled: Some(enabled), ..selected(&fixture, &package) }).unwrap();
                    }
                    WAIT_STATUS
                }
            };
            assert_eq!(fixture.execute(action, wait_key(key)).unwrap()["phase"], phase);
            let mut effect = "not_committed";
            assert!(fixture.workspace.claim_changes_wait(&mut fixture.host, wait_key(key), &mut effect, &RunControl::default()).is_err());
            assert_eq!(effect, "not_committed");
        }
        let progress = fixture.host.store_local().inspect_reviewed_changes(package.digest(), &["chosen".into()], None).unwrap();
        assert!(progress.latest.is_none());
        assert!(progress.pending);
    }

    #[test]
    fn dependency_edit_uses_an_exact_review_and_preserves_the_versioned_card() {
        use morrow_core::{content::{Attachment, CardRecord}, versioned_content_change::VersionedContentChange};
        use morrow_workbench_plugin::tasks_v2;
        use prost::Message;

        for archive in DEPENDENCY_GUESTS {
            let root = tempfile::tempdir().unwrap();
            let mut workspace = Fixture::open(root.path()).unwrap();
            let caller = Package::decode(archive).unwrap();
            let provider = Package::decode(PROVIDER_ARCHIVE).unwrap();
            install_enabled(&mut workspace, &caller);
            install_enabled(&mut workspace, &provider);
            workspace.execute("plugin_dependency_bind", binding(&workspace, &caller, &provider)).unwrap();

            let store = workspace.host.store_local_mut();
            let data = b"attachment";
            let blob = store.stage_blob(&mut &data[..], data.len() as u64, None, 0).unwrap();
            let mut properties = tasks_v2::Properties {
                version: 2, description: "abc".into(), category: "灵感".into(), stage: "待整理".into(),
                hypothesis: "keep hypothesis".into(), conclusion: "keep conclusion".into(), favorite: true,
                tasks: vec![tasks_v2::Task { id: "task-a".into(), text: "keep task".into(), ..Default::default() }],
                assets: vec![Default::default()], ..Default::default()
            };
            properties.assets[0].id = "asset-a".into();
            properties.assets[0].name = "note.txt".into();
            properties.assets[0].kind = "file".into();
            properties.assets[0].bytes = blob.byte_length;
            let mut body = properties.encode_to_vec();
            let unknown = [0xa0, 0x06, 0x45];
            body.extend_from_slice(&unknown);
            let card = CardRecord::new_with_attachments("card-a", "idea", 2, "Title", body.clone(), &[Attachment {
                id: "asset-a".into(), display_name: "note.txt".into(), media_type: "text/plain".into(),
                byte_length: blob.byte_length, sha256: blob.sha256,
            }]).unwrap();
            store.create_local("seed-a", &card).unwrap();
            let mut unrelated_properties = tasks_v2::Properties { version: 2, description: "山".into(),
                category: "灵感".into(), stage: "待整理".into(), ..Default::default() };
            let unrelated = CardRecord::new("card-b", "idea", 2, "Other", unrelated_properties.encode_to_vec()).unwrap();
            store.create_local("seed-b", &unrelated).unwrap();
            unrelated_properties.deleted = true;
            unrelated_properties.deleted_at = 10;
            let deleted = CardRecord::new("card-deleted", "idea", 2, "Deleted", unrelated_properties.encode_to_vec()).unwrap();
            store.create_local("seed-deleted", &deleted).unwrap();

            let request = |workspace: &Fixture, id: &str, revision: &str, operation: &str, proof: &str| Request {
                handler: WRAP.into(), edit_proof: proof.into(), card_task: Some(serde_json::from_value(json!({
                    "card": id, "revision": revision, "operation": operation
                })).unwrap()), ..selected(workspace, &caller)
            };
            let task = |workspace: &Fixture, operation: &str, proof: &str| request(workspace, "card-a", "1", operation, proof);
            let committed_card = |workspace: &Fixture| workspace.host.store_local().card("card-a").unwrap().unwrap();
            assert_eq!(workspace.card_task("plugin_card_edit_preview", task(&workspace, "denied", "")).unwrap_err(),
                "PluginCardPermissionRequired");
            workspace.execute("plugin_enable", Request { enabled: Some(true),
                approved: Some(vec!["read-content".into(), "edit-content".into()]), ..selected(&workspace, &caller)
            }).unwrap();
            let catalog = workspace.card_task("plugin_card_catalog", Request::default()).unwrap();
            assert_eq!(catalog["entries"][0]["editHandlers"], json!([WRAP]));
            assert_eq!(workspace.card_task("plugin_card_edit_preview", request(&workspace, "card-b", "1", "binary", "")).unwrap_err(),
                "PluginCardEditOutputInvalid");
            assert_eq!(workspace.card_task("plugin_card_edit_preview", request(&workspace, "card-deleted", "1", "deleted", "")).unwrap_err(),
                "PluginCardChanged");

            let preview = workspace.card_task("plugin_card_edit_preview", task(&workspace, "review-a", "")).unwrap();
            assert_eq!(preview["before"], "abc");
            assert_eq!(preview["after"], "A[B:CBA]");
            assert_eq!(committed_card(&workspace).encode(), card.encode());
            let proof = preview["proof"].as_str().unwrap();
            assert_eq!(workspace.card_task("plugin_card_edit_commit", task(&workspace, "review-a", "wrong")).unwrap_err(),
                "PluginCardEditChanged");
            workspace.card_task("plugin_card_edit_cancel", task(&workspace, "review-a", proof)).unwrap();
            assert_eq!(workspace.card_task("plugin_card_edit_commit", task(&workspace, "review-a", proof)).unwrap_err(),
                "PluginCardEditChanged");

            let preview = workspace.card_task("plugin_card_edit_preview", task(&workspace, "review-b", "")).unwrap();
            workspace.execute("plugin_dependency_unbind", binding(&workspace, &caller, &provider)).unwrap();
            workspace.execute("plugin_dependency_bind", binding(&workspace, &caller, &provider)).unwrap();
            assert_eq!(workspace.card_task("plugin_card_edit_commit", task(&workspace, "review-b", preview["proof"].as_str().unwrap()))
                .unwrap_err(), "PluginLibraryRevisionChanged");

            let preview = workspace.card_task("plugin_card_edit_preview", task(&workspace, "review-c", "")).unwrap();
            let mut owner = workspace.host.connect().unwrap();
            let started = workspace.started;
            let clock = || started.elapsed().as_millis() as u64 + 1;
            let now = clock();
            workspace.host.grant(&mut owner, GrantKind::EditContent, "card-a", now + 3000, now).unwrap();
            workspace.host.edit_versioned_content(&owner, &VersionedContentChange { operation_id: "other-edit".into(),
                source_card: card.encode(), title: "Current title".into(), body, preview_text: String::new(), attachments: None,
            }, clock).unwrap();
            workspace.host.disconnect(&owner).unwrap();
            assert_eq!(workspace.card_task("plugin_card_edit_commit", task(&workspace, "review-c", preview["proof"].as_str().unwrap()))
                .unwrap_err(), "PluginCardChanged");

            let final_edit = |workspace: &Fixture, proof: &str| request(workspace, "card-a", "2", "confirmed-edit", proof);
            let preview = workspace.card_task("plugin_card_edit_preview", final_edit(&workspace, "")).unwrap();
            let proof = preview["proof"].as_str().unwrap();
            let committed = workspace.card_task("plugin_card_edit_commit", final_edit(&workspace, proof)).unwrap();
            let receipt = &committed["result"]["receipt"];
            assert_eq!(receipt["operation"], "confirmed-edit");
            assert_eq!(receipt["revision"], "3");
            assert_eq!(workspace.card_task("plugin_card_edit_commit", final_edit(&workspace, proof)).unwrap_err(), "PluginCardCheckReceipt");
            drop(workspace);

            let mut workspace = Fixture::open(root.path()).unwrap();
            let status = workspace.card_task("plugin_card_status", final_edit(&workspace, "")).unwrap();
            assert_eq!(status["lookup"]["receipt"], *receipt);
            let current = committed_card(&workspace);
            assert_eq!(current.summary().title, "Current title");
            assert_eq!(current.attachments(), card.attachments());
            assert!(current.body().windows(unknown.len()).any(|window| window == unknown));
            properties.description = "A[B:CBA]".into();
            assert_eq!(tasks_v2::decode("card-a", "Current title", &current.body()).unwrap(), properties);
            assert_eq!(workspace.host.store_local().card("card-b").unwrap().unwrap().encode(), unrelated.encode());
        }
    }

    #[test]
    fn approvals_are_exact_version_subsets_that_survive_disable_and_restart() {
        let root = tempfile::tempdir().unwrap();
        let mut workspace = Fixture::open(root.path()).unwrap();
        let sample = Package::decode(GUESTS[0]).unwrap();
        let mut manifest = sample.manifest().clone();
        manifest.requested_capabilities = vec![Capability::ReadContent as i32, Capability::EditContent as i32];
        let package = Package::build(manifest.clone(), sample.module()).unwrap();
        let preview = workspace.import("plugin_inspect", selected(&workspace, &package), &mut package.archive()).unwrap();
        assert_eq!(preview["preview"]["declared"], json!(["edit-content", "read-content"]));
        assert_eq!(preview["preview"]["approved"], json!([]));
        workspace.import("plugin_import", selected(&workspace, &package), &mut package.archive()).unwrap();
        let revision = workspace.workspace.registry.revision();
        for names in [vec!["rename"], vec!["read-content", "read-content"], vec!["local-files"]] {
            assert_eq!(workspace.execute("plugin_enable", Request { enabled: Some(true),
                approved: Some(names.into_iter().map(str::to_owned).collect()), ..selected(&workspace, &package)
            }).unwrap_err(), "PluginApprovalInvalid");
            assert_eq!(workspace.workspace.registry.revision(), revision);
        }
        let stale = selected(&workspace, &package);
        workspace.execute("plugin_enable", Request { enabled: Some(true),
            approved: Some(vec!["read-content".into()]), ..selected(&workspace, &package)
        }).unwrap();
        assert_eq!(workspace.execute("plugin_enable", stale).unwrap_err(), "PluginLibraryRevisionChanged");
        let output = workspace.execute("plugin_transform", input(&workspace, &package, "bytes.reverse", b"abc")).unwrap();
        assert_eq!(output["output"], STANDARD.encode(b"cba"));
        assert_eq!(workspace.execute("plugin_enable", Request {
            approved: Some(vec![]), ..selected(&workspace, &package)
        }).unwrap_err(), "PluginApprovalInvalid");
        workspace.execute("plugin_enable", selected(&workspace, &package)).unwrap();
        drop(workspace);

        let mut workspace = Fixture::open(root.path()).unwrap();
        let list = workspace.execute("plugin_list", Request::default()).unwrap();
        assert_eq!(list["entries"][0]["enabled"], false);
        assert_eq!(list["entries"][0]["approved"], json!(["read-content"]));
        manifest.package_version = "1.1.0".into();
        manifest.requested_capabilities = vec![Capability::EditContent as i32];
        let upgraded = Package::build(manifest, sample.module()).unwrap();
        workspace.import("plugin_import", selected(&workspace, &upgraded), &mut upgraded.archive()).unwrap();
        assert_eq!(workspace.execute("plugin_enable", selected(&workspace, &package)).unwrap_err(), "PluginSelectionChanged");
        let list = workspace.execute("plugin_list", Request::default()).unwrap();
        assert_eq!(list["entries"][0]["approved"], json!([]));
        assert_eq!(list["entries"][0]["enabled"], false);
    }

    #[test]
    fn stock_dependency_guests_use_only_the_approved_version_and_restore_the_binding() {
        for caller_archive in DEPENDENCY_GUESTS {
            let root = tempfile::tempdir().unwrap();
            let mut workspace = Fixture::open(root.path()).unwrap();
            let caller = Package::decode(caller_archive).unwrap();
            let provider = Package::decode(PROVIDER_ARCHIVE).unwrap();
            install_enabled(&mut workspace, &caller);
            install_enabled(&mut workspace, &provider);
            let preview = workspace.import("plugin_inspect", selected(&workspace, &caller), &mut caller.archive()).unwrap();
            assert_eq!(preview["preview"]["dependencies"][0]["slot"], "reverse");
            assert!(preview["preview"]["dependencies"][0]["provider"].is_null());
            assert!(workspace.execute("plugin_transform", input(&workspace, &caller, WRAP, b"abc")).is_err());

            let choices = workspace.execute("plugin_dependency_candidates", Request {
                slot: "reverse".into(), ..selected(&workspace, &caller)
            }).unwrap();
            assert_eq!(choices["candidates"].as_array().unwrap().len(), 1);
            assert_eq!(choices["candidates"][0]["digest"], hex(&provider.digest()));
            assert_eq!(workspace.execute("plugin_dependency_bind", Request {
                provider_digest: "0".repeat(64), ..binding(&workspace, &caller, &provider)
            }).unwrap_err(), "PluginSelectionChanged");
            let approval = binding(&workspace, &caller, &provider);
            workspace.execute("plugin_dependency_bind", binding(&workspace, &caller, &provider)).unwrap();
            assert_eq!(workspace.execute("plugin_dependency_bind", approval).unwrap_err(), "PluginLibraryRevisionChanged");

            let outcome = workspace.execute("plugin_transform", input(&workspace, &caller, WRAP, &[b'a', 0, 255, b'z'])).unwrap();
            assert_eq!(outcome["output"], STANDARD.encode([b'A', b'[', b'B', b':', b'Z', 255, 0, b'A', b']']));
            drop(workspace);

            let mut workspace = Fixture::open(root.path()).unwrap();
            let list = workspace.execute("plugin_list", Request::default()).unwrap();
            let entry = list["entries"].as_array().unwrap().iter()
                .find(|entry| entry["id"] == caller.manifest().package_id).unwrap();
            assert_eq!(entry["runnable"], true);
            assert_eq!(entry["dependencies"][0]["provider"]["digest"], hex(&provider.digest()));
            let outcome = workspace.execute("plugin_transform", input(&workspace, &caller, WRAP, b"abc")).unwrap();
            assert_eq!(outcome["output"], STANDARD.encode(b"A[B:CBA]"));
            workspace.execute("plugin_enable", selected(&workspace, &provider)).unwrap();
            assert!(workspace.execute("plugin_transform", input(&workspace, &caller, WRAP, b"abc")).is_err());
            workspace.execute("plugin_enable", Request { enabled: Some(true), ..selected(&workspace, &provider) }).unwrap();
            workspace.execute("plugin_dependency_unbind", binding(&workspace, &caller, &provider)).unwrap();
            assert!(workspace.execute("plugin_transform", input(&workspace, &caller, WRAP, b"abc")).is_err());
        }
    }

    #[test]
    fn optional_graph_routes_nested_calls_and_stops_on_cycles_and_provider_replacement() {
        let root = tempfile::tempdir().unwrap();
        let mut workspace = Fixture::open(root.path()).unwrap();
        let package = Package::decode(DEPENDENCY_GUESTS[0]).unwrap();
        let mut manifest = package.manifest().clone();
        manifest.dependencies[0].optional = true;
        manifest.dependencies[0].handler = WRAP.into();
        let caller = Package::build(manifest, package.module()).unwrap();
        let package = Package::decode(DEPENDENCY_GUESTS[1]).unwrap();
        let mut manifest = package.manifest().clone();
        manifest.dependencies[0].optional = true;
        let middle = Package::build(manifest.clone(), package.module()).unwrap();
        let last = Package::decode(PROVIDER_ARCHIVE).unwrap();
        for package in [&caller, &middle, &last] { install_enabled(&mut workspace, package); }
        workspace.execute("plugin_dependency_bind", binding(&workspace, &caller, &middle)).unwrap();
        assert_eq!(workspace.execute("plugin_transform", input(&workspace, &caller, WRAP, b"abc")).unwrap_err(),
            "PluginDependencyUnavailable");
        workspace.execute("plugin_dependency_bind", binding(&workspace, &middle, &last)).unwrap();
        let output = workspace.execute("plugin_transform", input(&workspace, &caller, WRAP, b"abc")).unwrap();
        assert_eq!(output["output"], STANDARD.encode(b"A[A[B:CBA]]"));

        let version = semver::Version::parse(&manifest.package_version).unwrap();
        manifest.package_version = format!("{}.{}.{}", version.major, version.minor, version.patch + 1);
        manifest.dependencies[0].handler = WRAP.into();
        let upgraded = Package::build(manifest, middle.module()).unwrap();
        install_enabled(&mut workspace, &upgraded);
        assert!(workspace.workspace.registry.dependency(&caller.manifest().package_id, "reverse").is_none());
        assert_eq!(workspace.execute("plugin_transform", input(&workspace, &caller, WRAP, b"abc")).unwrap_err(),
            "PluginDependencyUnavailable");
        workspace.execute("plugin_dependency_bind", binding(&workspace, &caller, &upgraded)).unwrap();
        workspace.execute("plugin_dependency_bind", binding(&workspace, &upgraded, &caller)).unwrap();
        assert_eq!(workspace.execute("plugin_transform", input(&workspace, &caller, WRAP, b"abc")).unwrap_err(),
            "PluginDependencyCycle");
    }

    #[test]
    fn windows_guest_packages_require_confirmation_and_enable_before_returning_exact_bytes() {
        let root = tempfile::tempdir().unwrap();
        let mut workspace = Fixture::open(root.path()).unwrap();
        for (index, archive) in GUESTS.into_iter().enumerate() {
            let package = Package::decode(archive).unwrap();
            let expected_revision = workspace.workspace.registry.revision();
            let preview = workspace.import("plugin_inspect", selected(&workspace, &package), &mut &archive[..]).unwrap();
            assert_eq!(preview["preview"]["digest"], hex(&package.digest()));
            assert_eq!(workspace.workspace.registry.revision(), expected_revision);
            assert_eq!(workspace.workspace.registry.selections().count(), index);
            let stale = Request { revision: (expected_revision + 1).to_string(), ..selected(&workspace, &package) };
            assert!(workspace.import("plugin_import", stale, &mut &archive[..]).is_err());
            let changed = Request { digest: "00".repeat(32), ..selected(&workspace, &package) };
            assert!(workspace.import("plugin_import", changed, &mut &archive[..]).is_err());
            workspace.import("plugin_import", selected(&workspace, &package), &mut &archive[..]).unwrap();
            assert!(workspace.execute("plugin_transform", input(&workspace, &package, "bytes.reverse", b"abc")).is_err());
            workspace.execute("plugin_enable", Request { enabled: Some(true), ..selected(&workspace, &package) }).unwrap();
            let out = workspace.execute("plugin_transform", input(&workspace, &package, "bytes.reverse", b"abc")).unwrap();
            assert_eq!(out["output"], STANDARD.encode(b"cba"));
            let out = workspace.execute("plugin_transform", input(&workspace, &package, "bytes.reverse", &[0, 0xff, 0x42])).unwrap();
            assert_eq!(out["output"], STANDARD.encode([0x42, 0xff, 0]));
            assert!(workspace.execute("plugin_transform", input(&workspace, &package, "bytes.require-ascii", &[0xff])).is_err());
        }
        drop(workspace);

        let mut workspace = Fixture::open(root.path()).unwrap();
        let entries = workspace.execute("plugin_list", Request::default()).unwrap();
        assert_eq!(entries["entries"].as_array().unwrap().len(), 3);
        assert!(entries["entries"].as_array().unwrap().iter().all(|entry| entry["enabled"] == true));
        let package = Package::decode(GUESTS[0]).unwrap();
        workspace.execute("plugin_enable", selected(&workspace, &package)).unwrap();
        assert!(workspace.execute("plugin_transform", input(&workspace, &package, "bytes.reverse", b"abc")).is_err());
        workspace.execute("plugin_remove", selected(&workspace, &package)).unwrap();
        assert_eq!(workspace.workspace.registry.selections().count(), 2);
    }

    #[test]
    fn catalog_pages_bind_the_same_revision_and_keep_themes_in_their_existing_workspace() {
        let root = tempfile::tempdir().unwrap();
        let mut workspace = Fixture::open(root.path()).unwrap();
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

    fn form_handle(reply: &Value) -> plugin_form::Request {
        serde_json::from_value(json!({"view": reply["form"]["view"], "generation": reply["form"]["generation"]})).unwrap()
    }

    fn form_event(reply: &Value, serial: &str, kind: &str, node: &str, action: &str, text: &str) -> plugin_form::Request {
        serde_json::from_value(json!({"view": reply["form"]["view"], "generation": reply["form"]["generation"],
            "revision": reply["form"]["revision"], "serial": serial, "kind": kind, "node": node, "action": action, "text": text})).unwrap()
    }

    #[test]
    fn form_is_revoked_when_its_bound_provider_changes() {
        let root = tempfile::tempdir().unwrap();
        let mut workspace = Fixture::open(root.path()).unwrap();
        let form = Package::decode(include_bytes!("../tests/fixtures/forms/rust-ui.mplugin")).unwrap();
        let caller = Package::decode(DEPENDENCY_GUESTS[0]).unwrap();
        let mut manifest = form.manifest().clone();
        manifest.required_features.push("dependencies-v1".into());
        manifest.dependencies = caller.manifest().dependencies.clone();
        manifest.requested_capabilities = vec![Capability::ReadContent as i32];
        let form = Package::build(manifest, form.module()).unwrap();
        let provider = Package::decode(PROVIDER_ARCHIVE).unwrap();
        let unrelated = Package::decode(GUESTS[1]).unwrap();
        for package in [&form, &provider, &unrelated] { install_enabled(&mut workspace, package); }
        workspace.execute("plugin_dependency_bind", binding(&workspace, &form, &provider)).unwrap();
        let open = workspace.execute("plugin_ui_open", selected(&workspace, &form)).unwrap();
        assert_eq!(open["form"]["revision"], "1");
        workspace.execute("plugin_enable", selected(&workspace, &unrelated)).unwrap();
        assert!(workspace.workspace.form.is_some());
        workspace.execute("plugin_enable", Request { enabled: Some(true),
            approved: Some(vec!["read-content".into()]), ..selected(&workspace, &form)
        }).unwrap();
        assert!(workspace.workspace.form.is_none());
        let open = workspace.execute("plugin_ui_open", selected(&workspace, &form)).unwrap();
        assert_eq!(open["form"]["revision"], "1");
        workspace.execute("plugin_enable", selected(&workspace, &provider)).unwrap();
        assert!(workspace.workspace.form.is_none());
        assert_eq!(workspace.execute("plugin_ui_event", Request {
            form: form_event(&open, "1", "editText", "title", "edit", "new"), ..selected(&workspace, &form)
        }).unwrap_err(), "PluginFormChanged");
    }

    #[test]
    fn original_windows_form_packages_edit_and_reject_with_authoritative_counters() {
        let root = tempfile::tempdir().unwrap();
        let mut workspace = Fixture::open(root.path()).unwrap();
        let packages: [&[u8]; 3] = [include_bytes!("../tests/fixtures/forms/rust-ui.mplugin"),
            include_bytes!("../tests/fixtures/forms/c-ui.mplugin"), include_bytes!("../tests/fixtures/forms/cpp-ui.mplugin")];
        for archive in packages {
            let package = Package::decode(archive).unwrap();
            let preview = workspace.import("plugin_inspect", selected(&workspace, &package), &mut &archive[..]).unwrap();
            assert_eq!(preview["preview"]["supportsForm"], true);
            workspace.import("plugin_import", selected(&workspace, &package), &mut &archive[..]).unwrap();
            assert!(workspace.execute("plugin_ui_open", selected(&workspace, &package)).is_err());
            workspace.execute("plugin_enable", Request { enabled: Some(true), ..selected(&workspace, &package) }).unwrap();
            assert!(workspace.execute("plugin_transform", input(&workspace, &package, "ui.form", b"seed")).is_err());
            let open = workspace.execute("plugin_ui_open", Request {
                input: "seed".into(), ..selected(&workspace, &package)
            }).unwrap();
            assert_eq!(open["form"]["revision"], "1");
            assert_eq!(open["form"]["serial"], "0");
            let title = &open["form"]["nodes"][2];
            assert_eq!(title["id"], "title");
            assert_eq!(title["kind"], "textInput");
            assert_eq!(title["text"], "seed");
            assert_eq!(title["maxBytes"], 32);

            let wrong = workspace.execute("plugin_ui_event", Request {
                form: form_event(&open, "1", "editText", "title", "apply", "工作台"), ..selected(&workspace, &package)
            }).unwrap();
            assert_eq!(wrong["form"]["failure"]["kind"], "rejected");
            assert_eq!(wrong["form"]["serial"], "0");
            let edited = workspace.execute("plugin_ui_event", Request {
                form: form_event(&open, "1", "editText", "title", "title.edit", "工作台🧪"), ..selected(&workspace, &package)
            }).unwrap();
            assert_eq!(edited["form"]["nodes"][2]["text"], "工作台🧪");
            assert_eq!(edited["form"]["revision"], "2");
            assert_eq!(edited["form"]["serial"], "1");
            let replay = workspace.execute("plugin_ui_event", Request {
                form: form_event(&open, "1", "editText", "title", "title.edit", "old"), ..selected(&workspace, &package)
            }).unwrap();
            assert_eq!(replay["form"]["serial"], "1");
            assert_eq!(replay["form"]["failure"]["kind"], "rejected");
            let rejected_by_guest = workspace.execute("plugin_ui_event", Request {
                form: form_event(&edited, "2", "activate", "apply", "apply", ""), ..selected(&workspace, &package)
            }).unwrap();
            assert_eq!(rejected_by_guest["form"]["failure"]["kind"], "plugin");
            assert_eq!(rejected_by_guest["form"]["revision"], "2");
            assert_eq!(rejected_by_guest["form"]["serial"], "2");

            let fresh = workspace.execute("plugin_ui_open", selected(&workspace, &package)).unwrap();
            assert_ne!(fresh["form"]["generation"], open["form"]["generation"]);
            workspace.execute("plugin_ui_close", Request { form: form_handle(&open), ..selected(&workspace, &package) }).unwrap();
            let edited_fresh = workspace.execute("plugin_ui_event", Request {
                form: form_event(&fresh, "1", "editText", "title", "title.edit", "new"), ..selected(&workspace, &package)
            }).unwrap();
            assert_eq!(edited_fresh["form"]["nodes"][2]["text"], "new");
            workspace.execute("plugin_enable", selected(&workspace, &package)).unwrap();
            assert!(workspace.execute("plugin_ui_event", Request {
                form: form_event(&edited_fresh, "2", "editText", "title", "title.edit", "closed"), ..selected(&workspace, &package)
            }).is_err());
            workspace.execute("plugin_ui_close", Request { form: form_handle(&fresh), ..selected(&workspace, &package) }).unwrap();
        }
    }
}
