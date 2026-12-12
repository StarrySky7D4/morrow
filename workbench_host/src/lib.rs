//! Trusted application host. Guests have ordinary package-bound tasks and exact
//! object grants. UI reads remain available when the package is unavailable.
// The private supervisor runtime shares existing qualification bootstrap code.
extern crate self as morrow_workbench_host;
use morrow_core::{
    content::{Attachment, CardRecord},
    content_change::ContentChange,
    lifecycle::GrantKind,
    plugin_package::Package,
    task::{Invocation, Transform},
};
use morrow_plugin_runtime::{
    Limits,
    instance_pool::{Pool, Session},
    manager::Manager,
};
use morrow_workbench_plugin::{Action, Asset, Idea, Request, Response, codec, persistence};
use std::{collections::BTreeMap, path::Path};
const STUDIO_HANDLER: &str = "studio.command";
const STUDIO_INPUT: &str = "morrow.studio.request.v1";
const STUDIO_OUTPUT: &str = "morrow.studio.response.v1";
mod platform;
pub mod builtin_package;
pub mod builtin_codex_package;
#[cfg(not(target_arch = "wasm32"))]
pub mod builtin_http_forward_package;
#[cfg(target_os = "android")]
mod android;
#[cfg(target_os = "android")]
mod android_http;
#[cfg(not(target_arch = "wasm32"))]
pub mod product_gate;
#[cfg(not(target_arch = "wasm32"))]
pub mod blob_upload_plans;
#[cfg(not(target_arch = "wasm32"))]
mod blob_upload_history;
#[cfg(not(target_arch = "wasm32"))]
pub mod blob_history_delivery;
#[cfg(target_os = "windows")]
pub mod workbench_supervision;
pub mod supervision_record_codec;
pub mod supervision_wire;
pub mod workbench_supervision_capnp {
    include!(concat!(env!("OUT_DIR"), "/workbench_supervision_capnp.rs"));
}
use platform::Instant;
#[cfg(target_arch = "wasm32")]
mod browser;
pub type Result<T> = std::result::Result<T, Box<dyn std::error::Error>>;
pub fn host_protocol_digest() -> [u8; 32] {
    use sha2::{Digest, Sha256};
    static DIGEST: std::sync::OnceLock<[u8; 32]> = std::sync::OnceLock::new();
    *DIGEST.get_or_init(|| {
        Sha256::digest(
            include_str!("../schemas/host.capnp")
                .replace("\r\n", "\n")
                .as_bytes(),
        )
        .into()
    })
}
pub mod capture_provenance;
#[cfg(not(target_arch = "wasm32"))]
pub mod agent_task_discovery_capnp {
    include!(concat!(env!("OUT_DIR"), "/agent_task_discovery_capnp.rs"));
}
#[cfg(not(target_arch = "wasm32"))]
pub mod agent_task_discovery;
pub mod agent_product_control_capnp {
    include!(concat!(env!("OUT_DIR"), "/agent_product_control_capnp.rs"));
}
pub mod agent_product_control;
#[cfg(not(target_arch = "wasm32"))]
mod agent_catalog;
#[cfg(target_os = "windows")]
pub mod agent_tasks;
pub mod captured_cards;
pub mod cards_content;
pub mod cards_edit;
#[cfg(not(target_arch = "wasm32"))]
mod channel_directory_preflight;
#[cfg(not(target_arch = "wasm32"))]
pub mod channel_binding;
#[cfg(not(target_arch = "wasm32"))]
pub mod channel_tasks;
mod command_frame;
pub mod content_api;
mod content_projection;
#[cfg(not(target_arch = "wasm32"))]
pub mod credential_control;
#[cfg(target_os = "windows")]
pub mod oauth_accounts;
#[cfg(windows)]
pub mod oauth_control;
pub mod editor_commit_proof;
pub mod editor_draft;
mod editor_draft_api;
pub mod editor_draft_import_decision;
pub mod editor_draft_staging;
mod editor_draft_staging_api;
pub mod editor_recovery;
#[cfg(not(target_arch = "wasm32"))]
pub mod endpoint_control;
mod evidence;
#[cfg(not(target_arch = "wasm32"))]
pub mod http_tasks;
#[cfg(not(target_arch = "wasm32"))]
pub mod io_tasks;
pub mod legacy_json_preferences;
pub mod plugin_catalog;
mod plugin_content;
mod preferences_evidence;
mod preferences_local;
mod preferences_proposal;
pub mod projection;
pub mod projection_v2;
#[cfg(not(target_arch = "wasm32"))]
pub mod sdk_preflight;
#[cfg(not(target_arch = "wasm32"))]
pub mod sdk_profiles;
pub mod tasks_content;
pub mod tasks_edit;
pub mod tasks_migration;
pub mod versioned_record;
#[allow(clippy::all)]
pub mod content_api_capnp {
    include!(concat!(env!("OUT_DIR"), "/content_api_capnp.rs"));
}
pub mod query_capture;
pub mod query_capture_v2;
pub mod query_plan;
pub mod query_plan_v2;
mod query_source;
#[cfg(not(target_arch = "wasm32"))]
pub mod service_control;
#[cfg(not(target_arch = "wasm32"))]
mod service_protocol;
#[cfg(not(target_arch = "wasm32"))]
pub mod service_tls;
#[cfg(not(target_arch = "wasm32"))]
mod storage;
#[cfg(target_arch = "wasm32")]
#[path = "storage_web.rs"]
mod storage;
#[cfg(not(target_arch = "wasm32"))]
pub mod tls_identity_control;
#[cfg(not(target_arch = "wasm32"))]
pub mod tls_validity;
pub mod transfer;
mod ui_preferences;
pub use ui_preferences::FontPreference;

