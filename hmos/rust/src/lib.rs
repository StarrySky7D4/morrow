//! HMOS trusted local development adapter. The production Workbench remains
//! gated until the Harmony HUKS/audit/lease backend is qualified.
use morrow_core::{
    content::CardRecord,
    dispatch::HostRuntime,
    lifecycle::GrantKind,
    versioned_content_change::VersionedContentChange,
};
use morrow_workbench_plugin::{cards_v2, query_v2, tasks_v2};
use prost::Message;
use serde::{Deserialize, Serialize};
use std::{
    ffi::{CStr, CString, c_char},
    path::Path,
    sync::Mutex,
};

// Byte-for-byte pure scheduler reference; provenance is pinned in
// ../query-plan-reference.json. It establishes query correspondence only,
// not a production plugin execution, permission, or durable capture.
mod draft_bridge;
mod draft_export;
mod editor_draft_history;
mod attachment_bridge;
#[cfg(any(unix, test))]
mod attachment_docx;
#[cfg(any(unix, test))]
mod attachment_xlsx;
mod codex_attachment;
#[cfg(any(unix, test))]
mod office_package;
mod library_protection;
mod library_catalog;
mod library_appearance;
mod library_appearance_backup;
#[cfg(any(unix, test))]
mod library_backup;
#[cfg(unix)]
mod library_migration;
#[cfg(any(unix, test))]
mod codex_pdf;
pub mod editor_draft;
pub mod editor_draft_staging;
pub mod file_stream;
pub mod clipboard;
pub mod editor_field;
pub mod editor_input;
mod create_todos;
mod card_time;
mod editor_business;
mod editor_intent;
mod editor_handoff;
mod music_bridge;
mod music_windows;
#[cfg(any(unix, test))]
mod music_container;
mod music_metadata;
mod theme_runtime;
mod theme_workspace;
mod builtin_workbench;
mod plugin_card_task;
mod plugin_changes_page;
mod plugin_content_task;
mod plugin_edit_proposal;
mod plugin_endpoints;
mod plugin_credentials;
mod plugin_oauth;
mod plugin_oauth_flow;
mod plugin_oauth_secret;
mod plugin_service;
mod plugin_service_run;
mod plugin_form;
mod plugin_http_task;
mod plugin_file_task;
mod plugin_directory_task;
mod plugin_watch_native;
mod plugin_watch_task;
mod plugin_workspace;
mod pure_transform;
mod http_client;
mod font;
mod workspace;
mod workspace_query;
pub mod markdown;
pub mod query_plan_v2;

const LIMIT: usize = 512 * 1024;
static SESSION: Mutex<Option<Engine>> = Mutex::new(None);
type Result<T> = std::result::Result<T, String>;
fn err(e: impl std::fmt::Display) -> String {
    e.to_string()
}

#[derive(Default, Deserialize)]
#[serde(default, deny_unknown_fields)]
pub struct Request {
    action: String,
    path: String,
    operation: String,
    id: String,
    source: String,
    title: String,
    description: String,
    hypothesis: String,
    conclusion: String,
    todos: String,
    category: String,
    stage: String,
    task_id: String,
    order: Vec<String>,
    text: String,
    section: String,
    filter: String,
    sort: String,
    query_scope: Option<String>,
    flag: bool,
    now_ms: String,
    draft: Option<draft_bridge::Write>,
    fork: Option<draft_bridge::Fork>,
    fork_retirement: Option<draft_bridge::ForkRetirement>,
    draft_id: String,
    generation: String,
    draft_operation: String,
    draft_request_sha256: String,
    draft_history: Option<editor_draft_history::Command>,
    attachment_id: String,
    codex_attachment_offset: Option<u64>,
    import_request: Option<attachment_bridge::ImportWrite>,
    import_decision: Option<editor_draft_staging::decision::Command>,
    editor_save: Option<editor_business::SaveEnvelope>,
    editor_commit: Option<editor_business::InspectEnvelope>,
    editor_recovery: Option<editor_business::recovery::Command>,
    editor_intent: Option<editor_intent::Prepare>,
    editor_intent_issue: Option<editor_intent::Issue>,
    editor_intent_ref: Option<editor_intent::Read>,
    editor_intent_query: Option<editor_intent::Query>,
    editor_intent_close: Option<editor_intent::Close>,
    business_handoff: Option<editor_handoff::Envelope>,
    business_retirement: Option<editor_handoff::Envelope>,
    handoff_recovery: Option<editor_handoff::recovery::Command>,
    music: Option<music_bridge::Command>,
    theme: Option<theme_workspace::ThemeRequest>,
    plugin: Option<plugin_workspace::Request>,
    font: Option<font::Save>,
    workspace: Option<workspace::PageRequest>,
    #[serde(skip)]
    transport_json: String,
}
#[derive(Debug, Serialize)]
pub struct TaskView {
    id: String,
    text: String,
    completion: i32,
}
#[derive(Debug, Serialize)]
pub struct CardView {
    id: String,
    revision: String,
    source: String,
    // Current-card classification is derived only after complete schema and
    // migration-origin validation. Historical receipts keep their exact DTO.
    #[serde(skip_serializing_if = "Option::is_none")]
    content_kind: Option<&'static str>,
    // A migrated idea retains its legacy provenance but now has v2 TaskIds.
    #[serde(skip_serializing_if = "Option::is_none")]
    format_version: Option<u32>,
    #[serde(skip_serializing_if = "Option::is_none")]
    icon: Option<u32>,
    #[serde(skip_serializing_if = "Option::is_none")]
    color: Option<u32>,
    #[serde(skip_serializing_if = "Option::is_none")]
    created_at_unix_ms: Option<card_time::CreationTime>,
    title: String,
    description: String,
    hypothesis: String,
    conclusion: String,
    category: String,
    stage: String,
    favorite: bool,
    deleted: bool,
    deleted_at: String,
    tasks: Vec<TaskView>,
    assets: Vec<attachment_bridge::AssetView>,
}

impl CardView {
    fn from_record(card: &CardRecord) -> Result<Self> {
        let summary = card.summary();
        if summary.type_id != "idea" {
            return Err("UnsupportedCardType".into());
        }
        if summary.format_version != 2 {
            return Err("UnsupportedVersion".into());
        }
        let properties = tasks_v2::decode(&summary.id, &summary.title, &card.body()).map_err(err)?;
        let attachments = card.attachments();
        let assets = properties.assets.iter().map(|asset| {
            let outer = attachments.iter().find(|value| value.id == asset.id).ok_or("AttachmentMetadataMismatch")?;
            if outer.display_name != asset.name || outer.byte_length != asset.bytes {
                return Err("AttachmentMetadataMismatch".into());
            }
            Ok(attachment_bridge::AssetView {
                id: asset.id.clone(), name: asset.name.clone(), kind: asset.kind.clone(),
                byte_length: asset.bytes.to_string(), sha256: hex(&outer.sha256), media_type: outer.media_type.clone(),
            })
        }).collect::<Result<Vec<_>>>()?;
        let bytes = card.encode();
        Ok(Self {
            id: summary.id, revision: summary.revision.to_string(), source: hex(&bytes),
            created_at_unix_ms: card_time::CreationTime::read(&bytes),
            content_kind: Some(if properties.origin.is_some() { "legacy" } else { "v2" }),
            format_version: Some(summary.format_version),
            icon: Some(properties.icon), color: Some(properties.color),
            title: summary.title, description: properties.description, hypothesis: properties.hypothesis,
            conclusion: properties.conclusion, category: properties.category, stage: properties.stage,
            favorite: properties.favorite, deleted: properties.deleted, deleted_at: properties.deleted_at.to_string(),
            assets,
            tasks: properties.tasks.into_iter().map(|task| TaskView {
                id: task.id, text: task.text, completion: task.completion,
            }).collect(),
        })
    }
}
#[derive(Debug, Serialize)]
pub struct Reply {
    ok: bool,
    error: String,
    cards: Vec<CardView>,
    ids: Vec<String>,
    drafts: Vec<draft_bridge::View>,
    markdown: markdown::MarkdownDoc,
    #[serde(skip_serializing_if = "Option::is_none")]
    markdown_image_spans: Option<Vec<markdown::AttachmentImageSpan>>,
    paste_text: String,
    receipt_revision: String,
    profile: &'static str,
    effect: &'static str,
    imports: Vec<attachment_bridge::ImportView>,
    #[serde(skip_serializing_if = "Option::is_none")]
    import_decisions: Option<Vec<editor_draft_staging::decision::View>>,
    #[serde(skip_serializing_if = "Option::is_none")]
    import_decision_next_after: Option<String>,
    #[serde(skip_serializing_if = "Option::is_none")]
    draft_history: Option<editor_draft_history::View>,
    #[serde(skip_serializing_if = "Option::is_none")]
    handoff_recovery: Option<editor_handoff::recovery::View>,
    #[serde(skip_serializing_if = "Option::is_none")]
    editor_commit: Option<editor_business::CommitView>,
    #[serde(skip_serializing_if = "Option::is_none")]
    editor_recovery: Option<editor_business::recovery::View>,
    #[serde(skip_serializing_if = "Option::is_none")]
    editor_intents: Option<Vec<editor_intent::View>>,
    #[serde(skip_serializing_if = "Option::is_none")]
    intent_next_after: Option<String>,
    #[serde(skip_serializing_if = "Option::is_none")]
    music: Option<music_bridge::View>,
    #[serde(skip_serializing_if = "Option::is_none")]
    theme: Option<serde_json::Value>,
    #[serde(skip_serializing_if = "Option::is_none")]
    plugin: Option<serde_json::Value>,
    #[serde(skip_serializing_if = "Option::is_none")]
    font: Option<font::View>,
    #[serde(skip_serializing_if = "Option::is_none")]
    workspace: Option<workspace::Projection>,
    #[serde(skip_serializing_if = "Option::is_none")]
    query: Option<workspace_query::QueryReply>,
    #[serde(skip_serializing_if = "Option::is_none")]
    codex_attachment: Option<codex_attachment::TextPage>,
    #[serde(skip_serializing_if = "Option::is_none")]
    library_protection: Option<LibraryProtectionView>,
    #[serde(skip_serializing_if = "Option::is_none")]
    library_catalog: Option<library_catalog::CatalogView>,
    #[serde(skip_serializing_if = "Option::is_none")]
    library_appearance: Option<library_appearance::Profile>,
    #[serde(skip_serializing_if = "Option::is_none")]
    appearance_snapshot: Option<library_appearance_backup::View>,
    #[cfg(unix)]
    #[serde(skip_serializing_if = "Option::is_none")]
    library_transfer: Option<library_migration::TransferSummary>,
    #[serde(skip_serializing_if = "String::is_empty")]
    library_scope: String,
}
#[derive(Debug, Serialize)]
struct LibraryProtectionView {
    supported: bool,
    state: &'static str,
    pending_events: String,
    restore_pending: bool,
    can_switch_previous: bool,
}
impl Reply {
    fn empty(effect: &'static str) -> Self {
        Self { ok: true, effect, ..Self::failure(String::new()) }
    }
    fn failure(message: String) -> Self {
        Self {
            ok: false,
            error: message,
            cards: vec![],
            ids: vec![],
            drafts: vec![],
            markdown: markdown::MarkdownDoc::default(),
            markdown_image_spans: None,
            paste_text: String::new(),
            receipt_revision: String::new(),
            profile: "development-unsealed",
            effect: "unknown",
            imports: vec![], import_decisions: None, import_decision_next_after: None, draft_history: None,
            handoff_recovery: None, editor_commit: None, editor_recovery: None, editor_intents: None,
            intent_next_after: None, music: None, theme: None, plugin: None, font: None, workspace: None, query: None, codex_attachment: None,
            library_protection: None, library_catalog: None, library_appearance: None, appearance_snapshot: None,
            library_scope: String::new(),
            #[cfg(unix)]
            library_transfer: None,
        }
    }
}

