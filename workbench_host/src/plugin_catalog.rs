//! Trusted local catalog adapter. Package declarations are not object grants.
use crate::{Result, Workbench, WorkbenchState, now};
#[cfg(not(target_arch = "wasm32"))]
use morrow_core::plugin_package::catalog;
use morrow_core::{
    lifecycle::{GrantKind, InstancePhase},
    plugin_package::{Package, io::IoCapability, registry::Selection},
    task::{Invocation, Transform},
};
use morrow_plugin_runtime::{
    Limits,
    inline_ui::{InlineUi, Reply},
    instance_pool::Session,
    package::PreparedPackage,
};
#[cfg(not(target_arch = "wasm32"))]
use std::path::Path;
use std::{collections::BTreeSet, time::Duration};
#[derive(Debug)]
pub struct PluginCatalogPage {
    pub revision: u64,
    pub entries: Vec<PluginEntry>,
    pub cursor: String,
}
#[derive(Debug)]
pub struct PluginEntry {
    pub id: String,
    pub name: String,
    pub version: String,
    pub digest: Vec<u8>,
    pub enabled: bool,
    pub builtin: bool,
    pub available: bool,
    pub declared: Vec<String>,
    pub approved: Vec<String>,
    pub declared_io: Vec<String>,
    pub approved_io: Vec<String>,
    pub io_handlers: Vec<String>,
    /// A declaration on this exact package, never a runtime approval.
    pub mutation_supported: bool,
    pub content_task_supported: bool,
    pub changes_metadata_supported: bool,
    pub directory_supported: bool,
    pub blob_upload_supported: bool,
    pub blob_upload_approved: bool,
    pub blob_upload_handlers: Vec<String>,
    pub blob_upload_max_bytes: u64,
    pub fs_watch_supported: bool,
    pub fs_watch_approved: bool,
    pub fs_watch_handlers: Vec<String>,
    pub fs_watch_max_frames: u32,
    pub fs_watch_max_wire_bytes: u64,
    pub fs_watch_max_window_ms: u64,
    pub blob_planners: Vec<(String, String)>,
    pub mutation_budget: Option<MutationBudgetDeclaration>,
    pub channel_supported: bool,
    pub channel_handlers: Vec<String>,
    pub channel_kinds: Vec<u16>,
    pub channel_budget: Option<morrow_core::channel::Budget>,
    pub handlers: Vec<PluginHandler>,
    pub dependencies: Vec<String>,
    pub issue: String,
}
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct MutationBudgetDeclaration {
    pub max_job_bytes: u64,
    pub max_bytes: u64,
    pub max_resources: u32,
}
#[derive(Debug)]
pub struct PluginHandler {
    pub name: String,
    pub input_type: String,
    pub output_type: String,
    pub max_input_bytes: u32,
    pub max_output_bytes: u32,
}
pub(crate) struct ExternalUi {
    pub(crate) ui: InlineUi,
    session: Session,
    id: String,
    digest: [u8; 32],
}
fn capability(kind: GrantKind) -> &'static str {
    match kind {
        GrantKind::Rename => "rename",
        GrantKind::ReadSummary => "summary",
        GrantKind::QueryOperation => "operation",
        GrantKind::ReadAttachment => "attachment",
        GrantKind::CreateContent => "create-content",
        GrantKind::EditContent => "edit-content",
        GrantKind::ReadContent => "read-content",
    }
}
fn io_capability(kind: IoCapability) -> &'static str {
    match kind {
        IoCapability::FileRead => "file-read",
        IoCapability::FileList => "file-list",
        IoCapability::FileCreate => "file-create",
        IoCapability::FileReplace => "file-replace",
        IoCapability::FileDelete => "file-delete",
        IoCapability::FileRename => "file-rename",
        IoCapability::HttpRequest => "http-request",
        IoCapability::HttpListen => "http-listen",
        IoCapability::HttpPublish => "http-publish",
        IoCapability::CredentialUse => "credential-use",
        IoCapability::WebSocketConnect => "websocket-connect",
    }
}
fn io_approval(values: &[String]) -> Result<BTreeSet<IoCapability>> {
    if values.len() > morrow_core::plugin_package::io::MAX_CAPABILITIES {
        return Err("IO capability decision budget".into());
    }
    let mut set = BTreeSet::new();
    for value in values {
        let kind = (1..=morrow_core::plugin_package::io::MAX_CAPABILITIES as i32)
            .filter_map(|n| IoCapability::from_number(n).ok())
            .find(|&kind| io_capability(kind) == value)
            .ok_or("unknown IO capability")?;
        if !set.insert(kind) {
            return Err("duplicate IO capability".into());
        }
    }
    Ok(set)
}
fn approval(values: &[String]) -> Result<BTreeSet<GrantKind>> {
    let mut set = BTreeSet::new();
    for value in values {
        let kind = match value.as_str() {
            "rename" => GrantKind::Rename,
            "summary" => GrantKind::ReadSummary,
            "operation" => GrantKind::QueryOperation,
            "attachment" => GrantKind::ReadAttachment,
            "create-content" => GrantKind::CreateContent,
            "edit-content" => GrantKind::EditContent,
            "read-content" => GrantKind::ReadContent,
            _ => return Err(format!("未知插件权限：{value}").into()),
        };
        if !set.insert(kind) {
            return Err("权限重复。".into());
        }
    }
    Ok(set)
}
const CHANNEL_ROUTE_ISSUE: &str = "此插件需要流/事件通道；当前工作台尚未接入，不能启用或运行。";
fn reject_unbound_channel(package: &Package) -> Result<()> {
    if package.channel_declaration().is_some() {
        return Err(CHANNEL_ROUTE_ISSUE.into());
    }
    Ok(())
}
/// Browser UI presentation admission never grants content, IO, service or dependency access.
pub(crate) fn validate_browser_theme(p: &Package) -> Result<()> {
    reject_unbound_channel(p)?;
    if !p.is_ui_presentation()
        || !p.capabilities().is_empty()
        || p.io_declaration().is_some()
        || !p.manifest().dependencies.is_empty()
        || p.manifest()
            .required_features
            .iter()
            .any(|f| f == morrow_core::plugin_package::DEPENDENCY_CALLS_FEATURE)
    {
        return Err("[WEB_UI_PLUGIN_REQUIRED] 当前 Web 入口仅支持无业务权限、IO 或依赖的界面插件（主题/布局/效果） / This Web entry supports pure UI presentation plugins (theme/layout/effect) only".into());
    }
    Ok(())
}