pub struct Record {
    pub idea: Idea,
    pub revision: u64,
}
pub struct Mutation<'a> {
    pub operation: &'a str,
    pub id: &'a str,
    pub revision: u64,
    pub action: Action,
    pub proposed: Option<Idea>,
    pub text: &'a str,
    pub flag: bool,
}
pub struct Workbench {
    #[cfg(windows)]
    oauth_accounts: oauth_control::Accounts,
    #[cfg(not(target_arch = "wasm32"))]
    upload_plans: blob_upload_plans::Plans,
    #[cfg(not(target_arch = "wasm32"))]
    history_deliveries: blob_history_delivery::Deliveries,
    #[cfg(windows)]
    product_session_wire: agent_product_control::NativeSlot,
    #[cfg(not(target_arch = "wasm32"))]
    channel_tasks: channel_tasks::ChannelTasks,
    #[cfg(not(target_arch = "wasm32"))]
    http_tasks: http_tasks::HttpTasks,
    #[cfg(target_os = "android")]
    android_http: android_http::AndroidHttp,
    #[cfg(not(target_arch = "wasm32"))]
    state: crate::io_tasks::StateSlot,
    #[cfg(target_arch = "wasm32")]
    state: WorkbenchState,
}

/// All authoritative business state moves together; no worker handle lives here.
pub(crate) struct WorkbenchState {
    #[cfg(windows)]
    agent_session_host: Option<std::sync::Arc<morrow_agent_session_exec_v1_r2::authority::SessionExecHost>>,
    #[cfg(windows)]
    agent_session_host_failed: bool,
    #[cfg(not(target_arch = "wasm32"))]
    agent_catalog: Option<agent_catalog::Slot>,
    #[cfg(not(target_arch = "wasm32"))]
    local_channel_owner: Option<channel_binding::OwnerBinding>,
    host: storage::Storage,
    #[cfg(target_os = "android")]
    android_guest: Option<android::AndroidGuest>,
    #[cfg(target_os = "android")]
    android_codex: Option<Package>,
    #[cfg(target_os = "android")]
    android_http_forward: Option<Package>,
    #[cfg(target_os = "android")]
    android_credential_crypt: Option<credential_control::AndroidCredentialCrypt>,
    plugin: Option<Session>,
    pool: Pool,
    manager: Option<Manager>,
    bundle: Option<Package>,
    external_ui: Option<plugin_catalog::ExternalUi>,
    external_ui_generation: u64,
    external_ui_closed: std::collections::VecDeque<(String, u64)>,
    ui: Option<morrow_plugin_runtime::inline_ui::InlineUi>,
    ui_generation: u64,
    plugin_warning: Option<String>,
    start: Instant,
    counter: u64,
    query_owner: [u8; 32],
    undo: BTreeMap<String, (u64, u64)>,
    staged: BTreeMap<(String, String), Attachment>,
    draft_staged: BTreeMap<(String, String, String), editor_draft::DraftStagedAsset>,
    command_frame: command_frame::FrameUpload,
    transfers: transfer::Transfers,
    pub(crate) capture_transfers: transfer::Transfers,
    pub(crate) draft_transfers: transfer::Transfers,
    pub(crate) draft_download_revision: u64,
    pub(crate) draft_reply_owner: Option<(String, String)>,
    pub(crate) draft_reply_sequence: Option<u64>,
    capture_scopes: capture_provenance::CaptureScopes,
}
fn command(action: Action) -> Request {
    Request {
        action,
        current: Idea::default(),
        proposed: Idea::default(),
        text: String::new(),
        flag: false,
        now_ms: 0,
        ideas: vec![],
        section: "概览".into(),
        filter: "全部".into(),
        sort: "最近添加".into(),
    }
}
fn now(start: Instant) -> u64 {
    u64::try_from(start.elapsed().as_millis())
        .unwrap_or(u64::MAX - 1)
        .saturating_add(1)
}
impl WorkbenchState {
    #[cfg(not(target_arch = "wasm32"))]
    pub fn open(path: &Path, package: Option<Package>) -> Result<Self> {
        Self::with_storage(
            storage::Storage::open(path)?,
            path.parent().unwrap_or(Path::new(".")),
            package,
        )
    }
    #[cfg(not(target_arch = "wasm32"))]
    pub fn open_managed(root: &Path, package: Option<Package>) -> Result<Self> {
        Self::with_storage(storage::Storage::open_managed(root)?, root, package)
    }
    #[cfg(not(target_arch = "wasm32"))]
    fn with_storage(
        host: storage::Storage,
        root: &Path,
        mut package: Option<Package>,
    ) -> Result<Self> {
        use morrow_core::plugin_package::{catalog::Catalog, registry::Registry};
        let mut initialize = || -> Result<Manager> {
            let catalog = Catalog::open(&root.join("plugin-manager/packages"))?;
            if let Some(bundle) = &package {
                catalog.install(bundle)?;
            }
            let registry = Registry::open(&root.join("plugin-manager/state"), catalog)?;
            initialize_manager(registry, &mut package)
        };
        let initialized = initialize();
        let mut state = Self::with_manager(host, initialized.map(Some), package)?;
        state.agent_catalog = Some(agent_catalog::Slot::new(root.join("plugin-manager/agent-wrappers")));
        Ok(state)
    }
    fn with_manager(
        mut host: storage::Storage,
        initialized: Result<Option<Manager>>,
        package: Option<Package>,
    ) -> Result<Self> {
        let (mut manager, mut plugin_warning) = match initialized {
            Ok(manager) => (manager, None),
            Err(error) => (
                None,
                Some(format!("插件管理暂不可用，已有内容仍可读取。{error}")),
            ),
        };
        let mut pool = Pool::new(&host, Default::default())?;
        let plugin = match (&mut manager, &package) {
            (Some(manager), Some(bundle))
                if manager
                    .selection(&bundle.manifest().package_id)
                    .is_some_and(|s| s.enabled) =>
            {
                let revision = manager.revision();
                match pool.start(
                    manager,
                    &mut host,
                    &bundle.manifest().package_id,
                    &[],
                    revision,
                ) {
                    Ok(instance) => Some(instance),
                    Err(error) => {
                        plugin_warning = Some(format!("插件暂不可用，已有内容仍可读取。{error}"));
                        None
                    }
                }
            }
            _ => None,
        };
        let mut query_owner = [0; 32];
        platform::random(&mut query_owner)?;
        let mut workbench = Self {
            #[cfg(windows)]
            agent_session_host: None,
            #[cfg(windows)]
            agent_session_host_failed: false,
            #[cfg(not(target_arch = "wasm32"))]
            agent_catalog: None,
            #[cfg(not(target_arch = "wasm32"))]
            local_channel_owner: None,
            host,
            #[cfg(target_os = "android")]
            android_guest: None,
            #[cfg(target_os = "android")]
            android_credential_crypt: None,
            #[cfg(target_os = "android")]
            android_codex: None,
            #[cfg(target_os = "android")]
            android_http_forward: None,
            plugin,
            pool,
            manager,
            bundle: package,
            external_ui: None,
            external_ui_generation: u64::from_le_bytes(query_owner[..8].try_into().unwrap()) >> 1,
            external_ui_closed: Default::default(),
            ui: None,
            ui_generation: 0,
            plugin_warning,
            start: Instant::now(),
            counter: 0,
            query_owner,
            undo: BTreeMap::new(),
            staged: BTreeMap::new(),
            draft_staged: BTreeMap::new(),
            command_frame: command_frame::FrameUpload::default(),
            transfers: transfer::Transfers::default(),
            capture_transfers: transfer::Transfers::default(),
            draft_transfers: transfer::Transfers::draft(),
            draft_download_revision: 0,
            draft_reply_owner: None,
            draft_reply_sequence: None,
            capture_scopes: capture_provenance::CaptureScopes::default(),
        };
        workbench.recover_queries()?;
        workbench.recover_queries_v2()?;
        Ok(workbench)
    }
    #[cfg(not(target_arch = "wasm32"))]
    pub fn backup_snapshot(&self, destination: &Path) -> Result<()> {
        self.host.backup_snapshot(destination)
    }
    #[cfg(not(target_arch = "wasm32"))]
    pub fn backup_key(&self, destination: &Path) -> Result<()> {
        self.host.backup_key(destination)
    }
    pub fn maintenance_warning(&self) -> Option<&str> {
        self.host.warning().or(self.plugin_warning.as_deref())
    }
    pub fn finish(&mut self) -> Result<()> {
        #[cfg(not(target_arch = "wasm32"))]
        if let Some(catalog) = self.agent_catalog.take() {
            // This is a static management owner, never an OS cleanup receipt.
            // Drop revokes live catalog authority before original storage flush.
            drop(catalog);
        }
        self.finish_content_and_flush()
    }
    fn finish_content_and_flush(&mut self) -> Result<()> {
        self.command_frame.clear();
        if let Some(mut external) = self.external_ui.take() {
            external.ui.close();
        }
        if let Some(mut ui) = self.ui.take() {
            ui.close();
        }
        let closed = self.pool.close_all(&mut self.host);
        self.plugin = None;
        #[cfg(target_os = "android")]
        let android_closed = self.android_guest.take()
            .map(|guest| self.host.disconnect(&guest.connection)).transpose();
        self.capture_scopes.clear();
        // Disconnecting instances must not prevent a pending durable audit flush attempt.
        let flushed = self.host.flush_pending();
        closed?;
        #[cfg(target_os = "android")]
        android_closed?;
        flushed
    }
    pub fn writable(&self) -> bool {
        #[cfg(target_os = "android")]
        if let Some(guest) = &self.android_guest {
            return self.host.warning().is_none()
                && self.host.connection_phase(&guest.connection)
                    == Ok(morrow_core::lifecycle::InstancePhase::Ready);
        }
        let host = &self.host;
        self.host.warning().is_none()
            && self.plugin_status().approved
            && self.plugin.as_ref().is_some_and(|session| {
                self.pool.root(session).is_ok_and(|instance| {
                    host.connection_phase(instance.connection())
                        == Ok(morrow_core::lifecycle::InstancePhase::Ready)
                })
            })
    }
    fn finish_stopped_session(&mut self) {
        if self
            .plugin
            .as_ref()
            .is_none_or(|session| self.pool.root(session).is_ok())
        {
            return;
        }
        if let Some(mut ui) = self.ui.take() {
            ui.close();
        }
        self.plugin_warning = Some("插件会话已停止；已有内容仍可读取，请显式重新启用插件。".into());
    }
    fn prepare_write(&mut self) -> Result<()> {
        self.host.prepare_write()?;
        if !self.writable() {
            return Err("工作台当前只读，请检查插件权限和内容库状态。".into());
        }
        Ok(())
    }
    fn grant(&mut self, id: &str, kind: GrantKind) -> Result<()> {
        let time = now(self.start);
        #[cfg(target_os = "android")]
        if let Some(guest) = &mut self.android_guest {
            return Ok(self.host.grant(&mut guest.connection, kind, id, time.saturating_add(5000), time)?);
        }
        self.pool.grant_root(
            &mut self.host,
            self.plugin.as_ref().ok_or("plugin unavailable")?,
            kind,
            id,
            time.saturating_add(5000),
            time,
        )?;
        Ok(())
    }
    fn revoke(&mut self, id: &str, kind: GrantKind) -> Result<()> {
        #[cfg(target_os = "android")]
        if let Some(guest) = &mut self.android_guest {
            return Ok(self.host.revoke(&mut guest.connection, kind, id)?);
        }
        self.pool.revoke_root(
            &mut self.host,
            self.plugin.as_ref().ok_or("plugin unavailable")?,
            kind,
            id,
        )?;
        Ok(())
    }
    #[cfg(test)]
    fn run(&mut self, input: Request) -> Result<Response> {
        Ok(self.run_observed(input, false)?.0)
    }
    fn run_observed(
        &mut self,
        input: Request,
        capture: bool,
    ) -> Result<(Response, Option<morrow_core::task_evidence::Evidence>)> {
        self.counter = self
            .counter
            .checked_add(1)
            .ok_or("task counter exhausted")?;
        let task = Invocation::new_transform(
            &format!("workbench-{}", self.counter),
            Transform {
                handler: "workbench.command".into(),
                input_type: "morrow.workbench.request.v1".into(),
                output_type: "morrow.workbench.response.v1".into(),
                input: codec::encode_request(&input)?,
            },
        )?;
        #[cfg(target_os = "android")]
        if let Some(guest) = &mut self.android_guest {
            let package = self.bundle.as_ref().ok_or("Android workbench package unavailable")?;
            let (bytes, evidence) = guest.run(package, &task, capture)?;
            return Ok((codec::decode_response(&bytes)?, evidence));
        }
        let start = self.start;
        let result = if capture {
            self.pool
                .record_transform(
                    self.manager.as_ref().ok_or("plugin manager unavailable")?,
                    &mut self.host,
                    self.plugin.as_ref().ok_or("plugin unavailable")?,
                    &task,
                )
                .map(|captured| {
                    let (report, evidence) = captured.into_parts();
                    (report, Some(evidence))
                })
        } else {
            self.pool
                .run_task(
                    self.manager.as_ref().ok_or("plugin manager unavailable")?,
                    &mut self.host,
                    self.plugin.as_ref().ok_or("plugin unavailable")?,
                    &task,
                    || now(start),
                )
                .map(|report| (report, None))
        };
        self.finish_stopped_session();
        let (r, evidence) = result?;
        if r.execution.outcome != Ok(0) || r.execution.host_calls != 0 || r.response.is_some() {
            return Err(format!("plugin failed: {:?}", r.execution.outcome).into());
        }
        if let Some(f) = r.failure {
            return Err(f.message.into());
        }
        let out = r.output.ok_or("missing plugin output")?;
        if out.type_id != "morrow.workbench.response.v1" {
            return Err("unexpected plugin result".into());
        }
        Ok((codec::decode_response(&out.bytes)?, evidence))
    }
    fn decode(card: &CardRecord) -> Result<Record> {
        let s = card.summary();
        if s.type_id != "org.morrow.idea" || s.format_version != 1 {
            return Err("unsupported content type".into());
        }
        Ok(Record {
            idea: persistence::decode(&s.id, &s.title, &card.body())?,
            revision: s.revision,
        })
    }
    /// Trusted local UI projection, independent of plugin availability. No mutation.
    pub fn read(&self, id: &str) -> Result<Record> {
        Self::decode(&self.host.store_local().card(id)?.ok_or("card not found")?)
    }
    pub fn page(&self, after: &str, limit: u32) -> Result<(Vec<Record>, String)> {
        let ids = self.host.store_local().card_ids_local(after, limit)?;
        let cursor = ids.last().cloned().unwrap_or_default();
        let mut result = Vec::new();
        for id in ids {
            let card = self
                .host
                .store_local()
                .card(&id)?
                .ok_or("card disappeared")?;
            if card.summary().type_id == "org.morrow.idea" {
                result.push(Self::decode(&card)?);
            }
        }
        Ok((result, cursor))
    }
    fn authorized_read(&mut self, id: &str) -> Result<CardRecord> {
        self.grant(id, GrantKind::ReadContent)?;
        let start = self.start;
        let result = self.with_content_connection(|host, connection| {
            Ok(host.read_content(connection, id, || now(start))?)
        });
        self.revoke(id, GrantKind::ReadContent)?;
        result
    }
    fn with_content_connection<T>(
        &mut self,
        operation: impl FnOnce(&mut storage::Storage, &morrow_core::dispatch::Connection) -> Result<T>,
    ) -> Result<T> {
        #[cfg(target_os = "android")]
        if let Some(guest) = &self.android_guest {
            return operation(&mut self.host, &guest.connection);
        }
        let instance = self.pool.root(self.plugin.as_ref().ok_or("plugin unavailable")?)?;
        operation(&mut self.host, instance.connection())
    }
    /// Called only with a platform-selected stream, never a guest path. A staged
    /// attachment is scoped to the destination card and survives failed commits.
    pub fn import(
        &mut self,
        card: &str,
        name: &str,
        kind: &str,
        reader: &mut impl std::io::Read,
        size: u64,
    ) -> Result<Asset> {
        self.prepare_write()?;
        if !self.writable() {
            return Err("plugin unavailable".into());
        }
        let probe = Idea {
            id: card.into(),
            title: "attachment".into(),
            category: "灵感".into(),
            stage: "待整理".into(),
            assets: vec![Asset {
                id: "pending".into(),
                name: name.into(),
                kind: kind.into(),
                bytes: size,
            }],
            ..Default::default()
        };
        probe.validate()?;
        let clock = platform::unix_millis()?;
        let blob = self
            .host
            .store_local_mut()
            .stage_blob(reader, size, None, clock)?;
        let id = format!("asset-{}", blob.id);
        let item = Attachment {
            id: id.clone(),
            display_name: name.into(),
            media_type: match kind {
                "image" => "image/*",
                "gif" => "image/gif",
                "video" => "video/*",
                "audio" => "audio/*",
                _ => "application/octet-stream",
            }
            .into(),
            byte_length: size,
            sha256: blob.sha256,
        };
        self.staged.insert((card.into(), id.clone()), item);
        Ok(Asset {
            id,
            name: name.into(),
            kind: kind.into(),
            bytes: size,
        })
    }
    pub fn create(&mut self, operation: &str, draft: Idea) -> Result<Record> {
        self.prepare_write()?;
        let id = draft.id.clone();
        let mut req = command(Action::Create);
        req.proposed = draft;
        if let Some(record) = self.retry_observed(operation, &id, &req, None)? {
            return Ok(record);
        }
        let (projection, evidence) = self.project_content(operation, &id, req, None, None)?;
        self.commit_projection(&projection, std::slice::from_ref(&evidence))?;
        self.staged.retain(|(card, _), _| card != &id);
        self.read(&id)
    }
    pub fn apply(&mut self, mutation: Mutation<'_>) -> Result<Record> {
        self.prepare_write()?;
        let Mutation {
            operation,
            id,
            revision,
            action,
            proposed,
            text,
            flag,
        } = mutation;
        if matches!(action, Action::Create | Action::Query) {
            return Err("wrong command route".into());
        }
        let mut intent = command(action);
        intent.proposed = proposed.clone().unwrap_or_default();
        intent.text = text.into();
        intent.flag = flag;
        if let Some(record) = self.retry_observed(operation, id, &intent, Some(revision))? {
            return Ok(record);
        }
        let prior = self.authorized_read(id)?;
        let old = Self::decode(&prior)?;
        if old.revision != revision {
            return Err("revision conflict".into());
        }
        let time = now(self.start);
        if action == Action::Restore
            && !self
                .undo
                .get(id)
                .is_some_and(|&(r, deadline)| r == revision && time < deadline)
        {
            return Err("undo expired".into());
        }
        let mut req = command(action);
        req.current = old.idea;
        if action == Action::Edit {
            req.current.description.clear();
            req.current.hypothesis.clear();
            req.current.conclusion.clear();
        }
        req.proposed = proposed.unwrap_or_default();
        req.text = text.into();
        req.flag = flag;
        req.now_ms = time;
        let undo = if action == Action::Restore {
            self.undo
                .get(id)
                .map(|&(revision, deadline)| projection::Undo { revision, deadline })
        } else {
            None
        };
        let (projection, evidence) =
            self.project_content(operation, id, req, Some(&prior), undo)?;
        let receipt = self.commit_projection(&projection, std::slice::from_ref(&evidence))?;
        if action == Action::Delete {
            self.undo
                .insert(id.into(), (receipt.revision, time.saturating_add(8000)));
        } else {
            self.undo.remove(id);
        }
        self.staged.retain(|(card, _), _| card != id);
        self.read(id)
    }
    pub fn export(
        &self,
        card: &str,
        attachment: &str,
        writer: &mut impl std::io::Write,
    ) -> Result<()> {
        self.export_attachment(card, attachment, writer).map(|_| ())
    }
    fn export_attachment(
        &self,
        card: &str,
        attachment: &str,
        writer: &mut impl std::io::Write,
    ) -> Result<morrow_core::attachment::BlobInfo> {
        Ok(self.host.store_local().export_attachment_local(card, attachment, writer)?)
    }
    pub fn read_preferences(&self) -> Result<Option<Vec<u8>>> {
        let Some(card) = self.host.store_local().card("morrow-studio-preferences")? else {
            return Ok(None);
        };
        if card.summary().type_id != "org.morrow.studio" || card.summary().format_version != 1 {
            return Err("preferences type".into());
        }
        let p = morrow_workbench_plugin::preferences::decode_persistent(&card.body())?;
        Ok(Some(morrow_workbench_plugin::preferences::encode_wire(&p)?))
    }
    pub fn save_preferences(&mut self, operation: &str, input: Vec<u8>) -> Result<Vec<u8>> {
        self.save_preferences_observed(operation, input)
    }
    pub fn capture(&mut self, input: Vec<u8>) -> Result<Vec<u8>> {
        self.transform(
            "capture.convert",
            "morrow.capture.request.v1",
            "morrow.capture.response.v1",
            input,
        )
    }
    /// Non-persistent portable service task, still constrained by the registered
    /// handler, package budget and ordinary guest task ABI.
    pub fn service(&mut self, input: Vec<u8>) -> Result<Vec<u8>> {
        self.transform(STUDIO_HANDLER, STUDIO_INPUT, STUDIO_OUTPUT, input)
    }
    fn transform(
        &mut self,
        handler: &str,
        input_type: &str,
        output_type: &str,
        input: Vec<u8>,
    ) -> Result<Vec<u8>> {
        self.counter = self
            .counter
            .checked_add(1)
            .ok_or("task counter exhausted")?;
        let task = Invocation::new_transform(
            &format!("studio-{}", self.counter),
            Transform {
                handler: handler.into(),
                input_type: input_type.into(),
                output_type: output_type.into(),
                input,
            },
        )?;
        #[cfg(target_os = "android")]
        if let Some(guest) = &mut self.android_guest {
            let package = self.bundle.as_ref().ok_or("Android workbench package unavailable")?;
            return Ok(guest.run(package, &task, false)?.0);
        }
        let start = self.start;
        let result = self.pool.run_task(
            self.manager.as_ref().ok_or("plugin manager unavailable")?,
            &mut self.host,
            self.plugin.as_ref().ok_or("plugin unavailable")?,
            &task,
            || now(start),
        );
        self.finish_stopped_session();
        let result = result?;
        if result.execution.outcome != Ok(0)
            || result.execution.host_calls != 0
            || result.response.is_some()
        {
            return Err(format!("studio plugin failed: {:?}", result.execution.outcome).into());
        }
        if let Some(f) = result.failure {
            return Err(f.message.into());
        }
        let out = result.output.ok_or("missing studio output")?;
        if out.type_id != output_type {
            return Err("unexpected studio result".into());
        }
        Ok(out.bytes)
    }
}
impl Drop for WorkbenchState {
    fn drop(&mut self) {
        if let Some(mut ui) = self.ui.take() {
            ui.close();
        }
        let _ = self.pool.close_all(&mut self.host);
        self.plugin = None;
        #[cfg(target_os = "android")]
        if let Some(guest) = self.android_guest.take() {
            let _ = self.host.disconnect(&guest.connection);
        }
        self.capture_scopes.clear();
    }
}