pub struct Engine {
    host: HostRuntime,
    start: std::time::Instant,
    effect: &'static str,
    workspace_mode: bool,
    recovered_workspace_queries: bool,
    catalog: Option<workspace::Catalog>,
    themes: Option<theme_workspace::Session>,
    builtin: builtin_workbench::Session,
    plugins: Option<plugin_workspace::Session>,
    private_directory: std::path::PathBuf,
    audit: Option<library_protection::LibraryAudit>,
    audit_attention: bool,
    library_scope: String,
    owner: library_protection::LibraryOwner,
    root_owner: Option<library_protection::LibraryOwner>,
}
impl Engine {
    fn theme_workspace(&mut self) -> Result<&mut theme_workspace::ThemeWorkspace> {
        self.themes.as_mut().ok_or("ThemeWorkspaceUnavailable")?.get()
    }
    fn plugin_workspace(&mut self) -> Result<&mut plugin_workspace::Workspace> {
        self.plugins.as_mut().ok_or("PluginLibraryUnavailable")?.get()
    }
    fn published_assets(&mut self, request: &Request) -> Result<Option<editor_draft::PublishedAssets>> {
        if request.draft_id.is_empty() {
            if !request.generation.is_empty() || !request.draft_operation.is_empty() { return Err("IncompleteDraftPublication".into()); }
            return Ok(None);
        }
        let committed = matches!(self.host.store_local().lookup_for_card(&request.id, &request.operation).map_err(err)?, morrow_core::transaction::Lookup::Committed(_));
        let selected = if committed {
            self.effect = "committed";
            editor_draft::published_assets_history(&self.host, &request.id, &request.draft_id, draft_bridge::number(&request.generation)?, &request.draft_operation, &unhex(&request.source)?).map_err(err)?
        } else {
            editor_draft::publish_assets(&self.host, &request.id, &request.draft_id, draft_bridge::number(&request.generation)?, &request.draft_operation, &unhex(&request.source)?).map_err(err)?
        };
        let values = &selected.values;
        if values.title.as_ref().is_none_or(|v| v.text != request.title) || values.description.as_ref().is_none_or(|v| v.text != request.description) ||
            values.hypothesis.as_ref().is_none_or(|v| v.text != request.hypothesis) || values.conclusion.as_ref().is_none_or(|v| v.text != request.conclusion) ||
            request.action == "create" && (values.category != request.category || values.stage != request.stage ||
                values.todos.as_ref().is_none_or(|v| v.text != request.todos)) {
            return Err("DraftPublicationValuesMismatch".into());
        }
        Ok(Some(selected))
    }
    fn import_reply(&self, imports: Vec<editor_draft_staging::DraftImportRecord>) -> Reply {
        Reply { imports: imports.into_iter().map(Into::into).collect(), ..Reply::empty(self.effect) }
    }
    pub fn start_plugin_file(&mut self, request: Request, source: std::fs::File) -> Result<Reply> {
        self.effect = "not_committed";
        font::reject_other_envelope(&request)?;
        music_bridge::reject_other_envelope(&request)?;
        editor_business::reject_other_envelope(&request)?;
        editor_intent::reject_other_envelope(&request)?;
        editor_handoff::reject_other_envelope(&request)?;
        if !plugin_workspace::is_selected_source_start(&request.action) || request.theme.is_some() {
            return Err("PluginFileRequestInvalid".into());
        }
        let plugin = request.plugin.ok_or("PluginRequestRequired")?;
        let workspace = self.plugin_workspace()?;
        let value = match request.action.as_str() {
            plugin_directory_task::START => workspace.start_directory(plugin, source)?,
            plugin_watch_task::START => workspace.start_watch(plugin, source)?,
            _ => workspace.start_file(plugin, source)?,
        };
        self.effect = "committed";
        Ok(Reply { plugin: Some(value), ..Reply::empty(self.effect) })
    }
    pub fn import_from(&mut self, request: Request, reader: &mut impl std::io::Read) -> Result<Reply> {
        self.effect = "not_committed";
        font::reject_other_envelope(&request)?;
        music_bridge::reject_other_envelope(&request)?;
        editor_business::reject_other_envelope(&request)?;
        editor_intent::reject_other_envelope(&request)?;
        editor_handoff::reject_other_envelope(&request)?;
        if plugin_service_run::is_tls_file(&request.action) {
            if request.theme.is_some() { return Err("UnexpectedThemeRequest".into()); }
            let value = self.plugin_workspace()?.service_tls(
                &request.action, request.plugin.ok_or("PluginRequestRequired")?, reader,
            )?;
            return Ok(Reply { plugin: Some(value), ..Reply::empty(self.effect) });
        }
        if plugin_workspace::is_package_action(&request.action) {
            if request.theme.is_some() { return Err("UnexpectedThemeRequest".into()); }
            let value = self.plugin_workspace()?.import(&request.action, request.plugin.ok_or("PluginRequestRequired")?, reader)?;
            if request.action == "plugin_import" { self.effect = "committed"; }
            return Ok(Reply { plugin: Some(value), ..Reply::empty(self.effect) });
        }
        if request.plugin.is_some() { return Err("UnexpectedPluginRequest".into()); }
        if matches!(request.action.as_str(), "theme_inspect" | "theme_import") {
            let value = self.theme_workspace()?.import(&request.action, request.theme.ok_or("ThemeRequestRequired")?, reader)?;
            if request.action == "theme_import" { self.effect = "committed"; }
            return Ok(Reply { theme: Some(value), ..Reply::empty(self.effect) });
        }
        if request.theme.is_some() { return Err("UnexpectedThemeRequest".into()); }
        if request.action == "music_import" {
            let music_bridge::Command::ImportFile { request } = music_bridge::take_command(request)? else { return Err("MusicImportCommand".into()); };
            return music_bridge::import_from(self, &request, reader);
        }
        if request.action != "import_file" { return Err("UnsupportedFileAction".into()); }
        let start = self.start;
        let clock = || u64::try_from(start.elapsed().as_millis()).unwrap_or(u64::MAX - 1).saturating_add(1);
        let record = editor_draft_staging::import_durable(&mut self.host, &request.import_request.ok_or("ImportRequestRequired")?.request()?, reader, clock, unix_millis()?, &mut self.effect).map_err(err)?;
        Ok(self.import_reply(vec![record]))
    }
    pub fn export_to(&mut self, request: Request, writer: &mut impl std::io::Write) -> Result<file_stream::FileMetadata> {
        self.effect = "not_committed";
        if request.theme.is_some() { return Err("UnexpectedThemeRequest".into()); }
        if request.plugin.is_some() { return Err("UnexpectedPluginRequest".into()); }
        font::reject_other_envelope(&request)?;
        music_bridge::reject_other_envelope(&request)?;
        editor_business::reject_other_envelope(&request)?;
        editor_intent::reject_other_envelope(&request)?;
        editor_handoff::reject_other_envelope(&request)?;
        if request.action == "music_export" {
            let command = music_bridge::take_command(request)?;
            return music_bridge::export_to(self, &command, writer);
        }
        if request.id.starts_with("morrow-host-") { return Err("HostOwnedIdentity".into()); }
        if request.action == "draft_history_export" { return editor_draft_history::export_to(&self.host, request, writer); }
        if request.draft_history.is_some() { return Err("UnexpectedDraftHistory".into()); }
        let info = match request.action.as_str() {
            "import_export" => editor_draft_staging::export_verified(&self.host, &request.id, &request.draft_id, draft_bridge::number(&request.generation)?, &request.operation, writer).map_err(err)?,
            "draft_asset_export" => editor_draft::export_asset_verified(&self.host, &request.id, &request.draft_id, draft_bridge::number(&request.generation)?, &request.attachment_id, writer).map_err(err)?,
            "draft_archive_export" => return draft_export::export_to(&self.host, &request, writer),
            "attachment_export" => return self.export_card_attachment(&request, writer),
            _ => return Err("UnsupportedFileAction".into()),
        };
        Ok(file_stream::FileMetadata::new(info.byte_length, &info.sha256))
    }
    fn export_card_attachment(&mut self, request: &Request, writer: &mut impl std::io::Write) -> Result<file_stream::FileMetadata> {
        use sha2::{Digest, Sha256};
        let card = self.host.store_local().card(&request.id).map_err(err)?.ok_or("NotFound")?;
        // Full source and revision remain bound for the entire serialized read.
        if card.encode() != unhex(&request.source)? || card.summary().revision != draft_bridge::number(&request.generation)? { return Err("RevisionConflict".into()); }
        let asset = card.attachments().into_iter().find(|a| a.id == request.attachment_id).ok_or("NotFound")?;
        let start = self.start;
        let clock = || u64::try_from(start.elapsed().as_millis()).unwrap_or(u64::MAX - 1).saturating_add(1);
        let mut connection = self.host.connect().map_err(err)?;
        let result = (|| -> Result<file_stream::FileMetadata> {
            let now = clock();
            self.host.grant_attachment(&mut connection, &request.id, &request.attachment_id, now.saturating_add(300_000), now).map_err(err)?;
            let mut offset = 0_u64;
            let mut hash = Sha256::new();
            loop {
                let command = morrow_core::runtime::Command::ReadAttachment(morrow_core::runtime::ReadAttachment { request_id: format!("hmos-attachment-read-{offset}"), card_id: request.id.clone(), attachment_id: request.attachment_id.clone(), expected_revision: card.summary().revision, offset, length: 32768 });
                let response = self.host.dispatch(&connection, &command.encode().map_err(err)?, clock).map_err(err)?;
                let chunk = match morrow_core::response::Response::decode(&response).map_err(err)?.outcome {
                    morrow_core::response::Outcome::AttachmentChunk(chunk) => chunk,
                    _ => return Err("AttachmentReadFailed".into()),
                };
                if chunk.offset != offset || chunk.total_length != asset.byte_length || chunk.content_sha256 != asset.sha256 { return Err("AttachmentIntegrity".into()); }
                writer.write_all(&chunk.bytes).map_err(err)?; hash.update(&chunk.bytes);
                offset = offset.checked_add(chunk.bytes.len() as u64).ok_or("AttachmentIntegrity")?;
                if offset == asset.byte_length { break; }
                if chunk.bytes.is_empty() || offset > asset.byte_length { return Err("AttachmentIntegrity".into()); }
            }
            writer.flush().map_err(err)?;
            if hash.finalize().as_slice() != asset.sha256 { return Err("AttachmentIntegrity".into()); }
            Ok(file_stream::FileMetadata::new(asset.byte_length, &asset.sha256))
        })();
        let disconnected = self.host.disconnect(&connection).map_err(err);
        result.and_then(|metadata| disconnected.map(|_| metadata))
    }
    pub fn open(path: &Path) -> Result<Self> {
        let root = library_protection::LibraryOwner::acquire(path)?;
        let (selected, scope) = library_catalog::Selection::read(&root)?.selected(&root)?;
        if selected == root.path() {
            Self::open_owned(root, None, scope)
        } else {
            let owner = library_protection::LibraryOwner::acquire(&selected)?;
            Self::open_owned(owner, Some(root), scope)
        }
    }
    fn open_owned(owner: library_protection::LibraryOwner, root_owner: Option<library_protection::LibraryOwner>, scope: String) -> Result<Self> {
        let (store, audit) = owner.open()?;
        let root_path = root_owner.as_ref().unwrap_or(&owner).path();
        let data_path = if scope.is_empty() { root_path } else { owner.path() };
        let mut engine = Self {
            host: HostRuntime::new(store).map_err(err)?,
            start: std::time::Instant::now(),
            effect: "not_committed",
            workspace_mode: false,
            recovered_workspace_queries: false,
            catalog: None,
            themes: Some(theme_workspace::Session::new(root_path.with_file_name("hmos-themes"))),
            builtin: builtin_workbench::Session::new(data_path.with_file_name("hmos-builtin-workbench")),
            plugins: Some(plugin_workspace::Session::new(data_path.with_file_name("hmos-plugins"))),
            private_directory: data_path.parent().filter(|parent| !parent.as_os_str().is_empty())
                .unwrap_or_else(|| Path::new(".")).to_owned(),
            audit, audit_attention: false, library_scope: scope, owner, root_owner,
        };
        engine.maintain_audit(4);
        Ok(engine)
    }
    #[cfg(test)]
    fn open_additional_connection_for_test(&self) -> Result<Self> {
        Self::open_owned(self.owner.duplicate_for_test(),
            self.root_owner.as_ref().map(library_protection::LibraryOwner::duplicate_for_test), self.library_scope.clone())
    }
    fn root_owner(&self) -> &library_protection::LibraryOwner {
        self.root_owner.as_ref().unwrap_or(&self.owner)
    }
    fn profile(&self) -> &'static str {
        if self.audit.is_some() { "development-audited" } else { "development-unsealed" }
    }
    fn maintain_audit(&mut self, max_batches: u32) {
        if let Some(audit) = &self.audit {
            self.audit_attention = audit.flush(self.host.store_local_mut(), max_batches).is_err();
        }
    }
    fn maintain_after_command(&mut self) {
        if self.effect != "not_committed" { self.maintain_audit(1); }
    }
    // Call only after determining that the operation is new. Existing receipts
    // and independent host data (drafts, preferences) remain accessible.
    fn ensure_workbench_writable(&mut self) -> Result<()> {
        self.builtin.ensure_writable()?;
        if self.audit_attention {
            self.maintain_audit(4);
            if self.audit_attention { return Err("LibraryAuditAttention".into()); }
        }
        Ok(())
    }
    fn protection_view(&self) -> Result<Reply> {
        let (pending, _) = self.host.store_local().pending_usage().map_err(err)?;
        let state = if self.audit_attention { "attention" }
            else if self.audit.is_some() { "active" }
            else if self.owner.verify_staged(self.host.store_local())? { "restart_required" }
            else { "legacy" };
        let (restore_pending, can_switch_previous) =
            library_catalog::Selection::read(self.root_owner())?.status(self.root_owner(), self.owner.path())?;
        Ok(Reply { library_protection: Some(LibraryProtectionView {
            supported: library_protection::supports_protection(), state, pending_events: pending.to_string(),
            restore_pending, can_switch_previous,
        }), ..Reply::empty(self.effect) })
    }
    fn ids(&self) -> Result<Vec<String>> {
        let mut ids = Vec::new();
        let mut after = String::new();
        loop {
            let page = self
                .host
                .store_local()
                .card_ids_local(&after, 64)
                .map_err(err)?;
            if page.is_empty() {
                break;
            }
            after = page.last().unwrap().clone();
            for id in page {
                let card = self
                    .host
                    .store_local()
                    .card(&id)
                    .map_err(err)?
                    .ok_or("NotFound")?;
                if !workspace::skip_in_idea_workspace(&card)? {
                    ids.push(id);
                }
            }
            if ids.len() > self.card_limit() {
                return Err("DevelopmentCardLimit".into());
            }
        }
        Ok(ids)
    }
    fn read_card(&self, id: &str) -> Result<CardView> {
        let card = self.host.store_local().card(id).map_err(err)?.ok_or("NotFound")?;
        CardView::from_record(&card)
    }

    fn cards(&self) -> Result<Vec<CardView>> {
        self.ids()?.iter().map(|id| self.read_card(id)).collect()
    }

    fn query(&self, r: &Request) -> Result<Vec<String>> {
        let conditions = workspace_query::conditions(r);
        query_v2::validate_request(&query_v2::Request::Filter {
            conditions: conditions.clone(),
            candidates: vec![],
        }).map_err(err)?;
        let mut source = workspace::Source::open(
            self.host.store_local(),
            self.card_limit(),
            self.workspace_mode,
        )?;
        let ids = query_plan_v2::execute(&conditions, &mut source)?;
        source.finish()?;
        Ok(ids)
    }
    pub fn execute(&mut self, r: Request) -> Result<Reply> {
        self.execute_with_changes_control(r, &plugin_changes_page::RunControl::default())
    }
    fn execute_with_changes_control(&mut self, r: Request, control: &plugin_changes_page::RunControl) -> Result<Reply> {
        let result = self.execute_request(r, control);
        self.maintain_after_command();
        result.map(|mut reply| { reply.profile = self.profile(); reply })
    }
    fn execute_request(&mut self, r: Request, changes_control: &plugin_changes_page::RunControl) -> Result<Reply> {
        self.effect = "not_committed";
        if r.query_scope.is_some() && r.action != "workspace_query" {
            return Err("UnexpectedWorkspaceQueryScope".into());
        }
        if r.codex_attachment_offset.is_some() && r.action != "codex_attachment_text" {
            return Err("UnexpectedCodexAttachmentOffset".into());
        }
        font::reject_other_envelope(&r)?;
        music_bridge::reject_other_envelope(&r)?;
        editor_business::reject_other_envelope(&r)?;
        editor_intent::reject_other_envelope(&r)?;
        editor_handoff::reject_other_envelope(&r)?;
        if matches!(r.action.as_str(), "library_appearance_read" | "library_windows_appearance") {
            return Ok(Reply {
                library_appearance: library_appearance::read(self.host.store_local())?,
                appearance_snapshot: library_appearance_backup::read(self.host.store_local(), &self.library_scope)?,
                library_scope: self.library_scope.clone(),
                ..Reply::empty(self.effect)
            });
        }
        if matches!(r.action.as_str(), "library_protection_status" | "library_protection_stage" | "library_switch_previous") {
            if r.plugin.is_some() || r.theme.is_some() || r.workspace.is_some() { return Err("LibraryProtectionRequestInvalid".into()); }
            if r.action == "library_switch_previous" {
                if !r.flag { return Err("LibraryProtectionRequestInvalid".into()); }
                let mut selection = library_catalog::Selection::read(self.root_owner())?;
                if let Err(error) = selection.choose_previous(self.root_owner(), self.owner.path()) {
                    if error == "LibrarySelectionWriteUnknown" { self.effect = "unknown"; }
                    return Err(error);
                }
                self.effect = "committed";
            } else if r.action == "library_protection_stage" {
                if !r.flag || self.audit.is_some() { return Err("LibraryProtectionRequestInvalid".into()); }
                if let Err(error) = self.owner.stage(self.host.store_local()) {
                    if error == "LibraryProtectionWriteUnknown" { self.effect = "unknown"; }
                    return Err(error);
                }
                self.effect = "committed";
            } else { self.maintain_audit(4); }
            return self.protection_view();
        }
        if builtin_workbench::is_action(&r.action) {
            if r.theme.is_some() || r.workspace.is_some() || !editor_business::route_is_empty(&r) {
                return Err("BuiltinPluginOuterFields".into());
            }
            let request = r.plugin.ok_or("PluginRequestRequired")?;
            if self.audit_attention { self.maintain_audit(4); }
            let value = self.builtin.execute(
                &mut self.host, &r.action, request, &mut self.effect, self.audit_attention,
            )?;
            return Ok(Reply { plugin: Some(value), ..Reply::empty(self.effect) });
        }
        if plugin_workspace::is_package_action(&r.action) || plugin_workspace::is_selected_source_start(&r.action)
            || plugin_service_run::is_tls_file(&r.action)
        {
            return Err("PluginFileDescriptorRequired".into());
        }
        if r.action.starts_with("plugin_") {
            if r.theme.is_some() { return Err("UnexpectedThemeRequest".into()); }
            let workspace = self.plugins.as_mut().ok_or("PluginLibraryUnavailable")?.get()?;
            let request = r.plugin.ok_or("PluginRequestRequired")?;
            let value = if r.action.starts_with("plugin_card_") {
                workspace.card_task(&mut self.host, &r.action, request, self.start, &mut self.effect)?
            } else if r.action.starts_with("plugin_content_") {
                workspace.content_task(&mut self.host, &r.action, request, self.start, &mut self.effect)?
            } else if r.action.starts_with("plugin_credential_") {
                workspace.credential(&mut self.host, &r.action, request, &mut self.effect)?
            } else if r.action.starts_with("plugin_oauth_") {
                workspace.oauth(&mut self.host, &r.action, request, &mut self.effect)?
            } else if r.action.starts_with("plugin_service_run_") {
                workspace.service_run(&mut self.host, &r.action, request, &mut self.effect)?
            } else if r.action.starts_with("plugin_service_") {
                workspace.service_admin(&mut self.host, &r.action, request, &mut self.effect)?
            } else if r.action.starts_with("plugin_endpoint_") {
                workspace.endpoint(&mut self.host, &r.action, request, &mut self.effect)?
            } else if r.action.starts_with("plugin_http_") {
                workspace.http(&mut self.host, &r.action, request, &mut self.effect)?
            } else if r.action.starts_with("plugin_file_") {
                workspace.file_control(&r.action, request)?
            } else if r.action.starts_with("plugin_directory_") {
                workspace.directory_control(&r.action, request)?
            } else if r.action == plugin_changes_page::RUN {
                workspace.run_changes_page(&mut self.host, request, &mut self.effect, changes_control)?
            } else if r.action == plugin_changes_page::WAIT_CLAIM {
                workspace.claim_changes_wait(&mut self.host, request, &mut self.effect, changes_control)?
            } else if r.action.starts_with("plugin_watch_") && r.action != "plugin_watch_approve" {
                workspace.watch_control(&r.action, request)?
            } else {
                workspace.execute(&mut self.host, &r.action, request)?
            };
            if matches!(r.action.as_str(), "plugin_enable" | "plugin_remove" | "plugin_dependency_bind" |
                "plugin_dependency_unbind" | "plugin_io_approve" | "plugin_watch_approve") {
                self.effect = "committed";
            }
            return Ok(Reply { plugin: Some(value), ..Reply::empty(self.effect) });
        }
        if r.plugin.is_some() { return Err("UnexpectedPluginRequest".into()); }
        if matches!(r.action.as_str(), "theme_inspect" | "theme_import") { return Err("ThemeFileDescriptorRequired".into()); }
        if r.action.starts_with("theme_") {
            let value = self.theme_workspace()?.execute(&r.action, r.theme.ok_or("ThemeRequestRequired")?)?;
            if matches!(r.action.as_str(), "theme_activate" | "theme_deactivate" | "theme_override" | "theme_remove") {
                self.effect = "committed";
            }
            return Ok(Reply { theme: Some(value), ..Reply::empty(self.effect) });
        }
        if r.theme.is_some() { return Err("UnexpectedThemeRequest".into()); }
        if matches!(r.action.as_str(), "workspace_page" | "workspace_cancel") {
            return self.workspace_request(r.action == "workspace_cancel", r.workspace.ok_or("WorkspacePageRequired")?);
        }
        if r.workspace.is_some() {
            return Err("UnexpectedWorkspacePage".into());
        }
        if r.action == "workspace_card" {
            if !self.workspace_mode || r.id.starts_with("morrow-host-") {
                return Err("WorkspaceCardUnavailable".into());
            }
            return Ok(Reply {
                cards: vec![self.read_card(&r.id)?],
                workspace: Some(workspace::Projection::Delta),
                ..Reply::empty(self.effect)
            });
        }
        if matches!(r.action.as_str(), "font_read" | "font_save") { return font::execute(self, r); }
        if r.action == "music" { return music_bridge::execute(self, music_bridge::take_command(r)?); }
        if matches!(r.action.as_str(), "music_import" | "music_export") { return Err("MusicFileDescriptorRequired".into()); }
        if matches!(r.action.as_str(), "draft_continue_business" | "draft_continue_business_retire") { return editor_handoff::execute(self, r); }
        if r.action == "draft_handoff_recovery" { return editor_handoff::recovery::execute(self, r); }
        if r.action == "editor_save_recovery" { return editor_business::recovery::execute(self, r); }
        if r.action.starts_with("editor_intent_") { return editor_intent::execute(self, r); }
        if r.action == "editor_save" || r.action == "editor_commit_inspect" { return editor_business::execute(self, r); }
        if r.id.starts_with("morrow-host-") { return Err("HostOwnedIdentity".into()); }
        if r.action == "codex_attachment_text" { return codex_attachment::execute(self, &r); }
        editor_intent::reject_legacy_business(self, &r)?;
        if r.action.starts_with("draft_history_") { return editor_draft_history::execute(self, r); }
        if r.draft_history.is_some() { return Err("UnexpectedDraftHistory".into()); }
        if r.action.starts_with("import_decision_") { return editor_draft_staging::decision::execute(self, r); }
        if r.import_decision.is_some() { return Err("UnexpectedImportDecision".into()); }
        if r.action.starts_with("import_") {
            let start = self.start;
            let clock = || u64::try_from(start.elapsed().as_millis()).unwrap_or(u64::MAX - 1).saturating_add(1);
            let imports = match r.action.as_str() {
                "import_list" => editor_draft_staging::list(&self.host, &r.id, &r.draft_id).map_err(err)?,
                "import_inspect" => editor_draft_staging::inspect(&self.host, &r.id, &r.draft_id, &r.operation).map_err(err)?.into_iter().collect(),
                "import_begin" => vec![editor_draft_staging::begin(&mut self.host, &r.import_request.ok_or("ImportRequestRequired")?.request()?, clock, unix_millis()?, &mut self.effect).map_err(err)?],
                "import_abandon" => vec![editor_draft_staging::abandon(&mut self.host, &r.id, &r.draft_id, draft_bridge::number(&r.generation)?, &r.import_request.ok_or("ImportRequestRequired")?.operation_id, &r.operation, clock, unix_millis()?, &mut self.effect).map_err(err)?],
                "import_reconcile" => {
                    editor_draft_staging::reconcile(&mut self.host, &r.id, &r.draft_id, clock, unix_millis()?, &mut self.effect).map_err(err)?;
                    editor_draft_staging::list(&self.host, &r.id, &r.draft_id).map_err(err)?
                }
                _ => return Err("FileDescriptorRequired".into()),
            };
            return Ok(self.import_reply(imports));
        }
        if r.action == "markdown_image_spans" {
            return Ok(Reply {
                markdown_image_spans: Some(markdown::attachment_image_spans(&r.text)?),
                ..Reply::empty(self.effect)
            });
        }
        if matches!(r.action.as_str(), "markdown" | "codex_reply_markdown" | "paste_plain") {
            // Inert, bounded projection only. No Store lookup, host grant,
            // transaction, URL launch or filesystem access is involved.
            let (markdown, paste_text) = match r.action.as_str() {
                "markdown" => (markdown::project(&r.text)?, String::new()),
                "codex_reply_markdown" => (markdown::project_codex_reply(&r.text)?, String::new()),
                _ => (
                    markdown::MarkdownDoc::default(),
                    markdown::paste_plain(&r.text, &r.section)?,
                ),
            };
            return Ok(Reply {
                markdown,
                paste_text,
                ..Reply::empty(self.effect)
            });
        }
        if r.action == "query" {
            // Trusted-local development read only. This neither grants guest
            // access nor records a production query/task/audit observation.
            return Ok(Reply {
                ids: self.query(&r)?,
                ..Reply::empty(self.effect)
            });
        }
        if r.action == "workspace_query" {
            return Ok(self.workspace_query(r));
        }
        if r.action.starts_with("draft_") {
            let history_read = r.action == "draft_read_history";
            let start = self.start;
            let clock = || {
                u64::try_from(start.elapsed().as_millis())
                    .unwrap_or(u64::MAX - 1)
                    .saturating_add(1)
            };
            let drafts = match r.action.as_str() {
                "draft_list" => editor_draft::list(&self.host).map_err(err)?,
                "draft_read" => editor_draft::read(&self.host, &r.id, &r.draft_id)
                    .map_err(err)?
                    .into_iter()
                    .collect(),
                "draft_inspect_write" => {
                    let mut outer = r;
                    let draft = outer.draft.take().ok_or("DraftRequestRequired")?;
                    if !editor_business::route_is_empty(&outer) {
                        return Err("DraftInspectionOuterFields".into());
                    }
                    // Request defaults erase the distinction between an omitted field
                    // and e.g. an extra empty id or null envelope on the wire.
                    if !outer.transport_json.is_empty() {
                        let keys: std::collections::BTreeMap<String, serde::de::IgnoredAny> =
                            serde_json::from_str(&outer.transport_json).map_err(|_| "DraftInspectionOuterFields")?;
                        if keys.len() != 2 || !keys.contains_key("action") || !keys.contains_key("draft") {
                            return Err("DraftInspectionOuterFields".into());
                        }
                    }
                    editor_draft::inspect_write(&self.host, &draft.request()?)?.into_iter().collect()
                }
                "draft_read_history" => {
                    let mut request = r;
                    let card = std::mem::take(&mut request.id);
                    let draft = std::mem::take(&mut request.draft_id);
                    let operation = std::mem::take(&mut request.draft_operation);
                    let generation = draft_bridge::number(&std::mem::take(&mut request.generation))?;
                    if generation == 0 || !editor_business::route_is_empty(&request) {
                        return Err("DraftHistoryOuterFields".into());
                    }
                    editor_draft::identity(&card, &draft, &operation)?;
                    let record = editor_draft::read_history(&self.host, &card, &draft, &operation)?;
                    if record.slot.generation != generation {
                        return Err("DraftHistoryGenerationMismatch".into());
                    }
                    vec![record]
                }
                "draft_save" => {
                    let request = r.draft.ok_or("DraftRequestRequired")?.request()?;
                    vec![
                        editor_draft::save_with_effect_at(
                            &mut self.host,
                            &request,
                            clock,
                            unix_millis()?,
                            &mut self.effect,
                        )
                        .map_err(err)?,
                    ]
                }
                "draft_discard" => {
                    let generation = draft_bridge::number(&r.generation)?;
                    vec![
                        editor_draft::discard_with_effect_at(
                            &mut self.host,
                            &r.id,
                            &r.draft_id,
                            generation,
                            &r.operation,
                            clock,
                            unix_millis()?,
                            &mut self.effect,
                        )
                        .map_err(err)?,
                    ]
                }
                "draft_fork" => {
                    let (request, link) = r.fork.ok_or("DraftForkRequestRequired")?.request()?;
                    vec![editor_draft::fork_with_effect_at(&mut self.host, &request, &link, clock, unix_millis()?, &mut self.effect)?]
                }
                "draft_fork_retire" => {
                    let (card, marker) = r.fork_retirement.ok_or("DraftForkRetirementRequired")?.request()?;
                    vec![editor_draft::retire_fork_with_effect_at(&mut self.host, &card, &marker, clock, unix_millis()?, &mut self.effect)?]
                }
                _ => return Err("UnsupportedAction".into()),
            };
            let reply = Reply {
                drafts: drafts
                    .into_iter()
                    .map(draft_bridge::View::from_record)
                    .collect::<Result<Vec<_>>>()?,
                ..Reply::empty(self.effect)
            };
            if history_read && serde_json::to_vec(&reply).map_err(err)?.len() > LIMIT {
                return Err("DraftHistoryReplyBytesLimit".into());
            }
            return Ok(reply);
        }
        let mut receipt = String::new();
        if r.action != "list" {
            // A retry may already have committed before its caller received a
            // reply. Establish that outcome before connection admission or
            // current-card discovery can fail. Only a successful authoritative
            // absence lookup permits a later pre-write rejection to be reported
            // as not_committed. Core still compares the complete command below.
            self.effect = "unknown";
            let historical = match self.host.store_local()
                .lookup_for_card(&r.id, &r.operation).map_err(err)? {
                morrow_core::transaction::Lookup::Committed(_) => {
                    self.effect = "committed";
                    true
                }
                morrow_core::transaction::Lookup::Absent => {
                    self.effect = "not_committed";
                    false
                }
            };
            if !historical { self.ensure_workbench_writable()?; }
            let start = self.start;
            let clock = || {
                u64::try_from(start.elapsed().as_millis())
                    .unwrap_or(u64::MAX - 1)
                    .saturating_add(1)
            };
            let now = clock();
            let mut connection = self.host.connect().map_err(err)?;
            let result = (|| -> Result<String> {
                if r.action == "create" {
                    if r.id.starts_with("morrow-host-") {
                        return Err("ReservedCardIdentity".into());
                    }
                    if !historical && self.ids()?.len() >= self.card_limit()
                        && self.host.store_local().card(&r.id).map_err(err)?.is_none()
                    {
                        return Err("DevelopmentCardLimit".into());
                    }
                    let todos = create_todos::prepare(&r.id, &r.operation, &r.todos)?;
                    let p = tasks_v2::Properties {
                        version: 2,
                        description: r.description.clone(),
                        category: r.category.clone(),
                        stage: r.stage.clone(),
                        hypothesis: r.hypothesis.clone(),
                        conclusion: r.conclusion.clone(),
                        tasks: todos.tasks.clone(),
                        ..Default::default()
                    };
                    let published = self.published_assets(&r)?;
                    let mut body = if let Some(ref selected) = published {
                        cards_v2::apply(&r.id, &r.title, &p.encode_to_vec(), &cards_v2::Command::Edit(cards_v2::Fields {
                            title: r.title.clone(), description: r.description.clone(), hypothesis: r.hypothesis.clone(), conclusion: r.conclusion.clone(), icon: p.icon as u16, color: p.color, assets: selected.assets.clone(),
                        })).map_err(err)?.properties
                    } else { p.encode_to_vec() };
                    todos.append_raw_identity(&mut body);
                    tasks_v2::decode(&r.id, &r.title, &body).map_err(err)?;
                    let card = CardRecord::new_with_attachments(&r.id, "idea", 2, &r.title, body, &published.map(|p| p.attachments).unwrap_or_default()).map_err(err)?;
                    self.host
                        .grant(
                            &mut connection,
                            GrantKind::CreateContent,
                            &r.id,
                            now.saturating_add(60_000),
                            now,
                        )
                        .map_err(err)?;
                    if self.effect != "committed" { self.effect = "unknown"; }
                    let committed =
                        self.host
                            .create_content(&connection, &r.operation, &card, clock);
                    return self.commit_result(committed);
                }
                // Format-2 tasks are edited by TaskId commands, never by a
                // legacy newline editor projection over existing properties.
                if r.action == "edit" && !r.todos.is_empty() {
                    return Err("V2EditorTodosUnsupported".into());
                }
                let source = unhex(&r.source)?;
                let card = CardRecord::decode(&source).map_err(err)?;
                let s = card.summary();
                if s.id != r.id || s.format_version != 2 {
                    return Err("SourceMismatch".into());
                }
                let p = tasks_v2::decode(&r.id, &s.title, &card.body()).map_err(err)?;
                let published = if r.action == "edit" { self.published_assets(&r)? } else { None };
                let mut title = s.title.clone();
                let body = match r.action.as_str() {
                    "task_add" | "task_toggle" | "task_remove" | "task_rename" | "task_reorder"
                    | "task_complete_all" | "stage" => {
                        if p.deleted {
                            return Err("DeletedCard".into());
                        }
                        let cmd = match r.action.as_str() {
                            "task_add" => tasks_v2::Command::Add {
                                id: r.task_id.clone(),
                                text: r.text.clone(),
                            },
                            "task_toggle" => tasks_v2::Command::SetCompletion {
                                id: r.task_id.clone(),
                                complete: r.flag,
                            },
                            "task_remove" => tasks_v2::Command::Remove(r.task_id.clone()),
                            "task_rename" => tasks_v2::Command::Rename {
                                id: r.task_id.clone(),
                                text: r.text.clone(),
                            },
                            "task_reorder" => tasks_v2::Command::Reorder(r.order.clone()),
                            "task_complete_all" => {
                                tasks_v2::Command::CompleteAllAndSetStage(r.stage.clone())
                            }
                            _ => tasks_v2::Command::SetStage(r.stage.clone()),
                        };
                        tasks_v2::apply(&r.id, &s.title, &card.body(), cmd).map_err(err)?
                    }
                    _ => {
                        let command = match r.action.as_str() {
                            "edit" => cards_v2::Command::Edit(cards_v2::Fields {
                                title: r.title.clone(),
                                description: r.description.clone(),
                                hypothesis: r.hypothesis.clone(),
                                conclusion: r.conclusion.clone(),
                                icon: p.icon as u16,
                                color: p.color,
                                assets: published.as_ref().map(|p| p.assets.clone()).unwrap_or_else(|| p
                                    .assets
                                    .iter()
                                    .map(|a| morrow_workbench_plugin::Asset {
                                        id: a.id.clone(),
                                        name: a.name.clone(),
                                        kind: a.kind.clone(),
                                        bytes: a.bytes,
                                    })
                                    .collect()),
                            }),
                            "favorite" => cards_v2::Command::SetFavorite(r.flag),
                            "category" => cards_v2::Command::SetCategory {
                                category: r.category.clone(),
                                stage: r.stage.clone(),
                            },
                            "delete" => cards_v2::Command::Delete {
                                now_ms: r.now_ms.parse().map_err(|_| "InvalidTimestamp")?,
                            },
                            "restore" => cards_v2::Command::Restore {
                                now_ms: r.now_ms.parse().map_err(|_| "InvalidTimestamp")?,
                            },
                            _ => return Err("UnsupportedAction".into()),
                        };
                        let output = cards_v2::apply(&r.id, &s.title, &card.body(), &command)
                            .map_err(err)?;
                        title = output.title;
                        output.properties
                    }
                };
                self.host
                    .grant(
                        &mut connection,
                        GrantKind::EditContent,
                        &r.id,
                        now.saturating_add(60_000),
                        now,
                    )
                    .map_err(err)?;
                let change = VersionedContentChange {
                    operation_id: r.operation.clone(),
                    source_card: source,
                    title,
                    body,
                    preview_text: String::new(),
                    attachments: published.map(|p| p.attachments),
                };
                if self.effect != "committed" { self.effect = "unknown"; }
                let committed = self
                    .host
                    .edit_versioned_content(&connection, &change, clock);
                self.commit_result(committed)
            })();
            self.host.disconnect(&connection).map_err(err)?;
            receipt = result?;
        }
        // A read failure after commit is intentionally still an error. The caller
        // retains the SAME serialized request; never invent a fresh operation.
        let delta = self.workspace_mode && r.action != "list";
        Ok(Reply {
            cards: if delta { vec![self.read_card(&r.id)?] } else { self.cards()? },
            receipt_revision: receipt,
            workspace: delta.then_some(workspace::Projection::Delta),
            ..Reply::empty(self.effect)
        })
    }
    fn commit_result(
        &mut self,
        result: morrow_core::Result<morrow_core::transaction::Receipt>,
    ) -> Result<String> {
        if self.effect != "committed" { self.effect = "unknown"; }
        match result {
            Ok(receipt) => {
                self.effect = "committed";
                Ok(receipt.revision.to_string())
            }
            Err(error) => {
                use morrow_core::Error;
                if self.effect != "committed" && matches!(
                    error,
                    Error::RevisionConflict
                        | Error::UnsupportedVersion
                        | Error::Invalid(_)
                        | Error::Limit
                ) {
                    self.effect = "not_committed";
                }
                Err(error.to_string())
            }
        }
    }
}