impl WorkbenchState {
    fn channel_route_ready(&self, p: &Package) -> bool {
        #[cfg(not(target_arch = "wasm32"))]
        {
            self.local_channel_owner.is_some()
                && p.capabilities().is_empty()
                && p.io_declaration().is_none()
                && p.manifest().dependencies.is_empty()
        }
        #[cfg(target_arch = "wasm32")]
        {
            let _ = p;
            false
        }
    }
    fn builtin_id(&self, id: &str) -> bool {
        id == "org.morrow.workbench"
            || self
                .bundle
                .as_ref()
                .is_some_and(|b| b.manifest().package_id == id)
    }
    fn catalog_revision(&self, expected: Option<u64>) -> Result<u64> {
        let r = self.manager.as_ref().ok_or("插件管理不可用。")?.revision();
        if expected.is_some_and(|e| e != r) {
            return Err("插件状态已变化，请刷新后重新确认。".into());
        }
        Ok(r)
    }
    pub(crate) fn external_package(
        &self,
        id: &str,
        digest: &[u8],
        revision: u64,
    ) -> Result<Package> {
        self.catalog_revision(Some(revision))?;
        if self.builtin_id(id) {
            return Err("内置工作台插件请使用原设置入口。".into());
        }
        let s = self
            .manager
            .as_ref()
            .unwrap()
            .selection(id)
            .ok_or("插件未选择或已移除。")?;
        if digest != s.digest {
            return Err("插件摘要已变化，请重新确认。".into());
        }
        Ok(self
            .manager
            .as_ref()
            .ok_or("插件目录不可用。")?
            .installed_package(s.digest)?)
    }
    fn entry(&self, p: &Package, s: Option<&Selection>) -> PluginEntry {
        let m = p.manifest();
        let issue = if p.channel_declaration().is_some() && !self.channel_route_ready(p) {
            CHANNEL_ROUTE_ISSUE.into()
        } else if m.dependencies.iter().any(|d| !d.optional) {
            "此插件需要依赖批准；当前管理界面尚不支持配置依赖，不能运行。".into()
        } else {
            match PreparedPackage::new(
                Package::decode(p.archive()).expect("validated immutable package"),
                Limits::default(),
            ) {
                Ok(_) => String::new(),
                Err(e) => format!("插件不能准备执行：{e:?}"),
            }
        };
        self.entry_metadata(p, s, issue)
    }
    #[cfg(target_os = "android")]
    pub(crate) fn android_bundled_entry(&self, package: &Package) -> PluginEntry {
        let mut entry = self.entry_metadata(package, None, String::new());
        entry.builtin = true;
        entry.enabled = true;
        entry
    }
    fn entry_metadata(&self, p: &Package, s: Option<&Selection>, issue: String) -> PluginEntry {
        let m = p.manifest();
        let selected = s.filter(|s| s.digest == p.digest());
        PluginEntry {
            id: m.package_id.clone(),
            name: m.display_name.clone(),
            version: m.package_version.clone(),
            digest: p.digest().to_vec(),
            enabled: selected.is_some_and(|s| s.enabled),
            builtin: self.builtin_id(&m.package_id),
            available: issue.is_empty(),
            declared: p
                .capabilities()
                .iter()
                .map(|&k| capability(k).into())
                .collect(),
            approved: selected.map_or(vec![], |s| {
                s.approved.iter().map(|&k| capability(k).into()).collect()
            }),
            declared_io: p
                .io_capabilities()
                .iter()
                .map(|&k| io_capability(k).into())
                .collect(),
            approved_io: selected.map_or(vec![], |s| {
                s.approved_io
                    .iter()
                    .map(|&k| io_capability(k).into())
                    .collect()
            }),
            io_handlers: p
                .io_declaration()
                .map_or_else(Vec::new, |d| d.handlers.clone()),
            mutation_supported: p.mutation_enabled(),
            content_task_supported: crate::plugin_content::supports(p),
            changes_metadata_supported: cfg!(windows) && p.is_changes_metadata(),
            directory_supported: m
                .required_features
                .iter()
                .any(|feature| feature == morrow_core::plugin_package::DIRECTORY_REQUEST_FEATURE),
            blob_upload_supported: p.blob_upload_declaration().is_some(),
            blob_upload_approved: selected.is_some_and(|s| s.approved_blob_upload),
            blob_upload_handlers: p
                .blob_upload_declaration()
                .map_or_else(Vec::new, |d| d.handlers.clone()),
            blob_upload_max_bytes: p
                .blob_upload_declaration()
                .map_or(0, |d| d.max_object_bytes),
            fs_watch_supported: p.fs_watch_declaration().is_some(),
            fs_watch_approved: selected.is_some_and(|s| s.approved_fs_watch),
            fs_watch_handlers: p
                .fs_watch_declaration()
                .map_or_else(Vec::new, |d| d.handlers.clone()),
            fs_watch_max_frames: p.fs_watch_declaration().map_or(0, |d| d.max_frames),
            fs_watch_max_wire_bytes: p.fs_watch_declaration().map_or(0, |d| d.max_wire_bytes),
            fs_watch_max_window_ms: p.fs_watch_declaration().map_or(0, |d| d.max_window_ms),
            blob_planners: m
                .blob_upload_proposal_declaration
                .as_ref()
                .map_or_else(Vec::new, |d| {
                    d.handlers
                        .iter()
                        .map(|h| (h.handler.clone(), h.upload_handler.clone()))
                        .collect()
                }),
            channel_supported: p.channel_declaration().is_some(),
            channel_handlers: p
                .channel_declaration()
                .map_or_else(Vec::new, |d| d.handlers.clone()),
            channel_kinds: p.channel_declaration().map_or_else(Vec::new, |d| {
                d.kinds.iter().map(|kind| *kind as u16).collect()
            }),
            channel_budget: p
                .channel_declaration()
                .and_then(|d| d.budget.as_ref())
                .and_then(|b| morrow_core::channel::Budget::from_proto(b).ok()),
            mutation_budget: p.mutation_budget().map(|budget| MutationBudgetDeclaration {
                max_resources: budget.max_resources,
                max_job_bytes: budget.max_job_bytes,
                max_bytes: budget.max_bytes,
            }),
            handlers: m
                .transform_handlers
                .iter()
                .map(|h| PluginHandler {
                    name: h.handler.clone(),
                    input_type: h.input_type.clone(),
                    output_type: h.output_type.clone(),
                    max_input_bytes: h.max_input_bytes,
                    max_output_bytes: h.max_output_bytes,
                })
                .collect(),
            dependencies: m
                .dependencies
                .iter()
                .map(|d| {
                    format!(
                        "{}: {} ({} → {}), {} [{}]",
                        d.slot,
                        d.handler,
                        d.input_type,
                        d.output_type,
                        d.provider_version,
                        if d.optional { "optional" } else { "required" }
                    )
                })
                .collect(),
            issue,
        }
    }
    pub fn catalog_page(&self, cursor: &str, expected: Option<u64>) -> Result<PluginCatalogPage> {
        let revision = self.catalog_revision(expected)?;
        if !cursor.is_empty() && expected.is_none() {
            return Err("后续目录页必须绑定原状态版本。".into());
        }
        let manager = self.manager.as_ref().unwrap();
        if !cursor.is_empty() && manager.selection(cursor).is_none() {
            return Err("无效插件目录游标。".into());
        }
        let mut entries = vec![];
        let mut next = String::new();
        for s in manager
            .selections()
            .filter(|s| s.package_id.as_str() > cursor)
            .take(3)
        {
            if entries.len() == 2 {
                next = entries.last().map(|e: &PluginEntry| e.id.clone()).unwrap();
                break;
            }
            match self
                .manager
                .as_ref()
                .ok_or("插件目录不可用。")?
                .installed_package(s.digest)
            {
                Ok(p) => entries.push(self.entry(&p, Some(s))),
                Err(e) => entries.push(PluginEntry {
                    id: s.package_id.clone(),
                    name: s.package_id.clone(),
                    version: String::new(),
                    digest: s.digest.to_vec(),
                    enabled: s.enabled,
                    builtin: self.builtin_id(&s.package_id),
                    available: false,
                    declared: vec![],
                    approved: s.approved.iter().map(|&k| capability(k).into()).collect(),
                    declared_io: vec![],
                    io_handlers: vec![],
                    content_task_supported: false,
                    changes_metadata_supported: false,
                    mutation_supported: false,
                    directory_supported: false,
                    blob_upload_supported: false,
                    blob_upload_approved: false,
                    blob_upload_handlers: vec![],
                    blob_upload_max_bytes: 0,
                    fs_watch_supported: false,
                    fs_watch_approved: false,
                    fs_watch_handlers: vec![],
                    fs_watch_max_frames: 0,
                    fs_watch_max_wire_bytes: 0,
                    fs_watch_max_window_ms: 0,
                    blob_planners: vec![],
                    mutation_budget: None,
                    channel_supported: false,
                    channel_handlers: vec![],
                    channel_kinds: vec![],
                    channel_budget: None,
                    approved_io: s
                        .approved_io
                        .iter()
                        .map(|&k| io_capability(k).into())
                        .collect(),
                    handlers: vec![],
                    dependencies: vec![],
                    issue: format!("已选包不可用：{e}"),
                }),
            }
        }
        Ok(PluginCatalogPage {
            revision,
            entries,
            cursor: next,
        })
    }
    #[cfg(not(target_arch = "wasm32"))]
    pub fn inspect_plugin(&self, path: &Path) -> Result<PluginCatalogPage> {
        self.catalog_revision(None)?;
        self.inspect_package(catalog::read_file(path)?)
    }
    pub fn inspect_plugin_bytes(&self, bytes: &[u8]) -> Result<PluginCatalogPage> {
        self.catalog_revision(None)?;
        let p = Package::decode(bytes)?;
        #[cfg(target_arch = "wasm32")]
        validate_browser_theme(&p)?;
        self.inspect_package(p)
    }
    fn inspect_package(&self, p: Package) -> Result<PluginCatalogPage> {
        let revision = self.catalog_revision(None)?;
        let entry = self.entry(
            &p,
            self.manager
                .as_ref()
                .unwrap()
                .selection(&p.manifest().package_id),
        );
        Ok(PluginCatalogPage {
            revision,
            entries: vec![entry],
            cursor: String::new(),
        })
    }
    #[cfg(not(target_arch = "wasm32"))]
    pub fn import_plugin(
        &mut self,
        path: &Path,
        expected_digest: &[u8],
        revision: u64,
    ) -> Result<()> {
        self.catalog_revision(Some(revision))?;
        self.import_package(catalog::read_file(path)?, expected_digest, revision)
    }
    pub fn import_plugin_bytes(
        &mut self,
        bytes: &[u8],
        expected_digest: &[u8],
        revision: u64,
    ) -> Result<()> {
        self.catalog_revision(Some(revision))?;
        let p = Package::decode(bytes)?;
        #[cfg(target_arch = "wasm32")]
        validate_browser_theme(&p)?;
        self.import_package(p, expected_digest, revision)
    }
    fn import_package(&mut self, p: Package, expected_digest: &[u8], revision: u64) -> Result<()> {
        if expected_digest != p.digest() {
            return Err("文件内容已变化，请重新检查插件包。".into());
        }
        if self.builtin_id(&p.manifest().package_id) {
            return Err("禁止外部包覆盖内置工作台插件。".into());
        }
        PreparedPackage::new(
            Package::decode(p.archive()).expect("validated immutable package"),
            Limits::default(),
        )
        .map_err(|e| format!("插件准备失败：{e:?}"))?;
        if let Some(previous) = self
            .manager
            .as_ref()
            .unwrap()
            .selection(&p.manifest().package_id)
            && previous.digest != p.digest()
        {
            let old = self
                .manager
                .as_ref()
                .ok_or("插件目录不可用。")?
                .installed_package(previous.digest)?;
            let old_version = semver::Version::parse(&old.manifest().package_version)?;
            let new_version = semver::Version::parse(&p.manifest().package_version)?;
            if new_version.cmp_precedence(&old_version) != std::cmp::Ordering::Greater {
                return Err("升级必须使用更高版本；同版本不同内容与降级不能覆盖当前选择。".into());
            }
        }
        self.manager
            .as_ref()
            .ok_or("插件目录不可用。")?
            .install_package(p.archive())?;
        let result = self.manager.as_mut().unwrap().select(&p, revision);
        let cleanup = self.maintain_external();
        result?;
        cleanup
    }
    /// Category approval only: no endpoint, path, credential, object grant or enable decision.
    pub fn configure_external_blob_upload(
        &mut self,
        id: &str,
        digest: &[u8],
        revision: u64,
        approved: bool,
    ) -> Result<()> {
        self.catalog_revision(Some(revision))?;
        if self.builtin_id(id) {
            return Err("内置插件需要专用设置入口。".into());
        }
        let manager = self.manager.as_mut().ok_or("插件目录不可用。")?;
        let selection = manager.selection(id).ok_or("插件未选择。")?;
        if digest != selection.digest {
            return Err("插件摘要已变化，请重新确认。".into());
        }
        let exact = selection.digest;
        let result = manager.approve_blob_upload(id, exact, approved, revision);
        let cleanup = self.maintain_external();
        result?;
        cleanup
    }
    /// Independent category ceiling; grants no directory or observation window.
    #[cfg(windows)]
    pub fn configure_external_fs_watch(
        &mut self,
        id: &str,
        digest: &[u8],
        revision: u64,
        approved: bool,
    ) -> Result<()> {
        self.catalog_revision(Some(revision))?;
        if self.builtin_id(id) {
            return Err("内置插件需要专用设置入口。".into());
        }
        let manager = self.manager.as_mut().ok_or("插件目录不可用。")?;
        let selection = manager.selection(id).ok_or("插件未选择。")?;
        if digest != selection.digest {
            return Err("插件摘要已变化，请重新确认。".into());
        }
        let exact = selection.digest;
        let result = manager.approve_fs_watch(id, exact, approved, revision);
        let cleanup = self.maintain_external();
        result?;
        cleanup
    }
    /// Category approval only: no endpoint, path, credential, object grant or enable decision.
    pub fn configure_external_io(
        &mut self,
        id: &str,
        digest: &[u8],
        revision: u64,
        approved: &[String],
    ) -> Result<()> {
        self.catalog_revision(Some(revision))?;
        if self.builtin_id(id) {
            return Err("built-in plugin requires its dedicated settings".into());
        }
        let allowed = io_approval(approved)?;
        let selection = self
            .manager
            .as_ref()
            .unwrap()
            .selection(id)
            .ok_or("plugin is not selected")?;
        if digest != selection.digest {
            return Err("plugin digest changed".into());
        }
        let exact_digest = selection.digest;
        // Manager preflights the verified declaration before revoking. Empty approval
        // can clear a missing package; expansions still require its original bytes.
        let result = self
            .manager
            .as_mut()
            .unwrap()
            .approve_io(id, exact_digest, allowed, revision);
        let cleanup = self.maintain_external();
        result?;
        cleanup
    }
    pub fn configure_external(
        &mut self,
        id: &str,
        digest: &[u8],
        revision: u64,
        approved: &[String],
        enable: bool,
    ) -> Result<()> {
        self.catalog_revision(Some(revision))?;
        if self.builtin_id(id) {
            return Err("内置工作台插件请使用原设置入口。".into());
        }
        let allowed = approval(approved)?;
        let selection = self
            .manager
            .as_ref()
            .unwrap()
            .selection(id)
            .ok_or("插件未选择或已移除。")?;
        if selection.digest != digest {
            return Err("插件摘要已变化，请重新确认。".into());
        }
        let exact_digest = selection.digest;
        if !enable && selection.approved != allowed {
            return Err("停用不能同时修改权限；请保留当前批准。".into());
        }
        if enable {
            let p = self.external_package(id, digest, revision)?;
            if p.channel_declaration().is_some() && !self.channel_route_ready(&p) {
                return Err(CHANNEL_ROUTE_ISSUE.into());
            }
            #[cfg(target_arch = "wasm32")]
            validate_browser_theme(&p)?;
            if !allowed.is_subset(p.capabilities()) {
                return Err("批准权限必须属于当前包声明。".into());
            }
            if p.manifest().dependencies.iter().any(|d| !d.optional) {
                return Err("此插件需要依赖批准，当前界面尚不支持配置依赖。".into());
            }
            PreparedPackage::new(p, Limits::default())
                .map_err(|e| format!("插件准备失败：{e:?}"))?;
        }
        let manager = self.manager.as_mut().unwrap();
        let result = if enable {
            manager
                .approve(id, exact_digest, allowed, revision)
                .and_then(|_| manager.set_enabled(id, exact_digest, true, manager.revision()))
        } else {
            manager.set_enabled(id, exact_digest, false, revision)
        };
        let cleanup = self.maintain_external();
        result?;
        cleanup
    }
    pub fn remove_external(&mut self, id: &str, digest: &[u8], revision: u64) -> Result<()> {
        self.catalog_revision(Some(revision))?;
        if self.builtin_id(id) {
            return Err("内置工作台插件请使用原设置入口。".into());
        }
        let selection = self
            .manager
            .as_ref()
            .unwrap()
            .selection(id)
            .ok_or("插件未选择或已移除。")?;
        if selection.digest != digest {
            return Err("插件摘要已变化，请重新确认。".into());
        }
        let result = self.manager.as_mut().unwrap().remove(id, revision);
        let cleanup = self.maintain_external();
        result?;
        cleanup
    }
    pub(crate) fn maintain_external(&mut self) -> Result<()> {
        self.pool.maintain(
            self.manager.as_ref().ok_or("插件管理不可用。")?,
            &mut self.host,
        )?;
        if self
            .external_ui
            .as_ref()
            .is_some_and(|u| self.pool.root(&u.session).is_err())
            && let Some(mut u) = self.external_ui.take()
        {
            u.ui.close();
            if let Err(error) = self.pool.close(&mut self.host, &u.session) {
                self.external_ui = Some(u);
                return Err(error.into());
            }
            self.remember_external_close(u.id, u.ui.generation());
        }
        self.finish_stopped_session();
        Ok(())
    }
    pub(crate) fn start_external(&mut self, id: &str, digest: &[u8], revision: u64) -> Result<Session> {
        let p = self.external_package(id, digest, revision)?;
        reject_unbound_channel(&p)?;
        if p.manifest().dependencies.iter().any(|d| !d.optional) {
            return Err("此插件需要依赖批准，当前界面尚不支持配置依赖。".into());
        }
        self.maintain_external()?;
        Ok(self.pool.start(
            self.manager.as_mut().unwrap(),
            &mut self.host,
            id,
            &[],
            revision,
        )?)
    }
    #[allow(clippy::too_many_arguments)]
    pub fn run_external_transform(
        &mut self,
        id: &str,
        digest: &[u8],
        revision: u64,
        handler: &str,
        input_type: &str,
        output_type: &str,
        input: &[u8],
    ) -> Result<Vec<u8>> {
        if input.len() > morrow_core::task::MAX_VALUE_BYTES {
            return Err("转换输入超过 64 KiB。".into());
        }
        let invocation = Invocation::new_transform(
            "external-transform",
            Transform {
                handler: handler.into(),
                input_type: input_type.into(),
                output_type: output_type.into(),
                input: input.into(),
            },
        )?;
        let p = self.external_package(id, digest, revision)?;
        p.transform_handler(invocation.transform().unwrap())?;
        let session = self.start_external(id, digest, revision)?;
        let start = self.start;
        let result = self.pool.run_task(
            self.manager.as_ref().unwrap(),
            &mut self.host,
            &session,
            &invocation,
            || now(start),
        );
        let host = &self.host;
        let live = self
            .pool
            .root(&session)
            .is_ok_and(|i| host.connection_phase(i.connection()) == Ok(InstancePhase::Ready));
        let closed = self.pool.close(&mut self.host, &session);
        let report = result?;
        closed?;
        if !live {
            return Err("插件已停止，结果未交付。".into());
        }
        if report.execution.outcome != Ok(0)
            || report.response.is_some()
            || report.execution.host_calls != 0
        {
            return Err(format!("插件转换执行失败：{:?}", report.execution.outcome).into());
        }
        if let Some(failure) = report.failure {
            return Err(format!("插件报告转换失败：{:?} {}", failure.code, failure.message).into());
        }
        Ok(report.output.ok_or("插件未返回转换结果。")?.bytes)
    }
    pub fn external_ui_open(
        &mut self,
        id: &str,
        digest: &[u8],
        revision: u64,
        seed: &str,
    ) -> Result<Reply> {
        self.maintain_external()?;
        if self.external_ui.is_some() {
            return Err("已有外部插件表单，请先关闭。".into());
        }
        self.external_ui_generation = self
            .external_ui_generation
            .checked_add(1)
            .ok_or("界面代次耗尽")?;
        let generation = self.external_ui_generation;
        let view = format!(
            "external-{}",
            self.query_owner
                .iter()
                .map(|b| format!("{b:02x}"))
                .collect::<String>()
        );
        let session = self.start_external(id, digest, revision)?;
        let result = (|| -> Result<(InlineUi, Reply)> {
            let instance = self.pool.root(&session)?;
            let mut ui = InlineUi::new(
                instance.package(),
                &self.host,
                instance.connection(),
                &view,
                generation,
                Duration::from_secs(3),
            )?;
            let reply = ui.open(
                instance.package(),
                &mut self.host,
                instance.connection(),
                seed,
            )?;
            Ok((ui, reply))
        })();
        match result {
            Ok((ui, reply)) => {
                self.external_ui = Some(ExternalUi {
                    ui,
                    session,
                    id: id.into(),
                    digest: digest.try_into()?,
                });
                self.check_external_reply(&reply)?;
                Ok(reply)
            }
            Err(e) => {
                self.pool.close(&mut self.host, &session)?;
                Err(e)
            }
        }
    }
    pub fn external_ui_event(&mut self, id: &str, generation: u64, bytes: &[u8]) -> Result<Reply> {
        self.maintain_external()?;
        let u = self.external_ui.as_mut().ok_or("外部插件表单已关闭。")?;
        if u.id != id || u.ui.generation() != generation {
            return Err("外部插件表单已更换。".into());
        }
        let instance = self.pool.root(&u.session)?;
        if instance.package().package().digest() != u.digest {
            return Err("插件包已更换。".into());
        }
        let reply = u.ui.event(
            instance.package(),
            &mut self.host,
            instance.connection(),
            bytes,
        )?;
        self.check_external_reply(&reply)?;
        Ok(reply)
    }
    fn check_external_reply(&mut self, reply: &Reply) -> Result<()> {
        use morrow_plugin_runtime::{Fault, inline_ui::Failure};
        if matches!(
            reply.failure,
            Some(Failure::Execution(
                Fault::Trap | Fault::Limits | Fault::TaskProtocol
            ))
        ) && let Some(u) = &self.external_ui
            && let Ok(i) = self.pool.root(&u.session)
        {
            i.stop();
        }
        self.maintain_external()?;
        if reply.failure.is_none() {
            let u = self
                .external_ui
                .as_ref()
                .ok_or("插件已停止，表单未交付。")?;
            let i = self.pool.root(&u.session)?;
            if self.host.connection_phase(i.connection()) != Ok(InstancePhase::Ready) {
                return Err("插件已撤权，表单未交付。".into());
            }
        }
        Ok(())
    }
    fn remember_external_close(&mut self, id: String, generation: u64) {
        // Only completed close / confirmed retired roots enter this bounded retry cache.
        if self.external_ui_closed.len() == 64 {
            self.external_ui_closed.pop_front();
        }
        self.external_ui_closed.push_back((id, generation));
    }
    pub fn external_ui_close(&mut self, id: &str, generation: u64) -> Result<()> {
        if self
            .external_ui_closed
            .iter()
            .any(|(closed_id, closed_generation)| {
                closed_id == id && *closed_generation == generation
            })
        {
            return Ok(());
        }
        let u = self.external_ui.as_ref().ok_or("外部插件表单已关闭。")?;
        if u.id != id || u.ui.generation() != generation {
            return Err("外部插件表单已更换。".into());
        }
        let mut u = self.external_ui.take().unwrap();
        u.ui.close();
        if let Err(error) = self.pool.close(&mut self.host, &u.session) {
            self.external_ui = Some(u);
            return Err(error.into());
        }
        self.remember_external_close(u.id, generation);
        Ok(())
    }
}