#[allow(clippy::all)]
pub mod editor_draft_staging_api_capnp {
    include!(concat!(
        env!("OUT_DIR"),
        "/editor_draft_staging_api_capnp.rs"
    ));
}

#[allow(clippy::all)]
pub mod editor_draft_api_capnp {
    include!(concat!(env!("OUT_DIR"), "/editor_draft_api_capnp.rs"));
}

pub mod protocol;
#[allow(clippy::all)]
pub mod host_capnp {
    include!(concat!(env!("OUT_DIR"), "/host_capnp.rs"));
}

/// Trusted desktop control path; never exposed to a plugin guest.
pub fn restore_key(database: &Path, selected: &Path) -> Result<()> {
    #[cfg(target_os = "windows")]
    {
        morrow_audit::recovery::restore_key(database, selected)
            .map_err(storage::session_message)?;
        Ok(())
    }
    #[cfg(not(target_os = "windows"))]
    {
        let _ = (database, selected);
        Err("此平台的内容库密钥保护后端尚未接入。".into())
    }
}

pub fn restore_snapshot(archive: &Path, destination: &Path) -> Result<()> {
    #[cfg(target_os = "windows")]
    {
        morrow_audit::snapshot::restore(archive, destination).map_err(storage::session_message)?;
        Ok(())
    }
    #[cfg(not(target_os = "windows"))]
    {
        let _ = (archive, destination);
        Err("此平台的内容库快照后端尚未接入。".into())
    }
}