#[cfg(test)]
#[path = "historical_retry_tests.rs"]
mod historical_retry_tests;
#[cfg(test)]
mod card_source_tests;
fn hex(bytes: &[u8]) -> String {
    let alphabet = b"0123456789abcdef";
    let mut out = String::with_capacity(bytes.len() * 2);
    for &byte in bytes {
        out.push(alphabet[(byte >> 4) as usize] as char);
        out.push(alphabet[(byte & 15) as usize] as char);
    }
    out
}
fn unix_millis() -> Result<i64> {
    let elapsed = std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).map_err(err)?;
    i64::try_from(elapsed.as_millis()).map_err(err)
}
fn unhex(text: &str) -> Result<Vec<u8>> {
    if text.len() > LIMIT || text.len() % 2 != 0 {
        return Err("InvalidSource".into());
    }
    text.as_bytes()
        .chunks_exact(2)
        .map(|p| {
            let digit = |b: u8| -> Result<u8> {
                match b {
                    b'0'..=b'9' => Ok(b - b'0'),
                    b'a'..=b'f' => Ok(b - b'a' + 10),
                    _ => Err("InvalidSource".into()),
                }
            };
            Ok(digit(p[0])? * 16 + digit(p[1])?)
        })
        .collect()
}
pub fn dispatch(input: &str) -> String {
    dispatch_controlled(input, None)
}