impl Workbench {
    pub fn inspect_plugin_bytes(&self, bytes: &[u8]) -> Result<PluginCatalogPage> {
        self.local_state()?.inspect_plugin_bytes(bytes)
    }
    pub fn import_plugin_bytes(
        &mut self,
        bytes: &[u8],
        digest: &[u8],
        revision: u64,
    ) -> Result<()> {
        self.local_state_mut()?
            .import_plugin_bytes(bytes, digest, revision)
    }

    pub fn catalog_page(&self, cursor: &str, expected: Option<u64>) -> Result<PluginCatalogPage> {
        self.local_state()?.catalog_page(cursor, expected)
    }
    #[cfg(not(target_arch = "wasm32"))]
    pub fn inspect_plugin(&self, path: &Path) -> Result<PluginCatalogPage> {
        self.local_state()?.inspect_plugin(path)
    }
    #[cfg(not(target_arch = "wasm32"))]
    pub fn import_plugin(
        &mut self,
        path: &Path,
        expected_digest: &[u8],
        revision: u64,
    ) -> Result<()> {
        self.local_state_mut()?
            .import_plugin(path, expected_digest, revision)
    }
    pub fn configure_external_io(
        &mut self,
        id: &str,
        digest: &[u8],
        revision: u64,
        approved: &[String],
    ) -> Result<()> {
        self.local_state_mut()?
            .configure_external_io(id, digest, revision, approved)
    }
    #[cfg(not(target_arch = "wasm32"))]
    pub fn configure_external_blob_upload(
        &mut self,
        id: &str,
        digest: &[u8],
        revision: u64,
        approved: bool,
    ) -> Result<()> {
        self.local_state_mut()?
            .configure_external_blob_upload(id, digest, revision, approved)
    }
    #[cfg(windows)]
    pub fn configure_external_fs_watch(
        &mut self,
        id: &str,
        digest: &[u8],
        revision: u64,
        approved: bool,
    ) -> Result<()> {
        self.local_state_mut()?
            .configure_external_fs_watch(id, digest, revision, approved)
    }
    pub fn configure_external(
        &mut self,
        id: &str,
        digest: &[u8],
        revision: u64,
        approved: &[String],
        enable: bool,
    ) -> Result<()> {
        #[cfg(not(target_arch = "wasm32"))]
        if !enable {
            if let Ok(owner) = self.state.local() {
                owner.external_package(id, digest, revision)?;
            }
            self.channel_tasks
                .fence_catalog_stop(id, digest, revision)?;
        }
        self.local_state_mut()?
            .configure_external(id, digest, revision, approved, enable)?;
        #[cfg(not(target_arch = "wasm32"))]
        self.channel_tasks.clear_catalog_fence(id, digest, revision);
        Ok(())
    }
    pub fn remove_external(&mut self, id: &str, digest: &[u8], revision: u64) -> Result<()> {
        #[cfg(not(target_arch = "wasm32"))]
        {
            if let Ok(owner) = self.state.local() {
                owner.external_package(id, digest, revision)?;
            }
            self.channel_tasks
                .fence_catalog_stop(id, digest, revision)?;
        }
        self.local_state_mut()?
            .remove_external(id, digest, revision)?;
        #[cfg(not(target_arch = "wasm32"))]
        self.channel_tasks.clear_catalog_fence(id, digest, revision);
        Ok(())
    }
    #[allow(clippy::too_many_arguments)]
    pub fn run_external_transform(
        &mut self,
        id: &str,
        digest: &[u8],
        revision: u64,
        handler: &str,
        input_type: &str,
        output_type: &str,
        input: &[u8],
    ) -> Result<Vec<u8>> {
        self.local_state_mut()?.run_external_transform(
            id,
            digest,
            revision,
            handler,
            input_type,
            output_type,
            input,
        )
    }
    pub fn external_ui_open(
        &mut self,
        id: &str,
        digest: &[u8],
        revision: u64,
        seed: &str,
    ) -> Result<Reply> {
        self.local_state_mut()?
            .external_ui_open(id, digest, revision, seed)
    }
    pub fn external_ui_event(&mut self, id: &str, generation: u64, bytes: &[u8]) -> Result<Reply> {
        self.local_state_mut()?
            .external_ui_event(id, generation, bytes)
    }
    pub fn external_ui_close(&mut self, id: &str, generation: u64) -> Result<()> {
        self.local_state_mut()?.external_ui_close(id, generation)
    }
}