/// Trusted startup recovery, serialized with the entire managed host lifetime.
pub fn activate_library(root: &Path, directory: &Path) -> Result<()> {
    #[cfg(target_os = "windows")]
    {
        let mut registry =
            morrow_audit::library::Registry::open(root).map_err(storage::library_message)?;
        registry
            .activate(directory)
            .map_err(storage::library_message)?;
        Ok(())
    }
    #[cfg(not(target_os = "windows"))]
    {
        let _ = (root, directory);
        Err("此平台的活动内容库管理尚未接入。".into())
    }
}
pub fn restore_active_key(root: &Path, selected: &Path) -> Result<()> {
    #[cfg(target_os = "windows")]
    {
        let registry =
            morrow_audit::library::Registry::open(root).map_err(storage::library_message)?;
        registry
            .restore_key(selected)
            .map_err(storage::library_message)?;
        Ok(())
    }
    #[cfg(not(target_os = "windows"))]
    {
        let _ = (root, selected);
        Err("此平台的活动内容库管理尚未接入。".into())
    }
}

fn initialize_manager(
    registry: morrow_core::plugin_package::registry::Registry,
    package: &mut Option<Package>,
) -> Result<Manager> {
    let mut manager = Manager::new(registry, Limits::default());
    if let Some(bundle) = package.as_ref() {
        let id = &bundle.manifest().package_id;
        if let Some(selected) = manager.selection(id)
            && selected.digest != bundle.digest() {
                let installed = manager.installed_package(selected.digest)?;
                let offered_version = semver::Version::parse(&bundle.manifest().package_version)?;
                let installed_version =
                    semver::Version::parse(&installed.manifest().package_version)?;
                if offered_version.cmp_precedence(&installed_version) != std::cmp::Ordering::Greater
                {
                    // A UI-only preview or an older app must not downgrade the
                    // library's immutable selection, discard approvals, or make
                    // every plugin unavailable with RevisionConflict. Reuse only
                    // the exact installed digest; disabled stays disabled.
                    *package = Some(installed);
                    return Ok(manager);
                }
            }
        let first = manager.revision() == 0 && manager.selection(id).is_none();
        manager.select(bundle, manager.revision())?;
        if first {
            // Explicit bundled-install policy for the existing content API only.
            // Later upgrades remain disabled until the user approves the new digest.
            let approved = default_approval()
                .intersection(bundle.capabilities())
                .copied()
                .collect();
            manager.approve(id, bundle.digest(), approved, manager.revision())?;
            manager.set_enabled(id, bundle.digest(), true, manager.revision())?;
        }
    }
    Ok(manager)
}