fn dispatch_controlled(input: &str, controlled: Option<(&str, &plugin_changes_page::RunControl)>) -> String {
    let result = (|| -> Result<Reply> {
        if input.len() > LIMIT {
            return Err("RequestTooLarge".into());
        }
        let mut r: Request = serde_json::from_str(input).map_err(|_| "InvalidRequest")?;
        if let Some((submission, _)) = controlled
            && r.plugin.as_ref().and_then(|plugin| plugin.changes_run_submission(&r.action)) != Some(submission)
        {
            return Ok(Reply { effect: "not_committed", ..Reply::failure("PluginChangesSubmissionInvalid".into()) });
        }
        if r.query_scope.is_some() && r.action != "workspace_query" {
            return Err("UnexpectedWorkspaceQueryScope".into());
        }
        if r.action != "plugin_credential_save" { r.transport_json = input.to_owned(); }
        font::reject_other_envelope(&r)?;
        music_bridge::reject_other_envelope(&r)?;
        editor_business::reject_other_envelope(&r)?;
        editor_intent::reject_other_envelope(&r)?;
        editor_handoff::reject_other_envelope(&r)?;
        let mut slot = SESSION.lock().map_err(|_| "SessionUnavailable")?;
        if matches!(r.action.as_str(), "library_catalog" | "library_choose" | "library_create") {
            if r.plugin.is_some() || r.theme.is_some() || r.workspace.is_some() {
                return Err("LibraryProtectionRequestInvalid".into());
            }
            let path = Path::new(&r.path);
            let temporary;
            let (root, active) = if let Some(engine) = slot.as_ref() {
                if library_protection::LibraryOwner::database_path(path)? != engine.root_owner().path() {
                    return Err("LibraryOwnerConflict".into());
                }
                (engine.root_owner(), Some(engine.owner.path()))
            } else {
                temporary = library_protection::LibraryOwner::acquire(path)?;
                (&temporary, None)
            };
            let mut selection = library_catalog::Selection::read(root)?;
            if r.action == "library_catalog" {
                return Ok(Reply { library_catalog: Some(selection.view(root, active)?), ..Reply::empty("not_committed") });
            }
            if !r.flag { return Err("LibraryProtectionRequestInvalid".into()); }
            return match if r.action == "library_create" {
                selection.create(root, active, &r.title)
            } else {
                selection.choose(root, active, &r.id)
            } {
                Ok(()) => Ok(Reply::empty("committed")),
                Err(error) => {
                    let effect = if error == "LibrarySelectionWriteUnknown" { "unknown" } else { "not_committed" };
                    Ok(Reply { effect, ..Reply::failure(error) })
                }
            };
        }
        if matches!(r.action.as_str(), "open" | "workspace_open" | "close") && r.workspace.is_some() {
            return Err("UnexpectedWorkspacePage".into());
        }
        if matches!(r.action.as_str(), "open" | "workspace_open") {
            if let Some(engine) = slot.as_ref() {
                if library_protection::LibraryOwner::database_path(Path::new(&r.path))? != engine.root_owner().path() {
                    return Err("LibraryOwnerConflict".into());
                }
                return Ok(Reply { library_scope: engine.library_scope.clone(), ..Reply::failure("AlreadyOpen".into()) });
            }
            let mut engine = Engine::open(Path::new(&r.path))?;
            engine.workspace_mode = r.action == "workspace_open";
            let paged = engine.workspace_mode;
            let profile = engine.profile();
            let scope = engine.library_scope.clone();
            *slot = Some(engine);
            if paged {
                return Ok(Reply { profile, library_scope: scope, ..Reply::empty("not_committed") });
            }
            let mut reply = slot.as_mut().unwrap().execute(Request {
                action: "list".into(),
                ..Default::default()
            })?;
            reply.library_scope = scope;
            return Ok(reply);
        }
        if r.action == "close" {
            if let Some(engine) = slot.as_mut() { engine.maintain_audit(4); }
            *slot = None;
            return Ok(Reply::empty("not_committed"));
        }
        let engine = slot.as_mut().ok_or("NotOpen")?;
        let executed = match controlled {
            Some((_, control)) => engine.execute_with_changes_control(r, control),
            None => engine.execute(r),
        };
        match executed {
            Ok(reply) => Ok(reply),
            Err(message) => {
                let mut reply = Reply::failure(message);
                reply.effect = engine.effect;
                reply.profile = engine.profile();
                Ok(reply)
            }
        }
    })();
    serde_json::to_string(&result.unwrap_or_else(Reply::failure)).expect("serializable reply")
}