#[cfg(test)]
mod channel_route_tests {
    use super::*;
    use morrow_core::{channel, plugin_package::proto::TransformHandler};
    #[test]
    fn channel_metadata_never_looks_like_an_available_workbench_or_browser_route() {
        let module = b"\0asm\x01\0\0\0";
        let mut manifest = Package::manifest_for_transform(
            "channel.route",
            "1.0.0",
            module,
            vec![TransformHandler {
                handler: "theme.describe".into(),
                input_type: "morrow.ui.theme.request.v1".into(),
                output_type: "morrow.ui.theme.v1".into(),
                max_input_bytes: 65,
                max_output_bytes: 64,
            }],
        );
        let ordinary = Package::build(manifest.clone(), module).unwrap();
        assert!(reject_unbound_channel(&ordinary).is_ok());
        manifest.required_features.push(channel::FEATURE.into());
        manifest.channel_declaration = Some(channel::declaration(
            vec!["theme.describe".into()],
            vec![channel::Kind::Events],
        ));
        let channel = Package::build(manifest, module).unwrap();
        assert!(channel.is_ui_theme());
        assert_eq!(
            reject_unbound_channel(&channel).unwrap_err().to_string(),
            CHANNEL_ROUTE_ISSUE
        );
        assert_eq!(
            validate_browser_theme(&channel).unwrap_err().to_string(),
            CHANNEL_ROUTE_ISSUE
        );
    }
}