fn default_approval() -> std::collections::BTreeSet<GrantKind> {
    [
        GrantKind::CreateContent,
        GrantKind::EditContent,
        GrantKind::ReadContent,
    ]
    .into_iter()
    .collect()
}
mod plugin_control;

#[cfg(all(test, target_os = "windows"))]
mod query_archive_tests;

#[cfg(all(test, target_os = "windows"))]
mod http_tasks_tests;

#[cfg(all(test, target_os = "windows"))]
#[path = "../tests/common/mod.rs"]
mod test_common;

impl Workbench {
    #[cfg(not(target_arch = "wasm32"))]
    pub fn backup_snapshot(&self, destination: &Path) -> Result<()> {
        self.local_state()?.backup_snapshot(destination)
    }
    #[cfg(not(target_arch = "wasm32"))]
    pub fn backup_key(&self, destination: &Path) -> Result<()> {
        self.local_state()?.backup_key(destination)
    }
    pub fn writable(&self) -> bool {
        #[cfg(not(target_arch = "wasm32"))]
        if self.state.require_writable().is_err() {
            return false;
        }
        self.local_state().is_ok_and(WorkbenchState::writable)
    }
    #[cfg(test)]
    fn prepare_write(&mut self) -> Result<()> {
        self.local_state_mut()?.prepare_write()
    }
    pub fn read(&self, id: &str) -> Result<Record> {
        self.local_state()?.read(id)
    }
    pub fn page(&self, after: &str, limit: u32) -> Result<(Vec<Record>, String)> {
        self.local_state()?.page(after, limit)
    }
    pub fn import(
        &mut self,
        card: &str,
        name: &str,
        kind: &str,
        reader: &mut impl std::io::Read,
        size: u64,
    ) -> Result<Asset> {
        self.local_state_mut()?
            .import(card, name, kind, reader, size)
    }
    pub fn create(&mut self, operation: &str, draft: Idea) -> Result<Record> {
        self.local_state_mut()?.create(operation, draft)
    }
    pub fn apply(&mut self, mutation: Mutation<'_>) -> Result<Record> {
        self.local_state_mut()?.apply(mutation)
    }
    pub fn export(
        &self,
        card: &str,
        attachment: &str,
        writer: &mut impl std::io::Write,
    ) -> Result<()> {
        self.local_state()?.export(card, attachment, writer)
    }
    /// Stream a committed attachment and return the verified length and digest.
    #[cfg(target_os = "android")]
    pub fn export_android_attachment(
        &self,
        card: &str,
        attachment: &str,
        writer: &mut impl std::io::Write,
    ) -> Result<morrow_core::attachment::BlobInfo> {
        self.local_state()?.export_attachment(card, attachment, writer)
    }
    pub fn read_preferences(&self) -> Result<Option<Vec<u8>>> {
        self.local_state()?.read_preferences()
    }
    pub fn save_preferences(&mut self, operation: &str, input: Vec<u8>) -> Result<Vec<u8>> {
        self.local_state_mut()?.save_preferences(operation, input)
    }
    pub fn capture(&mut self, input: Vec<u8>) -> Result<Vec<u8>> {
        self.local_state_mut()?.capture(input)
    }
    pub fn service(&mut self, input: Vec<u8>) -> Result<Vec<u8>> {
        self.local_state_mut()?.service(input)
    }
}