#[cfg(test)]
mod query_tests;
#[cfg(test)]
mod attachment_integration_tests;
/// C++ owns the request until return; every returned pointer must be freed once.
/// Calls must be serialized by the native owner. Never pass arbitrary pointers.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn morrow_hmos_request(input: *const c_char) -> *mut c_char {
    let reply = if input.is_null() {
        serde_json::to_string(&Reply::failure("NullRequest".into())).unwrap()
    } else {
        match unsafe { CStr::from_ptr(input) }.to_str() {
            Ok(s) => dispatch(s),
            Err(_) => serde_json::to_string(&Reply::failure("InvalidUtf8".into())).unwrap(),
        }
    };
    CString::new(reply).expect("JSON has no raw NUL").into_raw()
}
/// C++ keeps both strings live until return and owns the run registration.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn morrow_hmos_changes_request(input: *const c_char, key: *const c_char) -> *mut c_char {
    let reply = (|| -> Result<String> {
        if input.is_null() || key.is_null() { return Err("NullRequest".into()); }
        let input = unsafe { CStr::from_ptr(input) }.to_str().map_err(|_| "InvalidUtf8")?;
        let key = unsafe { CStr::from_ptr(key) }.to_str().map_err(|_| "InvalidUtf8")?;
        let control = plugin_changes_page::control_for(key).ok_or("PluginChangesSubmissionInvalid")?;
        let reply = dispatch_controlled(input, Some((key, &control)));
        control.finish();
        Ok(reply)
    })().unwrap_or_else(|error| serde_json::to_string(&Reply::failure(error)).unwrap());
    CString::new(reply).expect("JSON has no raw NUL").into_raw()
}
/// Stateless measurement; independent of the serialized Store owner. The
/// JSON string retains escaped UTF16 surrogates for explicit strict rejection.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn morrow_hmos_editor_field(input: *const c_char) -> *mut c_char {
    let reply = if input.is_null() {
        editor_field::Reply::failure("", "EditorFieldNullRequest")
    } else {
        match unsafe { CStr::from_ptr(input) }.to_str() {
            Ok(input) => editor_field::request(input),
            Err(_) => editor_field::Reply::failure("", "EditorFieldInvalidUtf8"),
        }
    };
    CString::new(serde_json::to_string(&reply).expect("bounded field reply"))
        .expect("JSON has no raw NUL").into_raw()
}
/// # Safety
/// `input` must reference `length` readable UTF-16 code units for this call.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn morrow_hmos_grapheme_boundary(
    input: *const u16,
    length: usize,
    offset: usize,
    forward: bool,
) -> i32 {
    if input.is_null() || length > editor_field::MAX_TEXT_BYTES || offset > length {
        return -1;
    }
    let units = unsafe { std::slice::from_raw_parts(input, length) };
    let Ok(text) = String::from_utf16(units) else {
        return -1;
    };
    editor_field::grapheme_boundary(&text, offset, forward).map_or(-1, |index| index as i32)
}

/// Read-only complete editing proposal. Caller must still own the exact raw
/// input/IME epoch before adopting it; this never grants business-save rights.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn morrow_hmos_editor_input(input: *const c_char) -> *mut c_char {
    let reply = if input.is_null() {
        editor_input::Reply::failure("", "", 0, "EditorInputNullRequest", "")
    } else {
        match unsafe { CStr::from_ptr(input) }.to_str() {
            Ok(input) => editor_input::request(input),
            Err(_) => editor_input::Reply::failure("", "", 0, "EditorInputInvalidUtf8", ""),
        }
    };
    CString::new(serde_json::to_string(&reply).expect("bounded input reply"))
        .expect("JSON has no raw NUL").into_raw()
}
#[unsafe(no_mangle)]
pub unsafe extern "C" fn morrow_hmos_free(value: *mut c_char) {
    if !value.is_null() {
        drop(unsafe { CString::from_raw(value) });
    }
}

#[cfg(unix)]
fn c_reply(reply: impl Serialize) -> *mut c_char {
    CString::new(serde_json::to_string(&reply).expect("serializable reply")).expect("JSON has no raw NUL").into_raw()
}
/// Inspect the application-owned copy, consuming only the duplicated descriptor.
#[cfg(unix)]
#[unsafe(no_mangle)]
pub unsafe extern "C" fn morrow_hmos_font_inspect(owned_fd: i32) -> *mut c_char {
    let result = unsafe { take_file(owned_fd) }.and_then(font::inspect_file);
    c_reply(file_stream::FileReply::from_result(result))
}

/// Render the verified application-owned PDF, consuming the duplicated FD.
#[cfg(unix)]
#[unsafe(no_mangle)]
pub unsafe extern "C" fn morrow_hmos_codex_pdf(input: *const c_char, owned_fd: i32) -> *mut c_char {
    let file = unsafe { take_file(owned_fd) };
    let result = (|| -> Result<codex_pdf::PdfPage> {
        let file = file?;
        if input.is_null() { return Err("NullRequest".into()); }
        let input = unsafe { CStr::from_ptr(input) }.to_str().map_err(|_| "InvalidUtf8")?;
        if input.len() > LIMIT { return Err("RequestTooLarge".into()); }
        codex_pdf::read_page(file, input)
    })();
    c_reply(match result {
        Ok(page) => serde_json::json!({"ok": true, "page": page}),
        Err(error) => serde_json::json!({"ok": false, "error": error}),
    })
}

/// Search the text layers of a verified application-owned PDF off the UI thread.
#[cfg(unix)]
#[unsafe(no_mangle)]
pub unsafe extern "C" fn morrow_hmos_attachment_pdf_search(input: *const c_char, owned_fd: i32) -> *mut c_char {
    let file = unsafe { take_file(owned_fd) };
    let result = (|| -> Result<codex_pdf::PdfSearchResult> {
        let file = file?;
        if input.is_null() { return Err("NullRequest".into()); }
        let input = unsafe { CStr::from_ptr(input) }.to_str().map_err(|_| "InvalidUtf8")?;
        if input.len() > LIMIT { return Err("RequestTooLarge".into()); }
        codex_pdf::search(file, input)
    })();
    c_reply(match result {
        Ok(search) => serde_json::json!({"ok": true, "search": search}),
        Err(error) => serde_json::json!({"ok": false, "error": error}),
    })
}
/// Read a portion of the verified application-owned DOCX off the UI thread.
#[cfg(unix)]
#[unsafe(no_mangle)]
pub unsafe extern "C" fn morrow_hmos_attachment_docx(input: *const c_char, owned_fd: i32) -> *mut c_char {
    let file = unsafe { take_file(owned_fd) };
    let result = (|| -> Result<attachment_docx::DocxView> {
        let file = file?;
        if input.is_null() { return Err("NullRequest".into()); }
        let input = unsafe { CStr::from_ptr(input) }.to_str().map_err(|_| "InvalidUtf8")?;
        if input.len() > LIMIT { return Err("RequestTooLarge".into()); }
        attachment_docx::read(file, input)
    })();
    c_reply(match result {
        Ok(page) => serde_json::json!({"ok": true, "page": page}),
        Err(error) => serde_json::json!({"ok": false, "error": error}),
    })
}
/// Open a worksheet region from the verified application-owned workbook.
#[cfg(unix)]
#[unsafe(no_mangle)]
pub unsafe extern "C" fn morrow_hmos_attachment_xlsx(input: *const c_char, owned_fd: i32) -> *mut c_char {
    let file = unsafe { take_file(owned_fd) };
    let result = (|| -> Result<attachment_xlsx::SheetView> {
        let file = file?;
        if input.is_null() { return Err("NullRequest".into()); }
        let input = unsafe { CStr::from_ptr(input) }.to_str().map_err(|_| "InvalidUtf8")?;
        if input.len() > LIMIT { return Err("RequestTooLarge".into()); }
        attachment_xlsx::read(file, input)
    })();
    c_reply(match result {
        Ok(view) => serde_json::json!({"ok": true, "view": view}),
        Err(error) => serde_json::json!({"ok": false, "error": error}),
    })
}
#[cfg(unix)]
unsafe fn take_file(fd: i32) -> Result<std::fs::File> {
    use std::os::fd::FromRawFd;
    if fd < 0 { return Err("InvalidFileDescriptor".into()); }
    // NAPI duplicates synchronously and transfers exactly one owned descriptor.
    Ok(unsafe { std::fs::File::from_raw_fd(fd) })
}
/// All passed descriptors are consumed, including invalid request/error paths.
#[cfg(unix)]
#[unsafe(no_mangle)]
pub unsafe extern "C" fn morrow_hmos_prepare(source_fd: i32, destination_fd: i32, max_bytes: u64) -> *mut c_char {
    let source = unsafe { take_file(source_fd) };
    let destination = if destination_fd == source_fd { Err("DistinctFileDescriptorsRequired".into()) } else { unsafe { take_file(destination_fd) } };
    let result = (|| -> Result<file_stream::FileMetadata> {
        let mut source = source?; let mut destination = destination?;
        use std::os::unix::fs::MetadataExt;
        use std::io::Seek;
        let source_metadata = source.metadata().map_err(err)?;
        let destination_metadata = destination.metadata().map_err(err)?;
        if source_metadata.dev() == destination_metadata.dev() && source_metadata.ino() == destination_metadata.ino() { return Err("SameFileRejected".into()); }
        if !destination_metadata.is_file() { return Err("PrivateSpoolFileRequired".into()); }
        destination.set_len(0).map_err(err)?;
        destination.rewind().map_err(err)?;
        let metadata = file_stream::prepare(&mut source, &mut destination, max_bytes)?;
        destination.sync_all().map_err(err)?; Ok(metadata)
    })();
    c_reply(file_stream::FileReply::from_result(result))
}
/// Distinct music preparation; consumes both owned descriptors on every path.
/// No pathname, provider URI or audio bytes cross the JSON request channel.
#[cfg(unix)]
#[unsafe(no_mangle)]
pub unsafe extern "C" fn morrow_hmos_music_prepare(
    source_fd: i32, destination_fd: i32, max_bytes: u64, container_format: i32,
) -> *mut c_char {
    #[derive(Serialize)]
    struct MusicFileReply {
        #[serde(flatten)]
        file: file_stream::FileReply,
        #[serde(skip_serializing_if = "Option::is_none")]
        decoded_extension: Option<&'static str>,
    }
    let source = unsafe { take_file(source_fd) };
    let destination = if destination_fd == source_fd { Err("DistinctFileDescriptorsRequired".into()) } else { unsafe { take_file(destination_fd) } };
    let result = (|| -> Result<(file_stream::FileMetadata, Option<&'static str>)> {
        let mut source = source?; let mut destination = destination?;
        use std::{io::Seek, os::unix::fs::MetadataExt};
        if max_bytes == 0 || max_bytes > file_stream::MAX_MUSIC_IMPORT_BYTES { return Err("ImportByteLimit".into()); }
        let a = source.metadata().map_err(err)?; let b = destination.metadata().map_err(err)?;
        if !a.is_file() || !b.is_file() || a.len() == 0 { return Err("MusicRegularFileRequired".into()); }
        if a.dev() == b.dev() && a.ino() == b.ino() { return Err("SameFileRejected".into()); }
        if a.len() > max_bytes { return Err("ImportByteLimit".into()); }
        source.rewind().map_err(err)?; destination.set_len(0).map_err(err)?; destination.rewind().map_err(err)?;
        let result = if container_format == -1 {
            (file_stream::prepare_music(&mut source, &mut destination, max_bytes)?, None)
        } else {
            let format = u32::try_from(container_format).map_err(|_| "MusicContainerUnsupported")?;
            let (file, extension) = music_container::prepare_container(
                &mut source, &mut destination, a.len(), max_bytes, format,
            )?;
            (file, Some(extension))
        };
        destination.sync_all().map_err(err)?; Ok(result)
    })();
    let (result, decoded_extension) = match result {
        Ok((file, extension)) => (Ok(file), extension),
        Err(error) => (Err(error), None),
    };
    c_reply(MusicFileReply { file: file_stream::FileReply::from_result(result), decoded_extension })
}
#[cfg(unix)]
#[unsafe(no_mangle)]
pub unsafe extern "C" fn morrow_hmos_import(input: *const c_char, owned_fd: i32) -> *mut c_char {
    let file = unsafe { take_file(owned_fd) };
    let result = (|| -> Result<Reply> {
        let mut file = file?;
        if input.is_null() { return Err("NullRequest".into()); }
        let input = unsafe { CStr::from_ptr(input) }.to_str().map_err(|_| "InvalidUtf8")?;
        if input.len() > LIMIT { return Err("RequestTooLarge".into()); }
        let request: Request = serde_json::from_str(input).map_err(|_| "InvalidRequest")?;
        if request.action == "music_import" {
            use std::io::Seek;
            if !file.metadata().map_err(err)?.is_file() { return Err("MusicRegularFileRequired".into()); }
            file.rewind().map_err(err)?;
        }
        if matches!(request.action.as_str(), "theme_inspect" | "theme_import") {
            use std::io::Seek;
            if !file.metadata().map_err(err)?.is_file() { return Err("ThemeRegularFileRequired".into()); }
            file.rewind().map_err(err)?;
        }
        if plugin_workspace::is_package_action(&request.action) || plugin_service_run::is_tls_file(&request.action) {
            use std::io::Seek;
            if !file.metadata().map_err(err)?.is_file() { return Err("PluginRegularFileRequired".into()); }
            file.rewind().map_err(err)?;
        }
        let mut slot = SESSION.lock().map_err(|_| "SessionUnavailable")?;
        if matches!(request.action.as_str(), "library_restore_snapshot" | "library_restore_key" | "library_import_windows") {
            let result = (|| -> Result<Option<library_migration::TransferSummary>> {
                if !request.flag { return Err("LibraryProtectionRequestInvalid".into()); }
                let path = Path::new(&request.path);
                let temporary;
                let (root, active) = if let Some(engine) = slot.as_ref() {
                    if request.action == "library_restore_key" { return Err("LibraryBackupCloseRequired".into()); }
                    if library_protection::LibraryOwner::database_path(path)? != engine.root_owner().path() {
                        return Err("LibraryOwnerConflict".into());
                    }
                    (engine.root_owner(), Some(engine.owner.path()))
                } else {
                    temporary = library_protection::LibraryOwner::acquire(path)?;
                    (&temporary, None)
                };
                match request.action.as_str() {
                    "library_restore_key" => library_backup::restore_key(root, &mut file).map(|()| None),
                    "library_import_windows" => library_migration::import_windows(root, active, &mut file).map(Some),
                    _ => library_backup::restore_snapshot(root, active, &mut file).map(|()| None),
                }
            })();
            let mut reply = match result {
                Ok(summary) => Reply { library_transfer: summary, ..Reply::empty("committed") },
                Err(error) => {
                    let effect = if matches!(error.as_str(), "LibrarySelectionWriteUnknown" | "LibraryProtectionWriteUnknown") {
                        "unknown"
                    } else { "not_committed" };
                    Reply { effect, ..Reply::failure(error) }
                }
            };
            if let Some(engine) = slot.as_ref() { reply.profile = engine.profile(); }
            return Ok(reply);
        }
        let engine = slot.as_mut().ok_or("NotOpen")?;
        let reply = if plugin_workspace::is_selected_source_start(&request.action) {
            engine.start_plugin_file(request, file)
        } else {
            engine.import_from(request, &mut file)
        };
        engine.maintain_after_command();
        let mut reply = reply.unwrap_or_else(|error| Reply { effect: engine.effect, ..Reply::failure(error) });
        reply.profile = engine.profile();
        Ok(reply)
    })();
    c_reply(result.unwrap_or_else(Reply::failure))
}
#[cfg(unix)]
#[unsafe(no_mangle)]
pub unsafe extern "C" fn morrow_hmos_export(input: *const c_char, owned_fd: i32) -> *mut c_char {
    unsafe { export_with_appearance(input, owned_fd, None) }
}