#[cfg(not(target_arch = "wasm32"))]
impl Workbench {
    pub fn open(path: &Path, package: Option<Package>) -> Result<Self> {
        Ok(Self::from_native_state(WorkbenchState::open(path, package)?))
    }
    pub fn open_managed(root: &Path, package: Option<Package>) -> Result<Self> {
        Ok(Self::from_native_state(WorkbenchState::open_managed(root, package)?))
    }

    /// The Android platform holds the app-private owner lock until this host is dropped.
    #[cfg(target_os = "android")]
    pub fn open_android_preview(
        session: morrow_core::audit::android::AndroidAuditSession,
        package: Option<Package>,
        codex: Option<Package>,
        http_forward: Option<Package>,
        transport: impl FnMut(&[u8], &[u8]) -> Result<Vec<u8>> + Send + 'static,
        credential_crypt: credential_control::AndroidCredentialCrypt,
    ) -> Result<Self> {
        let mut state = WorkbenchState::with_manager(
            storage::Storage::open_android(session),
            Ok(None),
            package,
        )?;
        state.android_credential_crypt = Some(credential_crypt);
        if let Some(package) = &state.bundle {
            let approved = [GrantKind::ReadContent, GrantKind::CreateContent, GrantKind::EditContent].into();
            let connection = state.host.connect_package_approved(package, &approved)?;
            state.android_guest = Some(android::AndroidGuest::new(connection, transport));
            state.android_codex = codex;
            state.android_http_forward = http_forward;
        }
        Ok(Self::from_native_state(state))
    }