#[cfg(unix)]
#[unsafe(no_mangle)]
pub unsafe extern "C" fn morrow_hmos_library_snapshot(input: *const c_char, owned_fd: i32, appearance: *const c_char) -> *mut c_char {
    unsafe { export_with_appearance(input, owned_fd, Some(appearance)) }
}

#[cfg(unix)]
unsafe fn export_with_appearance(input: *const c_char, owned_fd: i32, appearance: Option<*const c_char>) -> *mut c_char {
    let file = unsafe { take_file(owned_fd) };
    let result = (|| -> Result<file_stream::FileMetadata> {
        let mut file = file?;
        use std::io::Seek;
        if !file.metadata().map_err(err)?.is_file() { return Err("PrivateExportFileRequired".into()); }
        file.set_len(0).map_err(err)?; file.rewind().map_err(err)?;
        if input.is_null() { return Err("NullRequest".into()); }
        let input = unsafe { CStr::from_ptr(input) }.to_str().map_err(|_| "InvalidUtf8")?;
        if input.len() > LIMIT { return Err("RequestTooLarge".into()); }
        let request: Request = serde_json::from_str(input).map_err(|_| "InvalidRequest")?;
        let mut slot = SESSION.lock().map_err(|_| "SessionUnavailable")?;
        let engine = slot.as_mut().ok_or("NotOpen")?;
        if let Some(appearance) = appearance {
            if request.action != "library_backup_snapshot" || request.id != engine.library_scope || appearance.is_null() {
                return Err("LibraryBackupAppearanceChanged".into());
            }
            if engine.audit.is_none() { return Err("LibraryBackupProtectionRequired".into()); }
            let raw = unsafe { CStr::from_ptr(appearance) }.to_str().map_err(|_| "LibraryBackupAppearanceInvalid")?;
            library_appearance_backup::capture(engine, raw)?;
            engine.maintain_audit(4);
        }
        if matches!(request.action.as_str(), "library_backup_snapshot" | "library_backup_key") {
            let audit = engine.audit.as_ref().ok_or("LibraryBackupProtectionRequired")?;
            return library_backup::export(engine.host.store_local(), &engine.owner, audit, &mut file,
                request.action == "library_backup_snapshot");
        }
        let metadata = engine.export_to(request, &mut file)?;
        file.sync_all().map_err(err)?; Ok(metadata)
    })();
    c_reply(file_stream::FileReply::from_result(result))
}

/// Read-only conversion consumes a duplicate source FD, rewinds it, and binds
/// every result to the complete immutable spool SHA. It needs no open Store.
#[cfg(unix)]
#[unsafe(no_mangle)]
pub unsafe extern "C" fn morrow_hmos_clipboard_convert(input: *const c_char, source_fd: i32) -> *mut c_char {
    let source = unsafe { take_file(source_fd) };
    let result = (|| -> Result<clipboard::ConvertReply> {
        let mut source = source?;
        use std::io::Seek;
        if !source.metadata().map_err(err)?.is_file() { return Err("ClipboardSpoolFileRequired".into()); }
        if input.is_null() { return Err("NullRequest".into()); }
        let input = unsafe { CStr::from_ptr(input) }.to_str().map_err(|_| "InvalidUtf8")?;
        source.rewind().map_err(err)?;
        clipboard::convert(input, &mut source)
    })();
    c_reply(result.unwrap_or_else(clipboard::ConvertReply::failure))
}