    fn from_native_state(state: WorkbenchState) -> Self {
        Self {
            #[cfg(windows)]
            oauth_accounts: Default::default(),
            upload_plans: Default::default(),
            history_deliveries: Default::default(),
            http_tasks: Default::default(),
            #[cfg(target_os = "android")]
            android_http: Default::default(),
            state: io_tasks::StateSlot::new(state),
            channel_tasks: Default::default(),
            #[cfg(windows)]
            product_session_wire: Default::default(),
        }
    }
    pub(crate) fn local_state(&self) -> Result<&WorkbenchState> {
        self.state.local()
    }
    pub(crate) fn local_state_mut(&mut self) -> Result<&mut WorkbenchState> {
        self.state.require_writable()?;
        self.state.local_mut()
    }
    pub fn maintenance_warning(&self) -> Option<&str> {
        self.state.warning().or_else(|| {
            self.state
                .local()
                .ok()
                .and_then(WorkbenchState::maintenance_warning)
        })
    }
    pub fn bind_product_gate(&mut self, gate: crate::product_gate::ProductGate) {
        self.state.product_gate = gate;
    }
    pub fn product_gate(&self) -> crate::product_gate::ProductGate {
        self.state.product_gate.clone()
    }
    /// Complete an idle agent attempt while retaining this original catalog and
    /// session authority. Final owner shutdown must still call `finish`.
    #[cfg(windows)]
    pub fn finish_agent_attempt(
        &mut self,
        resources: &std::sync::Arc<morrow_codex_session_exec_windows_v1::BorrowedNativeResources>,
    ) -> Result<()> {
        self.state.ensure_agent_admission()?;
        if self.state.agent_preparation_debt.is_some() || self.state.agent_contexts.outstanding() {
            return Err(io_tasks::AccessError::RecoveryRequired.into());
        }
        self.finish_channels()?;
        self.state.try_reclaim()?;
        self.state.ensure_agent_admission()?;
        let state = self.state.local_mut()?;
        state.agent_catalog.as_ref().ok_or("original agent catalog absent")?
            .require_healthy_attempt_finish()?;
        if state.agent_session_host_failed || state.agent_session_host.is_none()
            || resources.owner_binding() != state.host.binding() || !resources.is_clean()? {
            return Err("original agent resources unresolved or foreign".into());
        }
        let original = morrow_codex_session_exec_windows_v1::BorrowedNativeResources::for_owner(&state.host)?;
        if !std::sync::Arc::ptr_eq(&original, resources) {
            return Err("original agent registry replaced".into());
        }
        state.finish_content_and_flush()
    }
    pub fn finish(&mut self) -> Result<()> {
        #[cfg(target_os = "android")]
        self.android_http.stop();
        self.state.request_stop();
        #[cfg(windows)]
        self.stop_oauth_account_job();
        self.history_deliveries.finish()?;
        self.upload_plans.finish()?;
        self.finish_channels()?;
        self.state.try_reclaim()?;
        self.state.require_upload_resolution()?;
        #[cfg(windows)]
        self.state.require_watch_resolution()?;
        #[cfg(windows)]
        if self.state.agent_preparation_debt.is_some() || self.state.agent_contexts.outstanding() {
            return Err(io_tasks::AccessError::RecoveryRequired.into());
        }
        self.state.local_mut()?.finish()
    }
}
#[cfg(not(target_arch = "wasm32"))]
impl Drop for Workbench {
    fn drop(&mut self) {
        self.history_deliveries.request_stop();
        self.upload_plans.cancel();
        self.channel_tasks.request_stop();
        self.state.request_stop();
    }
}
#[cfg(not(target_arch = "wasm32"))]
impl morrow_plugin_runtime::io_jobs::HostOwner for WorkbenchState {
    fn runtime(&self) -> &morrow_core::dispatch::HostRuntime {
        &self.host
    }
    fn runtime_mut(&mut self) -> &mut morrow_core::dispatch::HostRuntime {
        &mut self.host
    }
    fn prepare_io(&mut self) -> std::result::Result<(), morrow_plugin_runtime::io_jobs::JobError> {
        morrow_plugin_runtime::io_jobs::HostOwner::prepare_io(&mut self.host)
    }
    fn finish_io(&mut self) -> std::result::Result<(), morrow_plugin_runtime::io_jobs::JobError> {
        self.command_frame.clear();
        // A short IO exit seals storage; it must not close content/editor sessions.
        morrow_plugin_runtime::io_jobs::HostOwner::finish_io(&mut self.host)
    }
}
#[cfg(not(target_arch = "wasm32"))]
impl morrow_plugin_runtime::io_jobs::ManagedHostOwner for WorkbenchState {
    fn manager(&self) -> Option<&Manager> {
        self.manager.as_ref()
    }
    fn with_managed_runtime<T>(
        &mut self,
        action: impl FnOnce(&Manager, &mut morrow_core::dispatch::HostRuntime) -> T,
    ) -> Option<T> {
        let manager = self.manager.as_ref()?;
        Some(action(manager, &mut self.host))
    }
}
#[cfg(not(target_arch = "wasm32"))]
impl morrow_plugin_runtime::io_jobs::CommandOwner for WorkbenchState {
    fn command(
        &mut self,
        input: Vec<u8>,
    ) -> std::result::Result<Vec<u8>, morrow_plugin_runtime::io_jobs::JobError> {
        // The trusted queue transfers ownership. Protect credential-bearing
        // frames during parsing, execution, errors and unwinding here too.
        let input = zeroize::Zeroizing::new(input);
        protocol::respond_state(self, &input)
            .map_err(|_| morrow_plugin_runtime::io_jobs::JobError::Unavailable)
    }
}