#[cfg(unix)]
#[unsafe(no_mangle)]
pub unsafe extern "C" fn morrow_hmos_clipboard_image(input: *const c_char, source_fd: i32, destination_fd: i32, max_bytes: u64) -> *mut c_char {
    let source = unsafe { take_file(source_fd) };
    let destination = if destination_fd == source_fd { Err("DistinctFileDescriptorsRequired".into()) } else { unsafe { take_file(destination_fd) } };
    let result = (|| -> Result<file_stream::FileMetadata> {
        let mut source = source?; let mut destination = destination?;
        use std::{io::Seek, os::unix::fs::MetadataExt};
        let a = source.metadata().map_err(err)?; let b = destination.metadata().map_err(err)?;
        if !a.is_file() || !b.is_file() { return Err("ClipboardSpoolFileRequired".into()); }
        if a.dev() == b.dev() && a.ino() == b.ino() { return Err("SameFileRejected".into()); }
        if input.is_null() { return Err("NullRequest".into()); }
        let input = unsafe { CStr::from_ptr(input) }.to_str().map_err(|_| "InvalidUtf8")?;
        source.rewind().map_err(err)?;
        // Parse, recheck the whole source and identify the bounded image before
        // mutating the private destination, including its previous length.
        let image = clipboard::extract_bytes(input, &mut source, max_bytes)?;
        destination.set_len(0).map_err(err)?; destination.rewind().map_err(err)?;
        let metadata = file_stream::prepare(&mut image.as_slice(), &mut destination, max_bytes)?;
        destination.sync_all().map_err(err)?; Ok(metadata)
    })();
    c_reply(file_stream::FileReply::from_result(result))
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::{Value, json};

    fn req(value: serde_json::Value) -> Request {
        serde_json::from_value(value).unwrap()
    }
    fn create(e: &mut Engine) -> Reply {
        e.execute(req(serde_json::json!({"action":"create","operation":"create-1","id":"c1","title":"卡片","category":"灵感","stage":"待整理"}))).unwrap()
    }
    fn builtin_state(engine: &mut Engine) -> Value {
        engine.execute(req(json!({"action":"builtin_state","plugin":{}}))).unwrap().plugin.unwrap()
    }
    pub(super) fn configure_builtin(engine: &mut Engine, enabled: bool) -> Value {
        let state = builtin_state(engine);
        let result = engine.execute(req(json!({"action":"builtin_configure","plugin":{
            "id":state["id"],"revision":state["revision"],"digest":state["digest"],"enabled":enabled
        }}))).unwrap();
        assert_eq!(result.effect, "committed");
        let updated = result.plugin.unwrap();
        assert_eq!(updated["enabled"], enabled);
        assert_eq!(updated["writable"], enabled);
        updated
    }

    #[test]
    fn builtin_disabled_blocks_new_card_commands_but_retains_reads_receipts_and_preferences() {
        let dir = tempfile::tempdir().unwrap();
        let path = dir.path().join("hmos-development.sqlite");
        let mut e = Engine::open(&path).unwrap();
        let initial = create(&mut e);
        let add = json!({"action":"task_add","operation":"add-task","id":"c1",
            "source":initial.cards[0].source,"task_id":"task-1","text":"保留待办"});
        let card = e.execute(req(add.clone())).unwrap().cards.remove(0);
        let disabled = configure_builtin(&mut e, false);
        drop(e);
        let mut e = Engine::open(&path).unwrap();
        assert_eq!(builtin_state(&mut e)["revision"], disabled["revision"]);
        let before = e.host.store_local().pending_usage().unwrap();
        for action in ["create", "edit", "favorite", "category", "delete", "restore", "stage",
            "task_add", "task_toggle", "task_remove", "task_rename", "task_reorder", "task_complete_all"]
        {
            let command = req(json!({"action":action,"operation":format!("blocked-{action}"),
                "id":if action == "create" { "c2" } else { "c1" },"source":card.source}));
            assert_eq!(e.execute(command).unwrap_err(), "BuiltinPluginDisabled", "{action}");
            assert_eq!(e.effect, "not_committed");
        }
        assert_eq!(e.execute(req(json!({"action":"list"}))).unwrap().cards[0].source, card.source);
        assert_eq!(e.execute(req(json!({"action":"query","section":"概览","filter":"全部","sort":"最近添加"}))).unwrap().ids, ["c1"]);
        assert_eq!(create(&mut e).receipt_revision, "1");
        assert_eq!(e.execute(req(add.clone())).unwrap().receipt_revision, "2");
        let mut changed = add;
        changed["text"] = json!("修改过的重试");
        assert!(e.execute(req(changed)).is_err());
        assert_eq!(e.effect, "committed");
        assert_eq!(e.host.store_local().pending_usage().unwrap(), before);
        e.workspace_mode = true;
        assert_eq!(e.execute(req(json!({"action":"workspace_card","id":"c1"}))).unwrap().cards[0].source, card.source);
        let preference = json!({"action":"font_save","font":{"operation":"font-choice","expected_revision":"0",
            "choice":{"family":"Avenir","asset":"","name":""}}});
        assert_eq!(e.execute(req(preference)).unwrap().receipt_revision, "1");
        configure_builtin(&mut e, true);
        let favorite = json!({"action":"favorite","id":"c1","source":card.source,"flag":true,"operation":"blocked-favorite"});
        assert!(e.execute(req(favorite)).unwrap().cards[0].favorite);
        e.host.store_local().integrity_check().unwrap();
    }

    #[test]
    fn builtin_state_and_new_writes_agree_during_audit_attention() {
        let dir = tempfile::tempdir().unwrap();
        let mut e = Engine::open(&dir.path().join("hmos-development.sqlite")).unwrap();
        let initial = create(&mut e);
        e.audit_attention = true;
        assert_eq!(builtin_state(&mut e)["writable"], false);
        let command = json!({"action":"favorite","id":"c1","source":initial.cards[0].source,
            "flag":true,"operation":"favorite-audit"});
        assert_eq!(e.execute(req(command)).unwrap_err(), "LibraryAuditAttention");
        assert_eq!(e.effect, "not_committed");
        assert_eq!(create(&mut e).receipt_revision, "1");
        assert!(!e.read_card("c1").unwrap().favorite);
    }

    #[test]
    fn persistence_cas_exact_retry_and_duplicate_task_names() {
        let dir = tempfile::tempdir().unwrap();
        let path = dir.path().join("hmos-development.sqlite");
        let mut e = Engine::open(&path).unwrap();
        let initial = create(&mut e);
        let add = serde_json::json!({"action":"task_add","operation":"add-1","id":"c1","source":initial.cards[0].source,"task_id":"task-1","text":"同名"});
        let one = e.execute(req(add.clone())).unwrap();
        let two=e.execute(req(serde_json::json!({"action":"task_add","operation":"add-2","id":"c1","source":one.cards[0].source,"task_id":"task-2","text":"同名"}))).unwrap();
        let done=e.execute(req(serde_json::json!({"action":"task_toggle","operation":"toggle-1","id":"c1","source":two.cards[0].source,"task_id":"task-1","flag":true}))).unwrap();
        assert_eq!(done.cards[0].tasks[0].completion, 1);
        assert_eq!(done.cards[0].tasks[1].completion, 0);
        let retry = e.execute(req(add.clone())).unwrap();
        assert_eq!(retry.receipt_revision, "2");
        assert_eq!(retry.cards[0].revision, "4");
        let mut stale = add;
        stale["operation"] = serde_json::json!("stale");
        assert!(
            e.execute(req(stale))
                .unwrap_err()
                .contains("RevisionConflict")
        );
        drop(e);
        let mut e = Engine::open(&path).unwrap();
        assert_eq!(
            e.execute(req(serde_json::json!({"action":"list"})))
                .unwrap()
                .cards[0]
                .revision,
            "4"
        );
        e.host.store_local().integrity_check().unwrap();
    }
    #[test]
    fn task_edits_keep_identity_validate_order_and_replay_after_reopen() {
        let dir = tempfile::tempdir().unwrap();
        let path = dir.path().join("hmos-development.sqlite");
        let mut e = Engine::open(&path).unwrap();
        let mut card = create(&mut e).cards.remove(0);
        for id in ["a", "b"] {
            card = e.execute(req(serde_json::json!({"action":"task_add","operation":format!("add-{id}"),"id":"c1","source":card.source,"task_id":id,"text":"同名"}))).unwrap().cards.remove(0);
        }
        card = e.execute(req(serde_json::json!({"action":"task_toggle","operation":"toggle-a","id":"c1","source":card.source,"task_id":"a","flag":true}))).unwrap().cards.remove(0);
        let rename = serde_json::json!({"action":"task_rename","operation":"rename-b","id":"c1","source":card.source,"task_id":"b","text":"修改后的步骤"});
        card = e.execute(req(rename.clone())).unwrap().cards.remove(0);
        assert_eq!(card.tasks[0].text, "同名");
        assert_eq!(card.tasks[1].id, "b");
        assert_eq!(card.tasks[1].completion, 0);
        let reorder = serde_json::json!({"action":"task_reorder","operation":"reorder","id":"c1","source":card.source,"order":["b","a"]});
        card = e.execute(req(reorder.clone())).unwrap().cards.remove(0);
        assert_eq!(card.tasks[0].text, "修改后的步骤");
        assert_eq!(card.tasks[0].completion, 0);
        assert_eq!(card.tasks[1].completion, 1);
        assert_eq!(card.stage, "待整理");
        for (index, invalid) in [
            serde_json::json!({"action":"task_reorder","order":["a","a"]}),
            serde_json::json!({"action":"task_reorder","order":["a"]}),
            serde_json::json!({"action":"task_reorder","order":["a","missing"]}),
            serde_json::json!({"action":"task_rename","task_id":"missing","text":"x"}),
            serde_json::json!({"action":"task_rename","task_id":"b","text":""}),
            serde_json::json!({"action":"task_complete_all","stage":"已完成"}),
        ]
        .into_iter()
        .enumerate()
        {
            let mut invalid = invalid;
            invalid["id"] = "c1".into();
            invalid["operation"] = format!("invalid-{index}").into();
            invalid["source"] = card.source.clone().into();
            assert!(e.execute(req(invalid)).is_err());
            assert_eq!(e.effect, "not_committed");
            assert_eq!(e.cards().unwrap()[0].source, card.source);
        }
        let complete = serde_json::json!({"action":"task_complete_all","operation":"complete","id":"c1","source":card.source,"stage":"已整理"});
        card = e.execute(req(complete.clone())).unwrap().cards.remove(0);
        assert!(card.tasks.iter().all(|t| t.completion == 1));
        assert_eq!(card.stage, "已整理");
        let mut stale = reorder.clone();
        stale["operation"] = "stale-reorder".into();
        assert!(
            e.execute(req(stale))
                .unwrap_err()
                .contains("RevisionConflict")
        );
        drop(e);
        let mut e = Engine::open(&path).unwrap();
        for (original, revision) in [(rename, "5"), (reorder, "6"), (complete, "7")] {
            let replay = e.execute(req(original)).unwrap();
            assert_eq!(replay.receipt_revision, revision);
            assert_eq!(replay.cards[0].source, card.source);
        }
        let deleted = e.execute(req(serde_json::json!({"action":"delete","operation":"delete","id":"c1","source":card.source,"now_ms":"1000"}))).unwrap().cards.remove(0);
        for action in ["task_rename", "task_reorder", "task_complete_all"] {
            assert_eq!(e.execute(req(serde_json::json!({"action":action,"operation":action,"id":"c1","source":deleted.source,"task_id":"a","text":"x","order":["a","b"],"stage":"已整理"}))).unwrap_err(), "DeletedCard");
            assert_eq!(e.effect, "not_committed");
        }
        e.host.store_local().integrity_check().unwrap();
    }
    #[test]
    fn production_path_and_malformed_input_are_rejected() {
        assert!(Engine::open(Path::new("production.sqlite")).is_err());
        assert!(dispatch("{bad").contains("InvalidRequest"));
        assert!(unhex("é").is_err());
        assert!(unhex("00f").is_err());
    }
    #[test]
    fn invalid_edit_does_not_write_and_unknown_is_never_cleared() {
        let dir = tempfile::tempdir().unwrap();
        let mut e = Engine::open(&dir.path().join("hmos-development.sqlite")).unwrap();
        let original = create(&mut e);
        let invalid = req(
            serde_json::json!({"action":"edit","operation":"invalid","id":"c1","source":original.cards[0].source,"title":""}),
        );
        assert!(e.execute(invalid).is_err());
        assert_eq!(e.effect, "not_committed");
        assert_eq!(e.cards().unwrap()[0].revision, "1");
        assert!(
            e.commit_result(Err(morrow_core::Error::CommitUnknown))
                .is_err()
        );
        assert_eq!(e.effect, "unknown");
        assert!(e.commit_result(Err(morrow_core::Error::Storage)).is_err());
        assert_eq!(e.effect, "unknown");
    }
    #[test]
    fn codex_reply_markdown_preserves_long_answers_and_existing_field_limits() {
        let root = tempfile::tempdir().unwrap();
        let mut engine = Engine::open(&root.path().join("hmos-development.sqlite")).unwrap();
        let paragraph = "Readable sentence. ".repeat(1_150);
        let answer = format!("# Summary\n\n{paragraph}\n\n| Item | Detail |\n| --- | --- |\n| A | B |\n");
        assert!(answer.len() > markdown::MAX_GRAPHEMES);
        let execute = |engine: &mut Engine, action: &str, text: &str| {
            engine.execute(req(serde_json::json!({ "action": action, "text": text })))
        };
        let reply = execute(&mut engine, "codex_reply_markdown", &answer).unwrap();
        assert_eq!(reply.effect, "not_committed");
        let blocks = reply.markdown.blocks;
        assert_eq!(blocks[0].kind, "heading");
        assert_eq!(blocks[1].runs[0].text, paragraph.trim_end());
        assert_eq!(blocks[2].kind, "table");
        assert!(execute(&mut engine, "markdown", &answer).is_err());
        assert!(execute(&mut engine, "codex_reply_markdown", &"a".repeat(65_537)).is_err());
        // Older replies within the original grapheme limit can exceed 64 KiB
        // in UTF-8 and should still use the original Markdown projection.
        let archived = "🧪".repeat(18_000);
        let existing = execute(&mut engine, "codex_reply_markdown", &archived).unwrap();
        assert_eq!(existing.markdown.blocks[0].runs[0].text, archived);
    }

    #[test]
    fn markdown_and_plain_paste_are_read_only_and_have_complete_json_defaults() {
        let dir = tempfile::tempdir().unwrap();
        let path = dir.path().join("hmos-development.sqlite");
        let mut e = Engine::open(&path).unwrap();
        let original = create(&mut e).cards.remove(0);
        assert_eq!(e.effect, "committed");
        let projected = e.execute(req(serde_json::json!({"action":"markdown","text":"## Preview😀\n\n**bold** [safe](https://example.com)"}))).unwrap();
        assert_eq!(projected.effect, "not_committed");
        assert!(
            projected.cards.is_empty() && projected.ids.is_empty() && projected.drafts.is_empty()
        );
        assert!(projected.paste_text.is_empty() && projected.receipt_revision.is_empty());
        let wire = serde_json::to_value(projected).unwrap();
        let block = &wire["markdown"]["blocks"][0];
        for key in [
            "kind",
            "runs",
            "level",
            "indent",
            "quote",
            "marker",
            "language",
            "rows",
            "alignments",
        ] {
            assert!(block.get(key).is_some(), "{key}");
        }
        for key in ["text", "bold", "italic", "strike", "code", "href", "image"] {
            assert!(block["runs"][0].get(key).is_some(), "{key}");
        }
        assert_eq!(block["level"], 2);
        assert_eq!(block["runs"][0]["text"], "Preview😀");
        let pasted = e.execute(req(serde_json::json!({"action":"paste_plain","section":"description","text":"A\tB\nC\tD"}))).unwrap();
        assert_eq!(pasted.effect, "not_committed");
        assert!(pasted.markdown.blocks.is_empty());
        assert_eq!(pasted.paste_text, "| A | B |\n| --- | --- |\n| C | D |");
        for invalid in [
            serde_json::json!({"action":"markdown","text":"😀".repeat(20_001)}),
            serde_json::json!({"action":"paste_plain","section":"description","text":"A\tB\n".repeat(501)}),
            serde_json::json!({"action":"paste_plain","section":"unknown","text":"x"}),
        ] {
            assert!(e.execute(req(invalid)).is_err());
            assert_eq!(e.effect, "not_committed");
        }
        assert_eq!(e.cards().unwrap()[0].source, original.source);
        let business = serde_json::to_value(
            e.execute(req(serde_json::json!({"action":"list"})))
                .unwrap(),
        )
        .unwrap();
        assert_eq!(business["markdown"], serde_json::json!({"blocks":[]}));
        assert_eq!(business["paste_text"], "");
        assert_eq!(
            serde_json::to_value(Reply::failure("test".into())).unwrap()["markdown"],
            serde_json::json!({"blocks":[]})
        );
        e.host.store_local().integrity_check().unwrap();
        drop(e);
        let reopened = Engine::open(&path).unwrap();
        assert_eq!(reopened.cards().unwrap()[0].source, original.source);
    }
    #[test]
    fn delete_undo_window_and_failed_restore_preserve_the_original() {
        let dir = tempfile::tempdir().unwrap();
        let mut e = Engine::open(&dir.path().join("hmos-development.sqlite")).unwrap();
        let original = create(&mut e);
        let deleted = e.execute(req(serde_json::json!({"action":"delete","operation":"delete","id":"c1","source":original.cards[0].source,"now_ms":"1000"}))).unwrap();
        assert!(deleted.cards[0].deleted);
        assert!(e.execute(req(serde_json::json!({"action":"restore","operation":"expired","id":"c1","source":deleted.cards[0].source,"now_ms":"9000"}))).is_err());
        assert_eq!(e.effect, "not_committed");
        assert_eq!(e.cards().unwrap()[0].source, deleted.cards[0].source);
        let restored = e.execute(req(serde_json::json!({"action":"restore","operation":"undo","id":"c1","source":deleted.cards[0].source,"now_ms":"8999"}))).unwrap();
        assert!(!restored.cards[0].deleted);
        e.host.store_local().integrity_check().unwrap();
    }
}
