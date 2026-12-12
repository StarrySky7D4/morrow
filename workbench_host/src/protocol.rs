//! Private binary UI transport. The child process and all paths are selected by
//! the trusted Flutter host; plugins receive only the registered business task.
use crate::{Result, Workbench, WorkbenchState, host_capnp as wire};
use capnp::{
    message::{Builder, ReaderOptions},
    serialize,
};
use morrow_workbench_plugin::{Action, Response, codec};
use sha2::{Digest, Sha256};
use zeroize::{Zeroize, Zeroizing};
#[cfg(not(target_arch = "wasm32"))]
#[path = "blob_history_delivery_protocol.rs"]
mod blob_history_delivery;
#[cfg(not(target_arch = "wasm32"))]
#[path = "blob_plan_protocol.rs"]
mod blob_plan;
#[cfg(not(target_arch = "wasm32"))]
#[path = "blob_upload_protocol.rs"]
mod blob_upload;
#[cfg(not(target_arch = "wasm32"))]
#[path = "channel_task_protocol.rs"]
mod channel_task;
#[cfg(windows)]
#[path = "directory_task_protocol.rs"]
mod directory_task;
#[path = "file_task_protocol.rs"]
#[cfg(not(target_arch = "wasm32"))]
mod file_task;
#[cfg(windows)]
#[path = "fs_watch_protocol.rs"]
mod fs_watch;
#[cfg(windows)]
#[path = "guest_mutation_protocol.rs"]
mod guest_mutation;
#[cfg(windows)]
#[path = "mutation_task_protocol.rs"]
mod mutation_task;
#[cfg(windows)]
#[path = "oauth_protocol.rs"]
mod oauth;
#[path = "service_run_protocol.rs"]
#[cfg(not(target_arch = "wasm32"))]
mod service_run;
pub fn digest() -> [u8; 32] {
    crate::host_protocol_digest()
}

fn text(v: capnp::Result<capnp::text::Reader<'_>>) -> Result<String> {
    Ok(v?.to_str()?.to_owned())
}
#[cfg(not(target_arch = "wasm32"))]
fn io_error(value: std::result::Result<(), morrow_plugin_runtime::io_jobs::JobError>) -> u16 {
    use morrow_plugin_runtime::io_jobs::JobError::*;
    match value {
        Ok(()) => 0,
        Err(InvalidOptions) => 1,
        Err(Busy) => 2,
        Err(Closed) => 3,
        Err(Unavailable) => 4,
        Err(Consumed) => 5,
        Err(ReadBound) => 6,
        Err(Limit) => 7,
        Err(Spawn) => 8,
        Err(Disconnect) => 9,
    }
}
#[cfg(not(target_arch = "wasm32"))]
fn io_state_reply(
    value: &crate::io_tasks::Snapshot,
    submission: Option<[u8; 32]>,
    mut out: wire::io_state::Builder<'_>,
) {
    use crate::io_tasks::StoragePhase;
    use morrow_plugin_runtime::io_jobs::Poll;
    if let Some(key) = value.key {
        out.set_key(key.as_bytes());
    }
    if let Some(submission) = submission {
        out.set_submission(&submission);
    }
    out.set_storage(match value.storage {
        StoragePhase::Local => 0,
        StoragePhase::Running => 1,
        StoragePhase::Stopping => 2,
        StoragePhase::Reclaimed => 3,
        StoragePhase::RecoveryRequired => 4,
        StoragePhase::Unavailable => 5,
    });
    out.set_delivery(match value.delivery {
        None => 0,
        Some(Poll::Pending) => 1,
        Some(Poll::Ready) => 2,
        Some(Poll::Consumed) => 3,
        Some(Poll::Unavailable) => 4,
    });
    if let Some(exit) = value.exit {
        out.set_has_exit(true);
        out.set_execution(io_error(exit.execution));
        out.set_disconnect(io_error(exit.disconnect));
        out.set_maintenance(io_error(exit.maintenance));
    }
}
#[cfg(not(target_arch = "wasm32"))]
fn io_result_reply(
    value: &morrow_plugin_runtime::io_jobs::JobReport,
    mut out: wire::io_result::Builder<'_>,
) -> Result<()> {
    use morrow_plugin_runtime::Fault;
    out.set_present(true);
    out.set_cancelled(value.cancelled);
    out.set_unknown(value.unknown);
    out.set_calls(value.calls);
    out.set_charged_bytes(value.bytes);
    match &value.task.execution.outcome {
        Ok(code) => out.set_exit_code(*code),
        Err(fault) => out.set_execution_fault(match fault {
            Fault::TaskProtocol => 1,
            Fault::Deadline => 2,
            Fault::PackageBinding => 3,
            Fault::InactiveConnection => 4,
            Fault::InvalidModule => 5,
            Fault::UnsupportedAbi => 6,
            Fault::Limits => 7,
            Fault::Cancelled => 8,
            Fault::Trap => 9,
        }),
    }
    if let Some(http) = &value.http_response {
        http_outcome_reply(http, out)?;
    }
    Ok(())
}

#[cfg(not(target_arch = "wasm32"))]
fn http_outcome_reply(http: &morrow_core::io::HttpOutcome, mut out: wire::io_result::Builder<'_>) -> Result<()> {
    out.set_has_http(true);
    out.set_status(http.status as u16);
    out.set_http_status(http.http_status);
    out.set_body(&http.body);
    let mut headers = out.init_headers(http.headers.len().try_into()?);
    for (i, h) in http.headers.iter().enumerate() {
        let mut item = headers.reborrow().get(i as u32);
        item.set_name(h.name.as_str());
        item.set_value(&h.value);
    }
    Ok(())
}

#[cfg(not(target_arch = "wasm32"))]
fn http_start_request(r: wire::request::Reader<'_>) -> Result<crate::http_tasks::HttpStart> {
    let h = r.get_http_start()?;
    let headers = h.get_headers()?;
    if headers.len() > 64 {
        return Err("HTTP header count".into());
    }
    Ok(crate::http_tasks::HttpStart {
        submission: h.get_submission()?.try_into()?,
        endpoint: h.get_endpoint()?.try_into()?,
        endpoint_revision: h.get_endpoint_revision(),
        package_digest: h.get_package_digest()?.try_into()?,
        registry_revision: h.get_registry_revision(),
        method: text(h.get_method())?,
        target: text(h.get_target())?,
        headers: headers.iter().map(|v| {
            Ok(morrow_core::io::Header {
                name: text(v.get_name())?,
                value: v.get_value()?.to_vec(),
            })
        }).collect::<Result<_>>()?,
        body: h.get_body()?.to_vec(),
        timeout_ms: u64::from(h.get_timeout_ms()),
    })
}
trait ResponseTarget {
    fn response_budget(&self, _action: wire::Action) -> usize {
        128 * 1024
    }
    fn dispatch(
        &mut self,
        request: wire::request::Reader<'_>,
        out: wire::response::Builder<'_>,
    ) -> Result<()>;
    fn writable(&self) -> bool;
    fn warning(&self) -> Option<&str>;
    #[cfg(windows)]
    fn record_page_status(
        &self,
        request: wire::request::Reader<'_>,
    ) -> Option<crate::content_api::PageStatus> {
        // StateSlot can supply a different warning than its local owner.
        // Capture the outer status after reclaim, before borrowing the owner.
        // Staged requests select their own kind only once the frame is complete.
        let possible = matches!(request.get_action(), Ok(wire::Action::CommandFrameFinish))
            || crate::content_api::wants_page_records(request);
        possible.then(|| crate::content_api::PageStatus {
            read_only: !self.writable(),
            warning: self.warning().map(str::to_owned),
        })
    }
}

pub fn respond(host: &mut Workbench, bytes: &[u8]) -> Result<Vec<u8>> {
    #[cfg(not(target_arch = "wasm32"))]
    {
        if bytes.starts_with(crate::agent_task_discovery::MAGIC) {
            return crate::agent_task_discovery::respond(host, bytes);
        }
        if bytes.starts_with(crate::agent_product_control::MAGIC) {
            return crate::agent_product_control::respond(host, bytes);
        }
        if bytes.starts_with(morrow_agent_catalog_admin_v1::MAGIC) {
            return crate::agent_catalog::respond(host, bytes);
        }
        respond_target(host, bytes)
    }
    #[cfg(target_arch = "wasm32")]
    {
        respond_state(&mut host.state, bytes)
    }
}

/// Android admits the device-local card and studio routes. Guest tasks run in
/// the isolated executor and the audited owner remains the only writer.
#[cfg(target_os = "android")]
pub fn respond_android_preview(
    host: &mut Workbench,
    bytes: &[u8],
    draft_cache: &std::path::Path,
) -> Result<Vec<u8>> {
    struct AndroidPreview<'a>(&'a mut Workbench, &'a std::path::Path);
    impl ResponseTarget for AndroidPreview<'_> {
        fn response_budget(&self, action: wire::Action) -> usize {
            self.0.response_budget(action)
        }
        fn writable(&self) -> bool {
            self.0.writable()
        }
        fn warning(&self) -> Option<&str> {
            self.0.maintenance_warning()
        }
        fn dispatch(
            &mut self,
            request: wire::request::Reader<'_>,
            response: wire::response::Builder<'_>,
        ) -> Result<()> {
            let action = request.get_action()?;
            let selected = text(request.get_selected_path())?;
            if crate::editor_draft_api::is_action(action)
                || crate::editor_draft_staging_api::is_action(action)
            {
                android_draft_path(action, &selected, self.1)?;
                self.0.dispatch(request, response)?;
                if requires_writable_state(action) {
                    let _ = self.0.local_state_mut()?.host.flush_pending();
                }
                return Ok(());
            }
            if !selected.is_empty() {
                return Err("Android workbench only uses app-owned draft file paths".into());
            }
            match action {
                wire::Action::HttpStart
                | wire::Action::IoStatus
                | wire::Action::IoPoll
                | wire::Action::IoRead
                | wire::Action::IoCancel
                | wire::Action::IoAcknowledge => android_http_reply(self.0, request, response),
                wire::Action::PluginCatalog => {
                    let expected = request.get_catalog_revision_bound().then_some(request.get_revision());
                    plugin_catalog_reply(
                        self.0.android_codex_catalog(&text(request.get_cursor())?, expected)?,
                        response,
                    );
                    Ok(())
                }
                wire::Action::PluginTransform => {
                    let output = self.0.run_android_codex_transform(
                        &text(request.get_id())?,
                        request.get_sha256()?,
                        request.get_revision(),
                        morrow_core::task::Transform {
                            handler: text(request.get_handler())?,
                            input_type: text(request.get_input_type())?,
                            output_type: text(request.get_output_type())?,
                            input: request.get_payload()?.to_vec(),
                        },
                    )?;
                    let mut response = response;
                    response.set_payload(&output);
                    Ok(())
                }
                wire::Action::Read
                | wire::Action::PageVersioned
                | wire::Action::ReadVersioned
                | wire::Action::PlanTasksMigration
                | wire::Action::OpenCaptureScope
                | wire::Action::CloseCaptureScope
                | wire::Action::BeginCaptureUpload
                | wire::Action::AppendCaptureUpload
                | wire::Action::AbortCaptureUpload
                | wire::Action::FinishPaste
                | wire::Action::InspectEditorRecoveries
                | wire::Action::InspectEditorCommit
                | wire::Action::PluginState
                | wire::Action::ReadPreferences
                | wire::Action::PendingPreferences
                | wire::Action::ReadPreferencesPart
                | wire::Action::AbortPreferences
                | wire::Action::ReadUiLocale
                | wire::Action::ReadUiFont
                | wire::Action::CredentialPage
                | wire::Action::EndpointPage
                | wire::Action::Capture
                | wire::Action::Service => self.0.dispatch(request, response),
                wire::Action::Mutate
                | wire::Action::MigrateTasks
                | wire::Action::EditTasks
                | wire::Action::EditCard
                | wire::Action::FinishCapturedSave
                | wire::Action::FinishCapturedCard
                | wire::Action::CredentialSave
                | wire::Action::CredentialDisable
                | wire::Action::EndpointSave
                | wire::Action::EndpointDisable
                | wire::Action::ResumeEditorRecovery
                | wire::Action::AcknowledgeEditorRecovery
                | wire::Action::AbandonEditorRecovery => {
                    if matches!(action, wire::Action::EndpointSave | wire::Action::EndpointDisable
                        | wire::Action::CredentialSave | wire::Action::CredentialDisable) {
                        self.0.android_http.require_idle()?;
                    }
                    self.0.dispatch(request, response)?;
                    // A committed operation remains committed if sealing needs retry.
                    let _ = self.0.local_state_mut()?.host.flush_pending();
                    Ok(())
                }
                _ => Err("Android 工作台暂不支持此操作。".into()),
            }
        }
    }
    respond_target(&mut AndroidPreview(host, draft_cache), bytes)
}

#[cfg(target_os = "android")]
fn android_http_reply(
    host: &mut Workbench,
    request: wire::request::Reader<'_>,
    mut out: wire::response::Builder<'_>,
) -> Result<()> {
    let action = request.get_action()?;
    match action {
        wire::Action::HttpStart => host.start_android_http(http_start_request(request)?)?,
        wire::Action::IoStatus => {}
        _ => {
            let key = crate::io_tasks::TaskKey::from_bytes(request.get_io_key()?)?;
            match action {
                wire::Action::IoPoll => {
                    let offset = (request.get_operation()?.to_str()? == "morrow.sse.preview.v1")
                        .then(|| request.get_offset().try_into())
                        .transpose()?;
                    let preview = host.android_http.poll(key, offset)?;
                    if !preview.is_empty() {
                        out.set_payload(&preview);
                    }
                }
                wire::Action::IoRead => {
                    if let Some((outcome, cancelled)) = host.android_http.read(key)? {
                        let mut result = out.reborrow().init_io_result();
                        result.set_present(true);
                        result.set_cancelled(cancelled);
                        result.set_unknown(outcome.is_none());
                        result.set_calls(1);
                        if let Some(outcome) = &outcome {
                            http_outcome_reply(outcome, result)?;
                        }
                    }
                }
                wire::Action::IoCancel => host.android_http.cancel(key)?,
                wire::Action::IoAcknowledge => host.android_http.acknowledge(key)?,
                _ => return Err("Android HTTP scheduler action unavailable".into()),
            }
        }
    }
    let (state, submission) = host.android_http.status();
    io_state_reply(&state, submission, out.init_io_state());
    Ok(())
}

#[cfg(target_os = "android")]
fn android_draft_path(
    action: wire::Action,
    selected: &str,
    cache: &std::path::Path,
) -> Result<()> {
    use wire::Action;
    let input = matches!(action, Action::ImportEditorDraftAsset | Action::CompleteEditorDraftImport);
    let output = matches!(
        action,
        Action::ExportEditorDraftAsset | Action::ExportEditorDraftCapture
            | Action::ExportEditorDraftImport | Action::ExportEditorDraftHistory
    );
    // A repeated Complete may use the original confirmed import without a file.
    if selected.is_empty() && !output && action != Action::ImportEditorDraftAsset {
        return Ok(());
    }
    let path = std::path::Path::new(selected);
    if (!input && !output) || !path.is_absolute() || path.parent() != Some(cache) {
        return Err("Android draft file is outside its private cache".into());
    }
    if input && (path.canonicalize()? != path || !path.is_file()) {
        return Err("Android draft input is not a private cached file".into());
    }
    // Output routes create their target exclusively. A pre-existing file or
    // symlink cannot redirect or replace content.
    Ok(())
}

/// A draft selection is scoped to this one control request. Its bytes never
/// enter the control frame, an operating-system path or a global file table.
#[cfg(target_arch = "wasm32")]
pub enum DraftDevice<'a> {
    Input(u64, &'a mut dyn std::io::Read),
    Output(&'a mut dyn std::io::Write),
}

#[cfg(target_arch = "wasm32")]
pub fn respond_draft_device(
    host: &mut Workbench,
    frame: &[u8],
    token: &str,
    device: DraftDevice<'_>,
) -> Result<Vec<u8>> {
    struct DraftTarget<'a, 'b> {
        state: &'a mut WorkbenchState,
        token: &'a str,
        device: Option<DraftDevice<'b>>,
    }
    impl ResponseTarget for DraftTarget<'_, '_> {
        fn writable(&self) -> bool {
            self.state.writable()
        }
        fn warning(&self) -> Option<&str> {
            self.state.maintenance_warning()
        }
        fn dispatch(
            &mut self,
            r: wire::request::Reader<'_>,
            out: wire::response::Builder<'_>,
        ) -> Result<()> {
            let device = self.device.take().ok_or("draft selection already consumed")?;
            if !self.token.starts_with("draft-blob-")
                || self.token.len() != 47
                || !self.token.bytes().all(|b| b.is_ascii_alphanumeric() || b == b'-')
                || text(r.get_selected_path())? != self.token
                || !matches!(
                    (r.get_action()?, &device),
                    (wire::Action::CompleteEditorDraftImport, DraftDevice::Input(..))
                        | (wire::Action::ExportEditorDraftImport, DraftDevice::Output(_))
                )
            {
                return Err("invalid draft device selection".into());
            }
            crate::editor_draft_staging_api::handle_selected(self.state, r, out, Some(device))
        }
    }
    respond_target(
        &mut DraftTarget {
            state: host.local_state_mut()?,
            token,
            device: Some(device),
        },
        frame,
    )
}

/// The selected device Blob is separate from the bounded control frame.
/// Reuse the normal reply/error envelope and the authoritative registry owner.
pub fn respond_theme_package(
    host: &mut Workbench,
    frame: &[u8],
    archive: Result<Vec<u8>>,
) -> Result<Vec<u8>> {
    struct ThemeTarget<'a> {
        state: &'a mut WorkbenchState,
        archive: Option<Result<Vec<u8>>>,
    }
    impl ResponseTarget for ThemeTarget<'_> {
        fn writable(&self) -> bool {
            self.state.writable()
        }
        fn warning(&self) -> Option<&str> {
            self.state.maintenance_warning()
        }
        fn dispatch(
            &mut self,
            r: wire::request::Reader<'_>,
            mut out: wire::response::Builder<'_>,
        ) -> Result<()> {
            let action = r.get_action()?;
            if !matches!(
                action,
                wire::Action::PluginInspect | wire::Action::PluginImport
            ) || !text(r.get_selected_path())?.is_empty()
                || !r.get_payload()?.is_empty()
            {
                return Err("invalid theme package request".into());
            }
            let archive = self
                .archive
                .take()
                .ok_or("theme request already consumed")??;
            if archive.is_empty() || archive.len() > morrow_core::plugin_package::MAX_PACKAGE_BYTES
            {
                return Err("theme package size limit".into());
            }
            let package = morrow_core::plugin_package::Package::decode(&archive)?;
            crate::plugin_catalog::validate_browser_theme(&package)?;
            match action {
                wire::Action::PluginInspect => {
                    plugin_catalog_reply(
                        self.state.inspect_plugin_bytes(&archive)?,
                        out.reborrow(),
                    );
                }
                wire::Action::PluginImport => {
                    self.state
                        .import_plugin_bytes(&archive, r.get_sha256()?, r.get_revision())?;
                }
                _ => unreachable!(),
            }
            Ok(())
        }
    }
    respond_target(
        &mut ThemeTarget {
            state: host.local_state_mut()?,
            archive: Some(archive),
        },
        frame,
    )
}

/// The original owner executes business commands while a worker holds it.
/// Scheduler commands are unavailable here, including nested HttpStart.
pub(crate) fn respond_state(host: &mut WorkbenchState, bytes: &[u8]) -> Result<Vec<u8>> {
    #[cfg(not(target_arch = "wasm32"))]
    if bytes.starts_with(crate::agent_task_discovery::MAGIC) {
        return Err("private Agent observation requires the direct native UI lane".into());
    }
    if bytes.starts_with(crate::agent_product_control::MAGIC) {
        return Err("private product session control requires the direct native UI lane".into());
    }
    #[cfg(not(target_arch = "wasm32"))]
    if bytes.starts_with(morrow_agent_catalog_admin_v1::MAGIC) {
        // Agent administration is trusted UI only, never nested guest/service business.
        return Err("agent administration requires the direct native UI lane".into());
    }
    respond_target(host, bytes)
}

pub(crate) fn is_service_run_action(action: wire::Action) -> bool {
    matches!(
        action,
        wire::Action::ServiceRunStart
            | wire::Action::ServiceRunStatus
            | wire::Action::CommandSubmit
            | wire::Action::CommandStatus
            | wire::Action::CommandRead
            | wire::Action::CommandCancel
    )
}

pub(crate) fn is_service_admin_action(action: wire::Action) -> bool {
    matches!(
        action,
        wire::Action::ServiceConfigPage
            | wire::Action::ServiceConfigSave
            | wire::Action::ServiceConfigDisable
            | wire::Action::ServiceAuthorityPage
            | wire::Action::ServiceAuthenticationIssue
            | wire::Action::ServiceAuthorityDisable
            | wire::Action::ServicePublicationSave
            | wire::Action::ServiceTlsInspect
            | wire::Action::TlsIdentityPage
            | wire::Action::TlsIdentitySave
            | wire::Action::TlsIdentityDisable
    )
}

#[cfg(all(test, windows))]
#[path = "directory_picker_tests.rs"]
mod directory_picker_tests;

fn is_scheduler_action(action: wire::Action) -> bool {
    is_history_delivery_action(action)
        || is_service_run_action(action)
        || matches!(
            action,
            wire::Action::FsWatchStart | wire::Action::FsWatchStatus | wire::Action::FsWatchRead
        )
        || matches!(
            action,
            wire::Action::BlobPlanStart
                | wire::Action::BlobPlanStatus
                | wire::Action::BlobPlanRead
                | wire::Action::BlobPlanCancel
                | wire::Action::BlobPlanAcknowledge
                | wire::Action::BlobPlanApprove
                | wire::Action::BlobPlanDiscover
        )
        || matches!(
            action,
            wire::Action::BlobUploadStart
                | wire::Action::BlobUploadStatus
                | wire::Action::BlobUploadRead
                | wire::Action::BlobUploadInspect
                | wire::Action::BlobUploadConfirm
                | wire::Action::BlobUploadHistoryList
                | wire::Action::BlobUploadHistoryInspect
                | wire::Action::BlobUploadMetadataReview
                | wire::Action::BlobUploadMetadataComplete
        )
        || matches!(
            action,
            wire::Action::MutationDiscover
                | wire::Action::MutationReconcile
                | wire::Action::MutationStart
                | wire::Action::MutationSubmit
                | wire::Action::MutationStatus
                | wire::Action::MutationRead
                | wire::Action::MutationCancelCommand
                | wire::Action::GuestMutationStart
                | wire::Action::GuestMutationSubmit
                | wire::Action::GuestMutationStatus
                | wire::Action::GuestMutationRead
                | wire::Action::GuestMutationCancelCommand
                | wire::Action::FileStart
                | wire::Action::FileChunk
                | wire::Action::FileFinish
                | wire::Action::FileRead
                | wire::Action::DirectoryPick
                | wire::Action::DirectoryStart
                | wire::Action::DirectoryRead
                | wire::Action::DirectoryRunGuest
                | wire::Action::DirectoryReadGuest
                | wire::Action::DirectoryFinish
                | wire::Action::HttpStart
                | wire::Action::IoStatus
                | wire::Action::IoPoll
                | wire::Action::IoRead
                | wire::Action::IoCancel
                | wire::Action::IoRepair
                | wire::Action::IoAcknowledge
        )
}

#[cfg(not(target_arch = "wasm32"))]
fn requires_writable_state(action: wire::Action) -> bool {
    // These routes previously borrowed only &WorkbenchState. Administrative pages and
    // preference downloads mutate authority/transfer state and intentionally stay gated.
    !matches!(
        action,
        wire::Action::Read
            | wire::Action::InspectEditorRecoveries
            | wire::Action::InspectEditorCommit
            | wire::Action::ReadEditorDraft
            | wire::Action::ReadEditorDraftPart
            | wire::Action::AbortEditorDraftTransfer
            | wire::Action::ListEditorDrafts
            | wire::Action::ExportEditorDraftAsset
            | wire::Action::ExportEditorDraftCapture
            | wire::Action::InspectEditorDraftImport
            | wire::Action::ListEditorDraftImports
            | wire::Action::ExportEditorDraftImport
            | wire::Action::InspectEditorDraftImportDecision
            | wire::Action::ListEditorDraftImportDecisions
            | wire::Action::ListEditorDraftImportDecisionScopes
            | wire::Action::ListEditorDraftLineages
            | wire::Action::InspectEditorDraftHandoffProposal
            | wire::Action::ListEditorDraftHandoffProposals
            | wire::Action::ReadVersioned
            | wire::Action::PageVersioned
            | wire::Action::Page
            | wire::Action::ExportFile
            | wire::Action::BackupSnapshot
            | wire::Action::BackupProtection
            | wire::Action::PluginCatalog
            | wire::Action::PluginInspect
            | wire::Action::ReadUiLocale
            | wire::Action::ReadUiFont
    )
}

#[cfg(not(target_arch = "wasm32"))]
impl ResponseTarget for Workbench {
    fn response_budget(&self, action: wire::Action) -> usize {
        if action == wire::Action::CommandRead {
            256 * 1024
        } else {
            128 * 1024
        }
    }
    fn writable(&self) -> bool {
        Workbench::writable(self)
    }
    fn warning(&self) -> Option<&str> {
        self.maintenance_warning()
    }
    fn dispatch(
        &mut self,
        r: wire::request::Reader<'_>,
        mut out: wire::response::Builder<'_>,
    ) -> Result<()> {
        let action = r.get_action()?;
        #[cfg(windows)]
        if action == wire::Action::OauthControl {
            return oauth::handle(self, r, out);
        }
        #[cfg(not(target_arch = "wasm32"))]
        if channel_task::is_action(action) {
            return channel_task::handle(self, r, out);
        }
        if is_command_frame(action) {
            return Err("frame staging requires the original owner command lane".into());
        }
        if is_history_delivery_action(action) {
            return blob_history_delivery::handle(self, r, out);
        }
        // History reads must not poll, join or persist the current live task.
        if blob_upload::is_history_action(action) || blob_upload::is_metadata_action(action) {
            return blob_upload::handle(self, r, out);
        }
        // Parse and validate first. Only an actually completed worker can return
        // the original state; malformed frames do not trigger recovery work.
        let _ = self.state.try_reclaim();
        if !is_scheduler_action(action) {
            #[cfg(windows)]
            let page_status = self.record_page_status(r);
            // Keep this gate outside service error redaction so Busy/RecoveryRequired survive.
            let state = if requires_writable_state(action) {
                self.local_state_mut()?
            } else {
                self.state.local_mut()?
            };
            return handle_business(
                state,
                r,
                out,
                #[cfg(windows)]
                page_status,
            );
        }
        if is_service_run_action(action) {
            return service_run::handle(self, r, out);
        }
        if matches!(
            action,
            wire::Action::BlobPlanStart
                | wire::Action::BlobPlanStatus
                | wire::Action::BlobPlanRead
                | wire::Action::BlobPlanCancel
                | wire::Action::BlobPlanAcknowledge
                | wire::Action::BlobPlanApprove
                | wire::Action::BlobPlanDiscover
        ) {
            return blob_plan::handle(self, r, out);
        }
        if matches!(
            action,
            wire::Action::FsWatchStart | wire::Action::FsWatchStatus | wire::Action::FsWatchRead
        ) {
            #[cfg(windows)]
            return fs_watch::handle(self, r, out);
            #[cfg(not(windows))]
            return Err("directory observation is unavailable on this platform".into());
        }
        if blob_upload::is_action(action) {
            return blob_upload::handle(self, r, out);
        }
        if matches!(
            action,
            wire::Action::DirectoryPick
                | wire::Action::DirectoryStart
                | wire::Action::DirectoryRead
                | wire::Action::DirectoryRunGuest
                | wire::Action::DirectoryReadGuest
                | wire::Action::DirectoryFinish
        ) {
            #[cfg(windows)]
            {
                return directory_task::handle(self, r, out);
            }
            #[cfg(not(windows))]
            {
                return Err("selected directories are unavailable on this platform".into());
            }
        }
        if matches!(
            action,
            wire::Action::FileStart
                | wire::Action::FileChunk
                | wire::Action::FileFinish
                | wire::Action::FileRead
        ) {
            return file_task::handle(self, r, out);
        }
        if matches!(
            action,
            wire::Action::MutationDiscover
                | wire::Action::MutationReconcile
                | wire::Action::MutationStart
                | wire::Action::MutationSubmit
                | wire::Action::MutationStatus
                | wire::Action::MutationRead
                | wire::Action::MutationCancelCommand
        ) {
            #[cfg(windows)]
            {
                return mutation_task::handle(self, r, out);
            }
            #[cfg(not(windows))]
            {
                return Err("file mutation adapter is unavailable on this platform".into());
            }
        }
        if matches!(
            action,
            wire::Action::GuestMutationStart
                | wire::Action::GuestMutationSubmit
                | wire::Action::GuestMutationStatus
                | wire::Action::GuestMutationRead
                | wire::Action::GuestMutationCancelCommand
        ) {
            #[cfg(windows)]
            {
                return guest_mutation::handle(self, r, out);
            }
            #[cfg(not(windows))]
            {
                return Err("guest mutation adapter is unavailable on this platform".into());
            }
        }
        let host = self;
        if action == wire::Action::HttpStart {
            host.local_state_mut()?;
        }
        match action {
            wire::Action::HttpStart => {
                host.start_http(http_start_request(r)?)?;
                io_state_reply(
                    &host.io_status(),
                    host.http_submission(),
                    out.reborrow().init_io_state(),
                );
            }
            wire::Action::IoStatus => {
                io_state_reply(
                    &host.io_status(),
                    host.http_submission(),
                    out.reborrow().init_io_state(),
                );
            }
            wire::Action::IoPoll
            | wire::Action::IoCancel
            | wire::Action::IoRepair
            | wire::Action::IoAcknowledge => {
                let key = crate::io_tasks::TaskKey::from_bytes(r.get_io_key()?)?;
                let status = match action {
                    wire::Action::IoCancel => host.cancel_io(key)?,
                    wire::Action::IoRepair => host.repair_io(key)?,
                    wire::Action::IoAcknowledge => {
                        host.acknowledge_io(key)?;
                        host.clear_sse_preview(key);
                        host.io_status()
                    }
                    _ => host.poll_io(key)?,
                };
                if action == wire::Action::IoPoll
                    && r.get_operation()?.to_str()? == "morrow.sse.preview.v1"
                {
                    out.set_payload(&host.sse_preview(key, r.get_offset().try_into()?));
                }
                io_state_reply(
                    &status,
                    host.http_submission(),
                    out.reborrow().init_io_state(),
                );
            }
            wire::Action::IoRead => {
                let key = crate::io_tasks::TaskKey::from_bytes(r.get_io_key()?)?;
                // Worker-owned reports are bounded; expose only the single HTTP
                // outcome, never duplicate guest completion or unbounded diagnostics.
                let report = host.read_io(key, 4 * 1024 * 1024)?;
                if let Some(report) = report {
                    io_result_reply(&report, out.reborrow().init_io_result())?;
                }
                io_state_reply(
                    &host.io_status(),
                    host.http_submission(),
                    out.reborrow().init_io_state(),
                );
            }
            _ => return Err("not a scheduler action".into()),
        }
        Ok(())
    }
}

impl ResponseTarget for WorkbenchState {
    fn writable(&self) -> bool {
        WorkbenchState::writable(self)
    }
    fn warning(&self) -> Option<&str> {
        self.maintenance_warning()
    }
    fn dispatch(
        &mut self,
        r: wire::request::Reader<'_>,
        out: wire::response::Builder<'_>,
    ) -> Result<()> {
        #[cfg(windows)]
        let page_status = self.record_page_status(r);
        handle_business(
            self,
            r,
            out,
            #[cfg(windows)]
            page_status,
        )
    }
}
// Explicitly compiled fault fixture only. No environment/run-ID switch or new wire capability.
#[cfg(all(windows, feature = "c28-qualified-startup-rpc-fault-fixture"))]
#[doc(hidden)]
#[derive(Default)]
pub struct QualifiedStartupRpcFault {
    consumed: bool,
}

#[cfg(all(windows, feature = "c28-qualified-startup-rpc-fault-fixture"))]
#[derive(Debug, PartialEq, Eq)]
struct QualifiedStartupRpcFixtureError;
#[cfg(all(windows, feature = "c28-qualified-startup-rpc-fault-fixture"))]
impl std::fmt::Display for QualifiedStartupRpcFixtureError {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        f.write_str("C28 qualified first PageVersioned RPC fixture failure")
    }
}
#[cfg(all(windows, feature = "c28-qualified-startup-rpc-fault-fixture"))]
impl std::error::Error for QualifiedStartupRpcFixtureError {}

#[cfg(all(windows, feature = "c28-qualified-startup-rpc-fault-fixture"))]
fn startup_rpc_fixture_before_dispatch(
    fault: Option<&mut QualifiedStartupRpcFault>,
    request: &wire::request::Reader<'_>,
) -> Result<()> {
    let Some(fault) = fault else {
        return Ok(());
    };
    if !fault.consumed
        && request.get_action()? == wire::Action::PageVersioned
        && request.get_limit() == 1
    {
        // Permanent before dispatch/error allocation/encoding or any later IO failure.
        fault.consumed = true;
        return Err(Box::new(QualifiedStartupRpcFixtureError));
    }
    Ok(())
}

#[cfg(all(windows, feature = "c28-qualified-startup-rpc-fault-fixture"))]
struct StartupRpcFixtureTarget<'a, T> {
    target: &'a mut T,
    fault: Option<&'a mut QualifiedStartupRpcFault>,
}
#[cfg(all(windows, feature = "c28-qualified-startup-rpc-fault-fixture"))]
impl<T: ResponseTarget> ResponseTarget for StartupRpcFixtureTarget<'_, T> {
    fn response_budget(&self, action: wire::Action) -> usize {
        self.target.response_budget(action)
    }
    fn writable(&self) -> bool {
        self.target.writable()
    }
    fn warning(&self) -> Option<&str> {
        self.target.warning()
    }
    fn dispatch(
        &mut self,
        request: wire::request::Reader<'_>,
        out: wire::response::Builder<'_>,
    ) -> Result<()> {
        // respond_target -> handle -> validated_request runs before this method.
        startup_rpc_fixture_before_dispatch(self.fault.as_deref_mut(), &request)?;
        self.target.dispatch(request, out)
    }
}
#[cfg(all(windows, feature = "c28-qualified-startup-rpc-fault-fixture"))]
fn respond_startup_rpc_fixture_target(
    target: &mut impl ResponseTarget,
    bytes: &[u8],
    fault: Option<&mut QualifiedStartupRpcFault>,
) -> Result<Vec<u8>> {
    respond_target(&mut StartupRpcFixtureTarget { target, fault }, bytes)
}

#[cfg(all(windows, feature = "c28-qualified-startup-rpc-fault-fixture"))]
fn route_qualified_startup_rpc<T>(
    target: &mut T,
    bytes: &[u8],
    fault: &mut QualifiedStartupRpcFault,
    original: impl FnOnce(&mut T, &[u8]) -> Result<Vec<u8>>,
    fixture: impl FnOnce(&mut T, &[u8], &mut QualifiedStartupRpcFault) -> Result<Vec<u8>>,
) -> Result<Vec<u8>> {
    // Keep the original private-lane dispatcher; never consume the RPC fault here.
    if bytes.starts_with(crate::agent_task_discovery::MAGIC)
        || bytes.starts_with(crate::agent_product_control::MAGIC)
        || bytes.starts_with(morrow_agent_catalog_admin_v1::MAGIC)
    {
        return original(target, bytes);
    }
    fixture(target, bytes, fault)
}

// Binary/lib visibility only, compiled out normally. The production call site is
// exclusively QualificationSlot::respond_startup_rpc_fixture after original-owner checking.
#[cfg(all(windows, feature = "c28-qualified-startup-rpc-fault-fixture"))]
#[doc(hidden)]
pub fn respond_qualified_startup_rpc_fixture(
    host: &mut Workbench,
    bytes: &[u8],
    fault: &mut QualifiedStartupRpcFault,
) -> Result<Vec<u8>> {
    route_qualified_startup_rpc(host, bytes, fault, respond, |host, bytes, fault| {
        respond_startup_rpc_fixture_target(host, bytes, Some(fault))
    })
}

fn respond_target(host: &mut impl ResponseTarget, bytes: &[u8]) -> Result<Vec<u8>> {
    let mut output = Builder::new_default();
    let mut response_budget = 128 * 1024;
    let failure = {
        let mut out = output.init_root::<wire::response::Builder>();
        out.set_version(1);
        out.set_digest(&digest());
        match handle(host, bytes, out.reborrow()) {
            Ok(budget) => {
                response_budget = budget;
                None
            }
            Err(error) => Some(error),
        }
    };
    if let Some(e) = failure {
        // Never serialize a partial success together with an error. In
        // particular, a one-time token must not survive in abandoned segments.
        wipe_sensitive_reply(&mut output)?;
        output = Builder::new_default();
        let mut out = output.init_root::<wire::response::Builder>();
        out.set_version(1);
        out.set_digest(&digest());
        #[cfg(not(target_arch = "wasm32"))]
        if let Some(access) = e.downcast_ref::<crate::io_tasks::AccessError>() {
            out.set_ui_code(match access {
                crate::io_tasks::AccessError::Busy => 110,
                crate::io_tasks::AccessError::RecoveryRequired => 111,
                crate::io_tasks::AccessError::OwnerUnavailable => 112,
                crate::io_tasks::AccessError::StaleTask => 113,
                crate::io_tasks::AccessError::UnacknowledgedTask => 114,
            });
        }
        #[cfg(not(target_arch = "wasm32"))]
        if let Some(prerequisite) = e.downcast_ref::<crate::channel_binding::Prerequisite>() {
            out.set_ui_code(prerequisite.ui_code());
        }
        if let Some(query) = e.downcast_ref::<crate::query_capture::QueryFailure>() {
            out.set_ui_code(match (query.capacity, query.terminal) {
                (true, true) => 101,
                (true, false) => 102,
                (false, true) => 100,
                (false, false) => 0,
            });
        }
        if e.downcast_ref::<crate::preferences_evidence::PreferencesRejected>()
            .is_some()
        {
            out.set_ui_code(120); // Validated rejection before preference submission.
        }
        if let Some(no_commit) = e.downcast_ref::<crate::tasks_content::VersionedNoCommit>() {
            // The marker is scoped to the exact direct edit request. A nested
            // command frame or any mismatched outer identity stays unknown.
            if let Ok(message) = validated_request(bytes, 128 * 1024)
                && let Ok(request) = message.get_root::<wire::request::Reader>()
                && matches!(
                    request.get_action(),
                    Ok(wire::Action::EditTasks | wire::Action::EditCard)
                )
                && text(request.get_id()).is_ok_and(|id| id == no_commit.card_id)
                && text(request.get_operation())
                    .is_ok_and(|operation| operation == no_commit.operation)
            {
                out.set_ui_code(crate::tasks_content::VERSIONED_NO_COMMIT_UI_CODE);
            }
        }
        out.set_error(e.to_string().as_str());
    }
    {
        let mut out = output.get_root::<wire::response::Builder>()?;
        out.set_read_only(!host.writable());
        if let Some(warning) = host.warning() {
            out.set_maintenance_warning(warning);
        }
    }
    // The CLI immediately takes ownership in another Zeroizing buffer. Keep
    // this intermediate owner protected too, including oversized replies.
    let mut bytes = Zeroizing::new(serialize::write_message_to_words(&output));
    wipe_sensitive_reply(&mut output)?;
    if bytes.len() > response_budget {
        // A fresh message contains neither partial payload nor hidden segments.
        // The request may already have executed; this is a delivery error only.
        let mut bounded = Builder::new_default();
        let mut error = bounded.init_root::<wire::response::Builder>();
        error.set_version(1);
        error.set_digest(&digest());
        error.set_read_only(!host.writable());
        error.set_error("response exceeds 128 KiB frame budget; no result delivered; verify any operation before retrying");
        return Ok(serialize::write_message_to_words(&bounded));
    }
    Ok(std::mem::take(&mut *bytes))
}
fn wipe_sensitive_reply(output: &mut Builder<capnp::message::HeapAllocator>) -> Result<()> {
    let mut out = output.get_root::<wire::response::Builder>()?;
    out.reborrow().get_issued_token()?.zeroize();
    // A nested business response can itself carry a one-time credential.
    out.reborrow().get_payload()?.zeroize();
    if out.has_blob_history_delivery_preview() {
        out.reborrow()
            .get_blob_history_delivery_preview()?
            .get_packet()?
            .zeroize();
    }
    if out.has_blob_history_delivery_receipt() {
        out.reborrow()
            .get_blob_history_delivery_receipt()?
            .get_output()?
            .zeroize();
    }
    if out.has_file_result() {
        out.reborrow().get_file_result()?.get_bytes()?.zeroize();
    }
    Ok(())
}
fn validated_request(
    bytes: &[u8],
    max_bytes: usize,
) -> Result<capnp::message::Reader<serialize::BufferSegments<&[u8]>>> {
    if bytes.is_empty() || bytes.len() > max_bytes {
        return Err("host frame budget".into());
    }
    // Borrow the caller-owned frame; do not copy plaintext credential input into
    // a second owned segment allocation. The native input owner wipes its frame.
    let mut remaining = bytes;
    let message = serialize::read_message_from_flat_slice(
        &mut remaining,
        ReaderOptions {
            traversal_limit_in_words: Some(32768),
            nesting_limit: 20,
        },
    )?;
    if !remaining.is_empty() {
        return Err("trailing host bytes".into());
    }
    let r = message.get_root::<wire::request::Reader>()?;
    if r.get_version() != 1 || r.get_digest()? != digest() {
        return Err("host contract mismatch".into());
    }
    let action = r.get_action()?;
    let has_delivery = r.has_blob_history_delivery_request()
        || r.has_blob_history_delivery_approval()
        || r.has_blob_history_delivery_key()
        || r.has_blob_history_delivery_request_id();
    if !is_history_delivery_action(action) && has_delivery {
        return Err("history delivery envelope on another action".into());
    }
    if is_history_delivery_action(action) {
        #[cfg(not(target_arch = "wasm32"))]
        blob_history_delivery::validate(r)?;
        #[cfg(target_arch = "wasm32")]
        return Err("history delivery requires the native original owner".into());
    }
    Ok(message)
}
fn is_history_delivery_action(action: wire::Action) -> bool {
    matches!(
        action,
        wire::Action::BlobHistoryDeliveryPrepare
            | wire::Action::BlobHistoryDeliveryPreview
            | wire::Action::BlobHistoryDeliveryApprove
            | wire::Action::BlobHistoryDeliveryRead
            | wire::Action::BlobHistoryDeliveryCancel
            | wire::Action::BlobHistoryDeliveryAcknowledge
            | wire::Action::BlobHistoryDeliveryDiscover
    )
}
fn is_command_frame(action: wire::Action) -> bool {
    matches!(
        action,
        wire::Action::CommandFrameBegin
            | wire::Action::CommandFrameAppend
            | wire::Action::CommandFrameFinish
            | wire::Action::CommandFrameAbort
    )
}
fn validate_command_frame(bytes: &[u8]) -> Result<()> {
    let message = validated_request(bytes, 64 * 1024)?;
    if is_scheduler_action(message.get_root::<wire::request::Reader>()?.get_action()?) {
        return Err("scheduler actions require the outer application".into());
    }
    Ok(())
}
fn handle(
    host: &mut impl ResponseTarget,
    bytes: &[u8],
    out: wire::response::Builder<'_>,
) -> Result<usize> {
    let message = validated_request(bytes, 128 * 1024)?;
    let r = message.get_root::<wire::request::Reader>()?;
    let budget = host.response_budget(r.get_action()?);
    host.dispatch(r, out)?;
    Ok(budget)
}

fn handle_business(
    host: &mut WorkbenchState,
    r: wire::request::Reader<'_>,
    mut out: wire::response::Builder<'_>,
    #[cfg(windows)] page_status: Option<crate::content_api::PageStatus>,
) -> Result<()> {
    let action = r.get_action()?;
    #[cfg(target_arch = "wasm32")]
    {
        if !text(r.get_selected_path())?.is_empty() {
            return Err("browser requests cannot name native file paths".into());
        }
        if matches!(
            action,
            wire::Action::ImportFile
                | wire::Action::ExportFile
                | wire::Action::ImportEditorDraftAsset
                | wire::Action::ExportEditorDraftAsset
                | wire::Action::ExportEditorDraftCapture
                | wire::Action::CompleteEditorDraftImport
                | wire::Action::ExportEditorDraftImport
        ) {
            return Err("device file transfer adapter is not connected".into());
        }
    }

    if matches!(
        action,
        wire::Action::ReadVersioned
            | wire::Action::PageVersioned
            | wire::Action::PlanTasksMigration
            | wire::Action::MigrateTasks
            | wire::Action::EditTasks
            | wire::Action::EditCard
            | wire::Action::QueryVersioned
    ) {
        if !text(r.get_capture_scope())?.is_empty() || !text(r.get_capture_parent())?.is_empty() {
            return Err(
                "versioned content does not accept incomplete editor capture metadata".into(),
            );
        }
        return crate::content_api::handle(
            host,
            r,
            out,
            #[cfg(windows)]
            page_status,
        );
    }
    if crate::editor_draft_staging_api::is_action(action) {
        return crate::editor_draft_staging_api::handle(host, r, out);
    }
    if crate::editor_draft_api::is_action(action) {
        return crate::editor_draft_api::handle(host, r, out);
    }
    // This owner already runs inside a worker; scheduling here would recursively move it.
    if is_scheduler_action(action) {
        return Err("scheduler actions require the outer application".into());
    }
    if is_command_frame(action) {
        let token = text(r.get_transfer())?;
        let now = crate::platform::Instant::now();
        match action {
            wire::Action::CommandFrameBegin => {
                host.command_frame
                    .begin(&token, r.get_total_length(), r.get_sha256()?, now)?;
                out.set_offset(0);
            }
            wire::Action::CommandFrameAppend => {
                out.set_offset(host.command_frame.append(
                    &token,
                    r.get_offset(),
                    r.get_payload()?,
                    now,
                )? as u64);
            }
            wire::Action::CommandFrameFinish => {
                let bytes =
                    host.command_frame
                        .take(&token, r.get_total_length(), r.get_sha256()?, now)?;
                let message = validated_request(&bytes, 128 * 1024)?;
                let inner = message.get_root::<wire::request::Reader>()?;
                let action = inner.get_action()?;
                if is_scheduler_action(action) || is_command_frame(action) {
                    return Err("nested scheduling or staging is forbidden".into());
                }
                #[cfg(windows)]
                let page_status =
                    page_status.filter(|_| crate::content_api::wants_page_records(inner));
                return handle_business(
                    host,
                    inner,
                    out,
                    #[cfg(windows)]
                    page_status,
                );
            }
            wire::Action::CommandFrameAbort => host.command_frame.abort(&token),
            _ => unreachable!(),
        }
        return Ok(());
    }
    let id = if is_service_admin_action(action) {
        String::new()
    } else {
        text(r.get_id())?
    };
    match action {
        wire::Action::ChannelPrepare
        | wire::Action::ChannelPrepareWithCompatibilityBudget
        | wire::Action::ChannelPrepareChanges
        | wire::Action::ChannelChangesCheckpoint
        | wire::Action::ChannelChangesWait
        | wire::Action::ChannelChangesWaitStatus
        | wire::Action::ChannelChangesWaitClaim
        | wire::Action::ChannelChangesWaitCancel
        | wire::Action::ChannelAppend
        | wire::Action::ChannelRun
        | wire::Action::ChannelStatus
        | wire::Action::ChannelClose
        | wire::Action::ChannelReadSent => {
            return Err(
                "local channel controls require the original protected native workbench actor"
                    .into(),
            );
        }
        #[cfg(target_arch = "wasm32")]
        wire::Action::ServiceConfigPage
        | wire::Action::ServiceConfigSave
        | wire::Action::ServiceConfigDisable
        | wire::Action::ServiceAuthorityPage
        | wire::Action::ServiceAuthenticationIssue
        | wire::Action::ServiceAuthorityDisable
        | wire::Action::ServicePublicationSave
        | wire::Action::ServiceTlsInspect
        | wire::Action::TlsIdentityPage
        | wire::Action::TlsIdentitySave
        | wire::Action::TlsIdentityDisable
        | wire::Action::EndpointPage
        | wire::Action::EndpointSave
        | wire::Action::EndpointDisable
        | wire::Action::CredentialPage
        | wire::Action::CredentialSave
        | wire::Action::CredentialDisable
        | wire::Action::BackupSnapshot
        | wire::Action::BackupProtection => {
            return Err("platform service adapter is not connected".into());
        }
        #[cfg(not(target_arch = "wasm32"))]
        wire::Action::ServiceConfigPage
        | wire::Action::ServiceConfigSave
        | wire::Action::ServiceConfigDisable
        | wire::Action::ServiceAuthorityPage
        | wire::Action::ServiceAuthenticationIssue
        | wire::Action::ServiceAuthorityDisable
        | wire::Action::ServicePublicationSave
        | wire::Action::ServiceTlsInspect
        | wire::Action::TlsIdentityPage
        | wire::Action::TlsIdentitySave
        | wire::Action::TlsIdentityDisable => {
            // Service errors can contain host paths. Expose no raw backend
            // details; the shared access gate above still preserves Busy codes.
            crate::service_protocol::handle(host, r, out.reborrow())
                .map_err(|_| "service administration request could not be completed")?;
        }
        wire::Action::MutationDiscover
        | wire::Action::MutationReconcile
        | wire::Action::MutationStart
        | wire::Action::MutationSubmit
        | wire::Action::MutationStatus
        | wire::Action::MutationRead
        | wire::Action::MutationCancelCommand
        | wire::Action::GuestMutationStart
        | wire::Action::GuestMutationSubmit
        | wire::Action::GuestMutationStatus
        | wire::Action::GuestMutationRead
        | wire::Action::GuestMutationCancelCommand
        | wire::Action::FileStart
        | wire::Action::FileChunk
        | wire::Action::FileFinish
        | wire::Action::FileRead
        | wire::Action::DirectoryPick
        | wire::Action::DirectoryStart
        | wire::Action::DirectoryRead
        | wire::Action::DirectoryRunGuest
        | wire::Action::DirectoryReadGuest
        | wire::Action::DirectoryFinish
        | wire::Action::HttpStart
        | wire::Action::IoStatus
        | wire::Action::IoPoll
        | wire::Action::IoRead
        | wire::Action::IoCancel
        | wire::Action::IoRepair
        | wire::Action::IoAcknowledge
        | wire::Action::ServiceRunStart
        | wire::Action::ServiceRunStatus
        | wire::Action::CommandSubmit
        | wire::Action::CommandStatus
        | wire::Action::CommandRead
        | wire::Action::BlobPlanStart
        | wire::Action::BlobPlanStatus
        | wire::Action::BlobPlanRead
        | wire::Action::BlobPlanCancel
        | wire::Action::BlobPlanAcknowledge
        | wire::Action::BlobPlanApprove
        | wire::Action::BlobPlanDiscover
        | wire::Action::FsWatchStart
        | wire::Action::FsWatchStatus
        | wire::Action::FsWatchRead
        | wire::Action::BlobUploadStart
        | wire::Action::BlobUploadStatus
        | wire::Action::BlobUploadRead
        | wire::Action::BlobUploadInspect
        | wire::Action::BlobUploadConfirm
        | wire::Action::BlobUploadHistoryList
        | wire::Action::BlobUploadHistoryInspect
        | wire::Action::BlobUploadMetadataReview
        | wire::Action::BlobUploadMetadataComplete
        | wire::Action::BlobHistoryDeliveryPrepare
        | wire::Action::BlobHistoryDeliveryPreview
        | wire::Action::BlobHistoryDeliveryApprove
        | wire::Action::BlobHistoryDeliveryRead
        | wire::Action::BlobHistoryDeliveryCancel
        | wire::Action::BlobHistoryDeliveryAcknowledge
        | wire::Action::BlobHistoryDeliveryDiscover
        | wire::Action::CommandCancel => {
            return Err("scheduler actions require the outer application".into());
        }
        #[cfg(not(target_arch = "wasm32"))]
        wire::Action::EndpointPage => {
            let page = host.endpoint_page(r.get_endpoint_cursor()?, r.get_endpoint_snapshot()?)?;
            out.set_endpoint_snapshot(&page.snapshot);
            out.set_endpoint_cursor(page.next.as_ref().map_or(&[], |v| v.as_slice()));
            let mut entries = out.reborrow().init_endpoints(page.entries.len() as u32);
            for (i, entry) in page.entries.iter().enumerate() {
                endpoint_reply(entry, entries.reborrow().get(i as u32))?;
            }
        }
        #[cfg(not(target_arch = "wasm32"))]
        wire::Action::EndpointSave => {
            let entry = host.save_endpoint(crate::endpoint_control::EndpointUpdate {
                reference: r.get_endpoint_reference()?.to_vec(),
                expected_revision: r.get_revision(),
                registry_revision: r.get_endpoint_registry_revision(),
                lifetime_days: r.get_endpoint_days(),
                policy: endpoint_policy(r.get_endpoint_policy()?)?,
            })?;
            endpoint_reply(&entry, out.reborrow().init_endpoints(1).get(0))?;
        }
        #[cfg(not(target_arch = "wasm32"))]
        wire::Action::EndpointDisable => {
            let entry = host.disable_endpoint(r.get_endpoint_reference()?, r.get_revision())?;
            endpoint_reply(&entry, out.reborrow().init_endpoints(1).get(0))?;
        }
        #[cfg(not(target_arch = "wasm32"))]
        wire::Action::CredentialPage => {
            let page =
                host.credential_page(r.get_credential_cursor()?, r.get_credential_snapshot()?)?;
            out.set_credential_snapshot(&page.snapshot);
            out.set_credential_cursor(page.next.as_ref().map_or(&[], |v| v.as_slice()));
            let mut entries = out.reborrow().init_credentials(page.entries.len() as u32);
            for (i, entry) in page.entries.iter().enumerate() {
                credential_reply(entry, entries.reborrow().get(i as u32));
            }
        }
        #[cfg(not(target_arch = "wasm32"))]
        wire::Action::CredentialSave => {
            let entry = host.save_credential(
                r.get_credential_reference()?,
                r.get_revision(),
                r.get_credential_header()?.to_str()?,
                r.get_credential_secret()?.to_str()?,
                r.get_credential_days(),
            )?;
            credential_reply(&entry, out.reborrow().init_credentials(1).get(0));
        }
        #[cfg(not(target_arch = "wasm32"))]
        wire::Action::CredentialDisable => {
            let entry = host.disable_credential(r.get_credential_reference()?, r.get_revision())?;
            credential_reply(&entry, out.reborrow().init_credentials(1).get(0));
        }
        wire::Action::PluginCatalog => {
            let expected = r.get_catalog_revision_bound().then_some(r.get_revision());
            plugin_catalog_reply(
                host.catalog_page(&text(r.get_cursor())?, expected)?,
                out.reborrow(),
            );
        }
        wire::Action::ReadUiFont | wire::Action::SaveUiFont => {
            let (font, revision) = if action == wire::Action::SaveUiFont {
                let value = r.get_ui_font()?;
                let font = crate::ui_preferences::FontPreference {
                    family: text(value.get_family())?,
                    asset: text(value.get_asset())?,
                    name: text(value.get_name())?,
                };
                let revision =
                    host.save_ui_font(&text(r.get_operation())?, r.get_revision(), &font)?;
                (font, revision)
            } else {
                host.read_ui_font()?
            };
            out.set_revision(revision);
            let mut value = out.reborrow().init_ui_font();
            value.set_family(&font.family);
            value.set_asset(&font.asset);
            value.set_name(&font.name);
        }
        wire::Action::ReadUiLocale => {
            let (locale, revision) = host.read_ui_locale()?;
            out.set_payload(locale.as_bytes());
            out.set_revision(revision);
        }
        wire::Action::SaveUiLocale => {
            let locale = std::str::from_utf8(r.get_payload()?)?;
            let revision =
                host.save_ui_locale(&text(r.get_operation())?, r.get_revision(), locale)?;
            out.set_payload(locale.as_bytes());
            out.set_revision(revision);
        }
        wire::Action::PluginInspect => {
            #[cfg(not(target_arch = "wasm32"))]
            let page = host.inspect_plugin(std::path::Path::new(&text(r.get_selected_path())?))?;
            #[cfg(target_arch = "wasm32")]
            let page = host.inspect_plugin_bytes(r.get_payload()?)?;
            plugin_catalog_reply(page, out.reborrow());
        }
        wire::Action::PluginImport => {
            #[cfg(target_arch = "wasm32")]
            host.import_plugin_bytes(r.get_payload()?, r.get_sha256()?, r.get_revision())?;
            #[cfg(not(target_arch = "wasm32"))]
            host.import_plugin(
                std::path::Path::new(&text(r.get_selected_path())?),
                r.get_sha256()?,
                r.get_revision(),
            )?;
        }
        wire::Action::PluginApprove => {
            if r.get_limit() > 1 {
                return Err("invalid enable decision".into());
            }
            let values = r.get_approved_capabilities()?;
            if values.len() > 7 {
                return Err("capability decision budget".into());
            }
            let approved = values.iter().map(text).collect::<Result<Vec<_>>>()?;
            host.configure_external(
                &id,
                r.get_sha256()?,
                r.get_revision(),
                &approved,
                r.get_limit() == 1,
            )?;
        }
        wire::Action::PluginApproveFsWatch => {
            #[cfg(windows)]
            host.configure_external_fs_watch(
                &id,
                r.get_sha256()?,
                r.get_revision(),
                r.get_fs_watch_approved(),
            )?;
            #[cfg(not(windows))]
            return Err("directory observation is unavailable on this platform".into());
        }
        wire::Action::PluginApproveBlobUpload => {
            host.configure_external_blob_upload(
                &id,
                r.get_sha256()?,
                r.get_revision(),
                r.get_blob_upload_approved(),
            )?;
        }
        wire::Action::PluginApproveIo => {
            let values = r.get_approved_io_capabilities()?;
            if values.len() as usize > morrow_core::plugin_package::io::MAX_CAPABILITIES {
                return Err("IO capability decision budget".into());
            }
            let approved = values.iter().map(text).collect::<Result<Vec<_>>>()?;
            host.configure_external_io(&id, r.get_sha256()?, r.get_revision(), &approved)?;
        }
        wire::Action::PluginRemove => {
            host.remove_external(&id, r.get_sha256()?, r.get_revision())?;
        }
        wire::Action::PluginContentTask => {
            if !r.has_plugin_content_task() {
                return Err("missing reviewed card task".into());
            }
            crate::plugin_content::handle(host, &id, r.get_sha256()?, r.get_revision(),
                r.get_plugin_content_task()?, out.reborrow().init_plugin_content_result())?;
        }
        wire::Action::OauthControl => {
            return Err("account controls require the original Windows workbench".into());
        }
        wire::Action::PluginTransform => {
            out.set_payload(&host.run_external_transform(
                &id,
                r.get_sha256()?,
                r.get_revision(),
                &text(r.get_handler())?,
                &text(r.get_input_type())?,
                &text(r.get_output_type())?,
                r.get_payload()?,
            )?);
        }
        wire::Action::ExternalUiOpen => {
            ui_reply(
                host.external_ui_open(
                    &id,
                    r.get_sha256()?,
                    r.get_revision(),
                    &text(r.get_name())?,
                )?,
                out.reborrow(),
            );
        }
        wire::Action::ExternalUiEvent => {
            ui_reply(
                host.external_ui_event(&id, r.get_offset(), r.get_payload()?)?,
                out.reborrow(),
            );
        }
        wire::Action::ExternalUiClose => {
            host.external_ui_close(&id, r.get_offset())?;
        }
        wire::Action::PluginState => {
            host.refresh_plugin_state()?;
            plugin_status(host, out.reborrow());
        }
        wire::Action::PluginConfigure => {
            if r.get_limit() > 1 {
                return Err("invalid enable decision".into());
            }
            host.configure_plugin(r.get_revision(), r.get_sha256()?, r.get_limit() == 1)?;
            plugin_status(host, out.reborrow());
        }
        wire::Action::UiOpen => {
            ui_reply(host.ui_open(&text(r.get_name())?)?, out.reborrow());
        }
        wire::Action::UiEvent => {
            ui_reply(
                host.ui_event(r.get_offset(), r.get_payload()?)?,
                out.reborrow(),
            );
        }
        wire::Action::UiClose => {
            host.ui_close(r.get_offset());
        }

        #[cfg(not(target_arch = "wasm32"))]
        wire::Action::BackupSnapshot => {
            host.backup_snapshot(std::path::Path::new(&text(r.get_selected_path())?))?;
        }
        #[cfg(not(target_arch = "wasm32"))]
        wire::Action::BackupProtection => {
            host.backup_key(std::path::Path::new(&text(r.get_selected_path())?))?;
        }
        wire::Action::ReadVersioned
        | wire::Action::PageVersioned
        | wire::Action::PlanTasksMigration
        | wire::Action::MigrateTasks
        | wire::Action::EditTasks
        | wire::Action::EditCard
        | wire::Action::QueryVersioned => unreachable!("versioned content was routed above"),
        wire::Action::Read => {
            let record = host.read(&id)?;
            out.set_revision(record.revision);
            out.set_payload(&codec::encode_response(&Response {
                idea: record.idea,
                ids: vec![],
            })?);
        }
        wire::Action::Page => {
            let (records, cursor) = host.page(&text(r.get_cursor())?, r.get_limit())?;
            out.set_cursor(cursor.as_str());
            let mut ids = out.reborrow().init_ids(records.len() as u32);
            for (i, record) in records.iter().enumerate() {
                ids.set(i as u32, record.idea.id.as_str());
            }
        }
        wire::Action::Mutate => {
            if !text(r.get_capture_scope())?.is_empty() {
                return Err("captured saves require their complete editor metadata".into());
            }
            let req = codec::decode_request(r.get_payload()?)?;
            let operation = text(r.get_operation())?;
            let record = if req.action == Action::Create {
                if req.proposed.id != id || r.get_revision() != 0 {
                    return Err("create target".into());
                }
                host.create(&operation, req.proposed)?
            } else {
                host.apply(crate::Mutation {
                    operation: &operation,
                    id: &id,
                    revision: r.get_revision(),
                    action: req.action,
                    proposed: Some(req.proposed),
                    text: &req.text,
                    flag: req.flag,
                })?
            };
            out.set_revision(record.revision);
            out.set_payload(&codec::encode_response(&Response {
                idea: record.idea,
                ids: vec![],
            })?);
        }
        wire::Action::Query => {
            let req = codec::decode_request(r.get_payload()?)?;
            if req.action != Action::Query {
                return Err("query route".into());
            }
            let operation = text(r.get_operation())?;
            let result = if operation.is_empty() {
                host.query(&req.section, &req.filter, &req.text, &req.sort)?
            } else {
                host.query_with_operation(
                    &operation,
                    &req.section,
                    &req.filter,
                    &req.text,
                    &req.sort,
                )?
            };
            if result.len() > 4096 {
                return Err("query response pagination required".into());
            }
            let mut ids = out.reborrow().init_ids(result.len() as u32);
            for (i, id) in result.iter().enumerate() {
                ids.set(i as u32, id.as_str());
            }
        }
        wire::Action::ImportFile => {
            let path = text(r.get_selected_path())?;
            let mut file = std::fs::File::open(path)?;
            let meta = file.metadata()?;
            if !meta.is_file() {
                return Err("selected resource is not a file".into());
            }
            let asset = host.import(
                &id,
                &text(r.get_name())?,
                &text(r.get_kind())?,
                &mut file,
                meta.len(),
            )?;
            let mut idea = morrow_workbench_plugin::Idea::default();
            idea.assets.push(asset);
            out.set_payload(&codec::encode_response(&Response { idea, ids: vec![] })?);
        }
        wire::Action::ExportFile => {
            let path = text(r.get_selected_path())?;
            let path = std::path::Path::new(&path);
            let parent = path.parent().ok_or("export parent")?;
            if !parent.is_dir() {
                return Err("export directory unavailable".into());
            }
            // Exclusive destination: never truncate a file on a failed/partial export.
            let mut file = std::fs::OpenOptions::new()
                .write(true)
                .create_new(true)
                .open(path)?;
            let result = host
                .export(&id, &text(r.get_attachment())?, &mut file)
                .and_then(|_| {
                    file.sync_all()?;
                    Ok(())
                });
            drop(file);
            if result.is_err() {
                let _ = std::fs::remove_file(path);
            }
            result?;
        }
        wire::Action::ReadPreferences => {
            if let Some(bytes) = host.read_preferences()? {
                let part = host.transfers.open(bytes, crate::now(host.start))?;
                write_chunk(out.reborrow(), &part);
            }
        }
        wire::Action::PendingPreferences => {
            if let Some((operation, bytes)) = host.pending_preferences()? {
                let part = host.transfers.open(bytes, crate::now(host.start))?;
                write_chunk(out.reborrow(), &part);
                out.set_preferences_operation(operation.as_str());
                out.set_preferences_committed(host.preferences_proposal_committed()?);
                out.set_preferences_conflict(host.preferences_proposal_conflict()?);
            }
        }
        wire::Action::AcknowledgePreferences => {
            host.acknowledge_preferences(&text(r.get_operation())?, r.get_sha256()?)?;
        }
        wire::Action::AbandonPreferences => {
            host.abandon_preferences(&text(r.get_operation())?, r.get_sha256()?)?;
        }
        wire::Action::ReadPreferencesPart => {
            let part = host.transfers.read(
                &text(r.get_transfer())?,
                r.get_offset(),
                crate::now(host.start),
            )?;
            write_chunk(out.reborrow(), &part);
        }
        wire::Action::BeginPreferences => {
            host.prepare_preferences_write()?;
            let token = host.transfers.begin(
                text(r.get_operation())?,
                r.get_total_length(),
                r.get_sha256()?,
                crate::now(host.start),
            )?;
            out.set_transfer(token.as_str());
        }
        wire::Action::AppendPreferences => {
            let token = text(r.get_transfer())?;
            let offset = host.transfers.append(
                &token,
                r.get_offset(),
                r.get_payload()?,
                crate::now(host.start),
            )?;
            out.set_transfer(token.as_str());
            out.set_offset(offset as u64);
        }
        wire::Action::FinishPreferences => {
            let token = text(r.get_transfer())?;
            let (operation, bytes) = host.transfers.finish(&token, crate::now(host.start))?;
            let bytes = host.submit_preferences(&operation, bytes)?;
            // A committed result is acknowledged by its full digest; download is a separate snapshot.
            out.set_sha256(&Sha256::digest(&bytes));
            out.set_total_length(bytes.len() as u64);
        }
        wire::Action::AbortPreferences => {
            host.transfers.abort(&text(r.get_transfer())?);
        }
        wire::Action::SavePreferences => {
            // Retain the small-message route for internal callers only.
            let input = r.get_payload()?;
            if input.len() > 65536 {
                return Err("inline preferences budget".into());
            }
            out.set_payload(&host.submit_preferences(&text(r.get_operation())?, input.to_vec())?);
        }
        wire::Action::OpenCaptureScope => {
            let scope = host.open_capture_scope(&id, r.get_revision())?;
            out.set_capture_scope(&scope);
        }
        wire::Action::CloseCaptureScope => {
            host.close_capture_scope(&text(r.get_capture_scope())?);
        }
        wire::Action::BeginCaptureUpload => {
            host.prepare_write()?;
            let token = host.capture_transfers.begin(
                text(r.get_operation())?,
                r.get_total_length(),
                r.get_sha256()?,
                crate::now(host.start),
            )?;
            out.set_transfer(&token);
        }
        wire::Action::AppendCaptureUpload => {
            let token = text(r.get_transfer())?;
            let offset = host.capture_transfers.append(
                &token,
                r.get_offset(),
                r.get_payload()?,
                crate::now(host.start),
            )?;
            out.set_transfer(&token);
            out.set_offset(offset as u64);
        }
        wire::Action::AbortCaptureUpload => {
            host.capture_transfers.abort(&text(r.get_transfer())?);
        }
        wire::Action::FinishPaste => {
            let (operation, bytes) = host
                .capture_transfers
                .finish(&text(r.get_transfer())?, crate::now(host.start))?;
            let message = editor_message(&bytes)?;
            let upload = message.get_root::<wire::paste_upload::Reader>()?;
            let event = paste_event(upload.get_event()?)?;
            if event.id != operation {
                return Err("paste upload identity mismatch".into());
            }
            host.record_paste(&text(upload.get_scope())?, event)?;
        }
        wire::Action::InspectEditorCommit => {
            let operation = text(r.get_operation())?;
            if r.get_revision() != 0
                || !r.get_payload()?.is_empty()
                || !text(r.get_selected_path())?.is_empty()
                || !text(r.get_name())?.is_empty()
                || !text(r.get_kind())?.is_empty()
                || !text(r.get_cursor())?.is_empty()
                || r.get_limit() != 0
                || !text(r.get_attachment())?.is_empty()
                || !text(r.get_transfer())?.is_empty()
                || r.get_offset() != 0
                || r.get_total_length() != 0
                || !r.get_sha256()?.is_empty()
                || !text(r.get_capture_scope())?.is_empty()
                || !text(r.get_capture_parent())?.is_empty()
                || !r.get_approved_capabilities()?.is_empty()
                || !text(r.get_handler())?.is_empty()
                || !text(r.get_input_type())?.is_empty()
                || !text(r.get_output_type())?.is_empty()
                || r.get_catalog_revision_bound()
                || !r.get_approved_io_capabilities()?.is_empty()
                || !r.get_credential_reference()?.is_empty()
                || !r.get_credential_snapshot()?.is_empty()
                || !r.get_credential_cursor()?.is_empty()
                || !text(r.get_credential_header())?.is_empty()
                || !text(r.get_credential_secret())?.is_empty()
                || r.get_credential_days() != 0
                || !r.get_endpoint_cursor()?.is_empty()
                || !r.get_endpoint_snapshot()?.is_empty()
                || !r.get_endpoint_reference()?.is_empty()
                || r.get_endpoint_registry_revision() != 0
                || r.get_endpoint_days() != 0
                || r.has_endpoint_policy()
                || r.has_http_start()
                || r.has_file_start()
                || !r.get_io_key()?.is_empty()
                || r.has_service_config()
                || r.has_service_publication()
                || !r.get_service_reference()?.is_empty()
                || !r.get_service_snapshot()?.is_empty()
                || !r.get_service_cursor()?.is_empty()
                || !text(r.get_principal_id())?.is_empty()
                || r.get_service_days() != 0
                || r.has_service_run()
                || !r.get_command_key()?.is_empty()
                || !r.get_command_submission()?.is_empty()
                || r.has_service_tls()
                || r.has_ui_font()
            {
                return Err("editor commit inspect accepts only id and operation".into());
            }
            let proof = host.inspect_editor_commit(&id, &operation)?;
            out.set_revision(proof.committed_revision);
            let mut value = out.reborrow().init_editor_commit_proof();
            value.set_id(&proof.id);
            value.set_operation(&proof.operation);
            value.set_digest(&proof.digest);
            value.set_source_revision(proof.source_revision);
            value.set_committed_revision(proof.committed_revision);
        }
        wire::Action::InspectEditorRecoveries => {
            let entries = if id.is_empty() {
                host.list_editor_recoveries()?
            } else {
                host.editor_recovery(&id)?
                    .filter(|v| v.active)
                    .into_iter()
                    .collect()
            };
            let mut list = out
                .reborrow()
                .init_editor_recoveries(entries.len().try_into()?);
            for (index, value) in entries.iter().enumerate() {
                let mut row = list.reborrow().get(index as u32);
                row.set_id(&value.card_id);
                row.set_operation(&value.operation_id);
                row.set_digest(&value.evidence_digest);
                row.set_source_revision(value.source_revision);
                row.set_current_revision(value.current_revision);
                row.set_title(value.title.chars().take(256).collect::<String>());
                row.set_status(match value.status {
                    crate::editor_recovery::EditorRecoveryStatus::Pending => 0,
                    crate::editor_recovery::EditorRecoveryStatus::Committed => 1,
                    crate::editor_recovery::EditorRecoveryStatus::Conflict => 2,
                });
            }
        }
        wire::Action::ResumeEditorRecovery => {
            let operation = text(r.get_operation())?;
            let observed = host.editor_recovery(&id)?.ok_or("editor recovery absent")?;
            if observed.source_revision != r.get_revision() {
                return Err("editor recovery source revision changed".into());
            }
            let result = host.resume_editor_recovery(&id, &operation, r.get_sha256()?)?;
            let record =
                crate::versioned_record::VersionedRecord::Tasks(Box::new(result.committed));
            out.set_revision(result.receipt.revision);
            out.set_payload(&crate::content_api::encode_envelope(
                crate::content_api_capnp::EnvelopeKind::Commit,
                &id,
                &operation,
                observed.source_revision,
                result.receipt.revision,
                result.repeated,
                Some(&record),
            )?);
        }
        wire::Action::AcknowledgeEditorRecovery => {
            host.acknowledge_editor_recovery(&id, &text(r.get_operation())?, r.get_sha256()?)?;
        }
        wire::Action::AbandonEditorRecovery => {
            let observed = host.editor_recovery(&id)?.ok_or("editor recovery absent")?;
            if observed.source_revision != r.get_revision() {
                return Err("editor recovery source revision changed".into());
            }
            host.abandon_editor_recovery(&id, &text(r.get_operation())?, r.get_sha256()?)?;
        }
        wire::Action::FinishCapturedCard => {
            let (operation, bytes) = host
                .capture_transfers
                .finish(&text(r.get_transfer())?, crate::now(host.start))?;
            let message = editor_message(&bytes)?;
            let upload = message.get_root::<wire::captured_card_save::Reader>()?;
            if text(upload.get_operation())? != operation {
                return Err("versioned save upload identity mismatch".into());
            }
            let target = text(upload.get_target())?;
            let scope = text(upload.get_scope())?;
            let revision = upload.get_revision();
            if revision == 0 || scope.is_empty() {
                return Err("versioned captured edit requires an existing editor baseline".into());
            }
            let crate::cards_content::CardAction::Edit(fields) =
                crate::content_api::card_edit(upload.get_payload()?)?
            else {
                return Err("captured card save must be an Edit".into());
            };
            let snapshot = editor_snapshot(upload.get_snapshot()?)?;
            let result =
                host.edit_card_captured(&operation, &target, revision, &fields, &scope, snapshot)?;
            let record =
                crate::versioned_record::VersionedRecord::Tasks(Box::new(result.committed));
            out.set_revision(result.receipt.revision);
            out.set_payload(&crate::content_api::encode_envelope(
                crate::content_api_capnp::EnvelopeKind::Commit,
                &target,
                &operation,
                revision,
                result.receipt.revision,
                result.repeated,
                Some(&record),
            )?);
        }
        wire::Action::FinishCapturedSave => {
            let (operation, bytes) = host
                .capture_transfers
                .finish(&text(r.get_transfer())?, crate::now(host.start))?;
            let message = editor_message(&bytes)?;
            let upload = message.get_root::<wire::captured_save::Reader>()?;
            if text(upload.get_operation())? != operation {
                return Err("save upload identity mismatch".into());
            }
            let target = text(upload.get_target())?;
            let scope = text(upload.get_scope())?;
            let revision = upload.get_revision();
            let req = codec::decode_request(upload.get_payload()?)?;
            let snapshot = editor_snapshot(upload.get_snapshot()?)?;
            let record = match req.action {
                Action::Create if revision == 0 && req.proposed.id == target => {
                    host.create_captured(&operation, req.proposed, &scope, snapshot)?
                }
                Action::Edit if revision > 0 && req.proposed.id == target => host.apply_captured(
                    crate::Mutation {
                        operation: &operation,
                        id: &target,
                        revision,
                        action: req.action,
                        proposed: Some(req.proposed),
                        text: &req.text,
                        flag: req.flag,
                    },
                    &scope,
                    snapshot,
                )?,
                _ => return Err("captured save target or route".into()),
            };
            out.set_revision(record.revision);
            out.set_payload(&codec::encode_response(&Response {
                idea: record.idea,
                ids: vec![],
            })?);
        }
        wire::Action::Capture => {
            let scope = text(r.get_capture_scope())?;
            let parent = text(r.get_capture_parent())?;
            if scope.is_empty() {
                if !parent.is_empty() {
                    return Err("capture parent requires an editor scope".into());
                }
                out.set_payload(&host.capture(r.get_payload()?.to_vec())?);
            } else {
                let (ticket, bytes) =
                    host.capture_scoped(&scope, r.get_payload()?.to_vec(), &parent)?;
                out.set_capture_ticket(&ticket);
                out.set_payload(&bytes);
            }
        }
        wire::Action::Service => {
            out.set_payload(&host.service(r.get_payload()?.to_vec())?);
        }
        wire::Action::CommandFrameBegin
        | wire::Action::CommandFrameAppend
        | wire::Action::CommandFrameFinish
        | wire::Action::CommandFrameAbort
        | wire::Action::BeginEditorDraft
        | wire::Action::AppendEditorDraft
        | wire::Action::FinishEditorDraft
        | wire::Action::AbortEditorDraftTransfer
        | wire::Action::ReadEditorDraft
        | wire::Action::ReadEditorDraftPart
        | wire::Action::ListEditorDrafts
        | wire::Action::DiscardEditorDraft
        | wire::Action::ImportEditorDraftAsset
        | wire::Action::ExportEditorDraftAsset
        | wire::Action::ExportEditorDraftCapture
        | wire::Action::BeginEditorDraftImport
        | wire::Action::CompleteEditorDraftImport
        | wire::Action::InspectEditorDraftImport
        | wire::Action::ListEditorDraftImports
        | wire::Action::ExportEditorDraftImport
        | wire::Action::AbandonEditorDraftImport
        | wire::Action::ReconcileEditorDraftImports
        | wire::Action::PrepareEditorDraftImportDecision
        | wire::Action::InspectEditorDraftImportDecision
        | wire::Action::ListEditorDraftImportDecisions
        | wire::Action::CancelEditorDraftImportDecision
        | wire::Action::ListEditorDraftImportDecisionScopes
        | wire::Action::StageEditorDraftAssets
        | wire::Action::FinishEditorDraftResume
        | wire::Action::RetireEditorDraftResumeParent
        | wire::Action::FinishEditorDraftHandoff
        | wire::Action::RetireEditorDraftParent
        | wire::Action::ListEditorDraftLineages
        | wire::Action::PrepareEditorDraftHandoffProposal
        | wire::Action::InspectEditorDraftHandoffProposal
        | wire::Action::ListEditorDraftHandoffProposals
        | wire::Action::CompleteEditorDraftHandoffProposal
        | wire::Action::RetireEditorDraftHandoffProposal
        | wire::Action::CancelEditorDraftHandoffProposal
        | wire::Action::ArchiveEditorDraft
        | wire::Action::MaintainEditorDraftArchive
        | wire::Action::InspectEditorDraftArchiveMaintenance
        | wire::Action::InspectEditorDraftArchive
        | wire::Action::ListEditorDraftHistory
        | wire::Action::ExportEditorDraftHistory => unreachable!(),
    }
    Ok(())
}

fn write_chunk(mut out: wire::response::Builder<'_>, part: &crate::transfer::Chunk) {
    out.set_transfer(part.token.as_str());
    out.set_offset(part.offset as u64);
    out.set_total_length(part.total as u64);
    out.set_sha256(&part.sha);
    out.set_payload(&part.bytes);
}

fn plugin_status(host: &WorkbenchState, mut out: wire::response::Builder<'_>) {
    let s = host.plugin_status();
    out.set_revision(s.revision);
    out.set_sha256(&s.digest);
    out.set_plugin_enabled(s.enabled);
    out.set_plugin_approved(s.approved);
    out.set_plugin_available(s.available);
}
fn ui_reply(reply: morrow_plugin_runtime::inline_ui::Reply, mut out: wire::response::Builder<'_>) {
    use morrow_plugin_runtime::inline_ui::Failure;
    out.set_ui_view(reply.view.as_str());
    out.set_ui_generation(reply.generation);
    out.set_revision(reply.revision);
    out.set_ui_serial(reply.serial);
    if let Some(document) = reply.document {
        out.set_payload(&document);
    }
    if let Some(failure) = reply.failure {
        let (code, message) = match failure {
            Failure::Plugin(f) => (2, f.message),
            Failure::Execution(_) => (3, "插件未能完成这次操作，当前内容已保留。".into()),
            Failure::InvalidDocument => (1, "表单操作或返回内容无效，请检查输入。".into()),
            Failure::Revoked => (4, "插件已停用，请重新打开表单。".into()),
        };
        out.set_ui_code(code);
        out.set_ui_failure(message.as_str());
    }
}

// Large editor metadata uses the same bounded ordered transfer primitive in a separate lane.
// It remains runtime Cap'n Proto; the host produces the persistent Protobuf projection itself.
fn editor_message(bytes: &[u8]) -> Result<capnp::message::Reader<capnp::serialize::OwnedSegments>> {
    if bytes.is_empty() || bytes.len() > 4 * 1024 * 1024 {
        return Err("editor upload bounds".into());
    }
    let mut cursor = std::io::Cursor::new(bytes);
    let message = serialize::read_message(
        &mut cursor,
        ReaderOptions {
            traversal_limit_in_words: Some(1024 * 1024),
            nesting_limit: 20,
        },
    )?;
    if cursor.position() != bytes.len() as u64 {
        return Err("trailing editor upload bytes".into());
    }
    Ok(message)
}
fn paste_event(r: wire::paste_event::Reader<'_>) -> Result<crate::capture_provenance::PasteEvent> {
    use crate::capture_provenance::{PasteEvent, PastePart};
    let raw = r.get_parts()?;
    if raw.len() > 1024 {
        return Err("paste part budget".into());
    }
    let parts = raw
        .iter()
        .map(|v| {
            Ok(PastePart {
                ticket: text(v.get_ticket())?,
                literal: text(v.get_literal())?,
                selection: text(v.get_selection())?,
            })
        })
        .collect::<Result<Vec<_>>>()?;
    Ok(PasteEvent {
        id: text(r.get_id())?,
        field: text(r.get_field())?,
        before: text(r.get_before())?,
        start_utf16: r.get_start_utf16(),
        end_utf16: r.get_end_utf16(),
        parts,
        after: text(r.get_after())?,
    })
}
fn editor_snapshot(
    r: wire::editor_snapshot::Reader<'_>,
) -> Result<crate::capture_provenance::EditorSnapshot> {
    use crate::capture_provenance::{AttachmentAlias, EditorSnapshot};
    let raw = r.get_aliases()?;
    if raw.len() > 1024 {
        return Err("editor alias budget".into());
    }
    let aliases = raw
        .iter()
        .map(|v| {
            Ok(AttachmentAlias {
                id: text(v.get_id())?,
                location: text(v.get_location())?,
                name: text(v.get_name())?,
            })
        })
        .collect::<Result<Vec<_>>>()?;
    Ok(EditorSnapshot {
        title: text(r.get_title())?,
        description: text(r.get_description())?,
        hypothesis: text(r.get_hypothesis())?,
        conclusion: text(r.get_conclusion())?,
        todos: text(r.get_todos())?,
        aliases,
    })
}

fn plugin_catalog_reply(
    page: crate::plugin_catalog::PluginCatalogPage,
    mut out: wire::response::Builder<'_>,
) {
    out.set_revision(page.revision);
    out.set_cursor(page.cursor.as_str());
    let mut entries = out.init_plugins(page.entries.len() as u32);
    for (index, entry) in page.entries.into_iter().enumerate() {
        let mut row = entries.reborrow().get(index as u32);
        row.set_package_id(entry.id.as_str());
        row.set_name(entry.name.as_str());
        row.set_package_version(entry.version.as_str());
        row.set_digest(&entry.digest);
        row.set_enabled(entry.enabled);
        row.set_builtin(entry.builtin);
        row.set_available(entry.available);
        row.set_issue(entry.issue.as_str());
        row.set_mutation_supported(entry.mutation_supported);
        row.set_content_task_supported(entry.content_task_supported);
        row.set_changes_metadata_supported(entry.changes_metadata_supported);
        row.set_directory_supported(entry.directory_supported);
        row.set_fs_watch_supported(entry.fs_watch_supported);
        row.set_fs_watch_approved(entry.fs_watch_approved);
        row.set_fs_watch_max_frames(entry.fs_watch_max_frames);
        row.set_fs_watch_max_wire_bytes(entry.fs_watch_max_wire_bytes);
        row.set_fs_watch_max_window_ms(entry.fs_watch_max_window_ms);
        {
            let mut values = row
                .reborrow()
                .init_fs_watch_handlers(entry.fs_watch_handlers.len() as u32);
            for (i, handler) in entry.fs_watch_handlers.iter().enumerate() {
                values.set(i as u32, handler.as_str());
            }
        }
        row.set_blob_upload_supported(entry.blob_upload_supported);
        row.set_blob_upload_approved(entry.blob_upload_approved);
        row.set_blob_upload_max_bytes(entry.blob_upload_max_bytes);
        {
            let mut values = row
                .reborrow()
                .init_blob_planners(entry.blob_planners.len() as u32);
            for (i, (handler, upload_handler)) in entry.blob_planners.iter().enumerate() {
                let mut value = values.reborrow().get(i as u32);
                value.set_handler(handler.as_str());
                value.set_upload_handler(upload_handler.as_str());
            }
        }
        {
            let mut values = row
                .reborrow()
                .init_blob_upload_handlers(entry.blob_upload_handlers.len() as u32);
            for (i, value) in entry.blob_upload_handlers.iter().enumerate() {
                values.set(i as u32, value);
            }
        }
        row.set_channel_supported(entry.channel_supported);
        {
            let mut values = row
                .reborrow()
                .init_channel_handlers(entry.channel_handlers.len() as u32);
            for (i, value) in entry.channel_handlers.iter().enumerate() {
                values.set(i as u32, value);
            }
        }
        {
            let mut values = row
                .reborrow()
                .init_channel_kinds(entry.channel_kinds.len() as u32);
            for (i, value) in entry.channel_kinds.iter().enumerate() {
                values.set(i as u32, *value);
            }
        }
        if let Some(budget) = entry.channel_budget {
            let mut value = row.reborrow().init_channel_budget();
            value.set_max_channels(budget.max_channels);
            value.set_max_frame_bytes(budget.max_frame_bytes);
            value.set_max_bytes(budget.max_bytes);
            value.set_max_messages(budget.max_messages);
            value.set_max_requests(budget.max_requests);
            value.set_max_duration_ms(budget.max_duration_ms);
        }
        if let Some(budget) = entry.mutation_budget {
            let mut declared = row.reborrow().init_mutation_budget();
            declared.set_max_job_bytes(budget.max_job_bytes);
            declared.set_max_bytes(budget.max_bytes);
            declared.set_max_resources(budget.max_resources);
        }
        for (index, value) in entry.declared.iter().enumerate() {
            if index == 0 {
                row.reborrow().init_declared(entry.declared.len() as u32);
            }
            row.reborrow()
                .get_declared()
                .expect("initialized list")
                .set(index as u32, value.as_str());
        }
        for (index, value) in entry.approved.iter().enumerate() {
            if index == 0 {
                row.reborrow().init_approved(entry.approved.len() as u32);
            }
            row.reborrow()
                .get_approved()
                .expect("initialized list")
                .set(index as u32, value.as_str());
        }
        {
            let mut values = row
                .reborrow()
                .init_declared_io(entry.declared_io.len() as u32);
            for (index, value) in entry.declared_io.iter().enumerate() {
                values.set(index as u32, value.as_str());
            }
        }
        {
            let mut values = row
                .reborrow()
                .init_approved_io(entry.approved_io.len() as u32);
            for (index, value) in entry.approved_io.iter().enumerate() {
                values.set(index as u32, value.as_str());
            }
        }
        {
            let mut values = row
                .reborrow()
                .init_io_handlers(entry.io_handlers.len() as u32);
            for (index, value) in entry.io_handlers.iter().enumerate() {
                values.set(index as u32, value.as_str());
            }
        }
        for (index, value) in entry.dependencies.iter().enumerate() {
            if index == 0 {
                row.reborrow()
                    .init_dependencies(entry.dependencies.len() as u32);
            }
            row.reborrow()
                .get_dependencies()
                .expect("initialized list")
                .set(index as u32, value.as_str());
        }
        let mut handlers = row.init_handlers(entry.handlers.len() as u32);
        for (index, value) in entry.handlers.into_iter().enumerate() {
            let mut handler = handlers.reborrow().get(index as u32);
            handler.set_name(value.name.as_str());
            handler.set_input_type(value.input_type.as_str());
            handler.set_output_type(value.output_type.as_str());
            handler.set_max_input_bytes(value.max_input_bytes);
            handler.set_max_output_bytes(value.max_output_bytes);
        }
    }
}

#[cfg(not(target_arch = "wasm32"))]
fn credential_reply(
    value: &crate::credential_control::CredentialInfo,
    mut out: wire::credential_info::Builder<'_>,
) {
    out.set_reference(&value.reference);
    out.set_revision(value.revision);
    out.set_created_ms(value.created_ms);
    out.set_expires_ms(value.expires_ms);
    out.set_disabled(value.disabled);
}

#[cfg(not(target_arch = "wasm32"))]
fn endpoint_policy(
    value: wire::endpoint_policy::Reader<'_>,
) -> Result<morrow_core::outbound_authority::proto::Endpoint> {
    let methods = value.get_methods()?;
    if methods.len() > 16 {
        return Err("endpoint method count exceeds budget".into());
    }
    Ok(morrow_core::outbound_authority::proto::Endpoint {
        package_id: text(value.get_package_id())?,
        package_sha256: value.get_package_digest()?.to_vec(),
        origin: text(value.get_origin())?,
        profile: i32::from(value.get_profile()),
        methods: methods.iter().map(text).collect::<Result<_>>()?,
        credential_reference: value.get_credential_reference()?.to_vec(),
        root_certificate: value.get_root_certificate()?.to_vec(),
        max_request_bytes: u64::from(value.get_max_request_bytes()),
        max_response_bytes: u64::from(value.get_max_response_bytes()),
        max_header_bytes: u64::from(value.get_max_header_bytes()),
        max_concurrent: u32::from(value.get_max_concurrent()),
        timeout_ms: u64::from(value.get_timeout_ms()),
        max_frame_bytes: u64::from(value.get_max_frame_bytes()),
    })
}
#[cfg(not(target_arch = "wasm32"))]
fn endpoint_reply(
    value: &crate::endpoint_control::EndpointInfo,
    mut out: wire::endpoint_info::Builder<'_>,
) -> Result<()> {
    out.set_reference(&value.reference);
    out.set_revision(value.revision);
    out.set_created_ms(value.created_ms);
    out.set_expires_ms(value.expires_ms);
    out.set_disabled(value.disabled);
    let policy = &value.policy;
    let mut p = out.init_policy();
    p.set_package_id(&policy.package_id);
    p.set_package_digest(&policy.package_sha256);
    p.set_origin(&policy.origin);
    p.set_profile(policy.profile.try_into()?);
    p.set_credential_reference(&policy.credential_reference);
    p.set_root_certificate(&policy.root_certificate);
    p.set_max_request_bytes(policy.max_request_bytes.try_into()?);
    p.set_max_response_bytes(policy.max_response_bytes.try_into()?);
    p.set_max_header_bytes(policy.max_header_bytes.try_into()?);
    p.set_max_concurrent(policy.max_concurrent.try_into()?);
    p.set_timeout_ms(policy.timeout_ms.try_into()?);
    p.set_max_frame_bytes(policy.max_frame_bytes.try_into()?);
    let mut methods = p.init_methods(policy.methods.len().try_into()?);
    for (i, method) in policy.methods.iter().enumerate() {
        methods.set(i as u32, method);
    }
    Ok(())
}

#[cfg(test)]
mod editor_draft_route_tests {
    use super::*;

    #[test]
    fn draft_read_export_and_transfer_abort_remain_available_read_only() {
        for action in [
            wire::Action::ReadEditorDraft,
            wire::Action::ReadEditorDraftPart,
            wire::Action::ListEditorDrafts,
            wire::Action::ExportEditorDraftAsset,
            wire::Action::ExportEditorDraftCapture,
            wire::Action::AbortEditorDraftTransfer,
            wire::Action::InspectEditorDraftImport,
            wire::Action::ListEditorDraftImports,
            wire::Action::ExportEditorDraftImport,
            wire::Action::InspectEditorDraftImportDecision,
            wire::Action::ListEditorDraftImportDecisions,
            wire::Action::ListEditorDraftImportDecisionScopes,
            wire::Action::ListEditorDraftLineages,
        ] {
            assert!(!requires_writable_state(action));
        }
        for action in [
            wire::Action::BeginEditorDraft,
            wire::Action::AppendEditorDraft,
            wire::Action::FinishEditorDraft,
            wire::Action::DiscardEditorDraft,
            wire::Action::ImportEditorDraftAsset,
            wire::Action::BeginEditorDraftImport,
            wire::Action::CompleteEditorDraftImport,
            wire::Action::AbandonEditorDraftImport,
            wire::Action::ReconcileEditorDraftImports,
            wire::Action::PrepareEditorDraftImportDecision,
            wire::Action::CancelEditorDraftImportDecision,
            wire::Action::FinishEditorDraftHandoff,
            wire::Action::RetireEditorDraftParent,
        ] {
            assert!(requires_writable_state(action));
        }
    }
}

// Synthetic request/encoder tests only: no Workbench, Store, owner, process or OS IO.
#[cfg(all(test, windows, feature = "c28-qualified-startup-rpc-fault-fixture"))]
mod startup_rpc_fixture_tests {
    use super::*;
    #[derive(Default)]
    struct DispatchProbe {
        calls: usize,
    }
    impl ResponseTarget for DispatchProbe {
        fn writable(&self) -> bool {
            true
        }
        fn warning(&self) -> Option<&str> {
            None
        }
        fn dispatch(
            &mut self,
            _: wire::request::Reader<'_>,
            mut out: wire::response::Builder<'_>,
        ) -> Result<()> {
            self.calls += 1;
            out.reborrow().init_ids(1).set(0, "synthetic-dispatch");
            Ok(())
        }
    }
    fn request(action: wire::Action, limit: u32, version: u16, hash: &[u8]) -> Vec<u8> {
        let mut message = Builder::new_default();
        {
            let mut r = message.init_root::<wire::request::Builder>();
            r.set_version(version);
            r.set_digest(hash);
            r.set_action(action);
            r.set_limit(limit);
        }
        serialize::write_message_to_words(&message)
    }
    fn response(raw: &[u8]) -> capnp::message::Reader<serialize::BufferSegments<&[u8]>> {
        let mut rest = raw;
        let result =
            serialize::read_message_from_flat_slice(&mut rest, ReaderOptions::new()).unwrap();
        assert!(rest.is_empty());
        result
    }
    #[test]
    fn absent_qualification_state_never_injects() {
        let mut probe = DispatchProbe::default();
        let raw = respond_startup_rpc_fixture_target(
            &mut probe,
            &request(wire::Action::PageVersioned, 1, 1, &digest()),
            None,
        )
        .unwrap();
        let message = response(&raw);
        let r = message.get_root::<wire::response::Reader>().unwrap();
        assert!(r.get_error().unwrap().is_empty());
        assert_eq!(probe.calls, 1);
    }
    #[test]
    fn non_page_and_other_limits_do_not_consume_once() {
        let mut probe = DispatchProbe::default();
        let mut fault = QualifiedStartupRpcFault::default();
        for (action, limit) in [
            (wire::Action::Read, 1),
            (wire::Action::PageVersioned, 0),
            (wire::Action::PageVersioned, 2),
        ] {
            let raw = respond_startup_rpc_fixture_target(
                &mut probe,
                &request(action, limit, 1, &digest()),
                Some(&mut fault),
            )
            .unwrap();
            assert!(
                response(&raw)
                    .get_root::<wire::response::Reader>()
                    .unwrap()
                    .get_error()
                    .unwrap()
                    .is_empty()
            );
            assert!(!fault.consumed);
        }
        assert_eq!(probe.calls, 3);
    }
    #[test]
    fn invalid_request_validation_does_not_consume_once() {
        let mut probe = DispatchProbe::default();
        let mut fault = QualifiedStartupRpcFault::default();
        for raw in [
            vec![],
            request(wire::Action::PageVersioned, 1, 2, &digest()),
            request(wire::Action::PageVersioned, 1, 1, &[0; 32]),
        ] {
            let reply =
                respond_startup_rpc_fixture_target(&mut probe, &raw, Some(&mut fault)).unwrap();
            assert!(
                !response(&reply)
                    .get_root::<wire::response::Reader>()
                    .unwrap()
                    .get_error()
                    .unwrap()
                    .is_empty()
            );
            assert!(!fault.consumed);
            assert_eq!(probe.calls, 0);
        }
        let _ = respond_startup_rpc_fixture_target(
            &mut probe,
            &request(wire::Action::PageVersioned, 1, 1, &digest()),
            Some(&mut fault),
        )
        .unwrap();
        assert!(fault.consumed);
        assert_eq!(probe.calls, 0);
    }
    #[test]
    fn first_matching_request_is_typed_and_permanently_consumed() {
        let raw = request(wire::Action::PageVersioned, 1, 1, &digest());
        let message = validated_request(&raw, 128 * 1024).unwrap();
        let request = message.get_root::<wire::request::Reader>().unwrap();
        let mut fault = QualifiedStartupRpcFault::default();
        let error = startup_rpc_fixture_before_dispatch(Some(&mut fault), &request).unwrap_err();
        assert_eq!(
            error.downcast_ref::<QualifiedStartupRpcFixtureError>(),
            Some(&QualifiedStartupRpcFixtureError)
        );
        assert!(fault.consumed);
        assert!(startup_rpc_fixture_before_dispatch(Some(&mut fault), &request).is_ok());
        assert!(fault.consumed);
    }
    #[test]
    fn original_encoder_delivers_error_without_dispatch_then_allows_later_request() {
        let mut probe = DispatchProbe::default();
        let mut fault = QualifiedStartupRpcFault::default();
        let raw = request(wire::Action::PageVersioned, 1, 1, &digest());
        let first = respond_startup_rpc_fixture_target(&mut probe, &raw, Some(&mut fault)).unwrap();
        let message = response(&first);
        let r = message.get_root::<wire::response::Reader>().unwrap();
        assert_eq!(r.get_version(), 1);
        assert_eq!(r.get_digest().unwrap(), digest());
        assert_eq!(
            r.get_error().unwrap().to_str().unwrap(),
            QualifiedStartupRpcFixtureError.to_string()
        );
        assert!(r.get_payload().unwrap().is_empty());
        assert_eq!(r.get_ids().unwrap().len(), 0);
        assert!(fault.consumed);
        assert_eq!(probe.calls, 0);
        let second =
            respond_startup_rpc_fixture_target(&mut probe, &raw, Some(&mut fault)).unwrap();
        let message = response(&second);
        let r = message.get_root::<wire::response::Reader>().unwrap();
        assert!(r.get_error().unwrap().is_empty());
        assert_eq!(r.get_ids().unwrap().len(), 1);
        assert_eq!(probe.calls, 1);
        assert!(fault.consumed);
    }

    #[test]
    fn private_magic_routes_delegate_original_without_consuming_once() {
        // This proves routing, not the native owner or private service implementations.
        let magics: [&[u8]; 3] = [
            crate::agent_task_discovery::MAGIC,
            crate::agent_product_control::MAGIC,
            morrow_agent_catalog_admin_v1::MAGIC,
        ];
        for magic in magics {
            let mut raw = magic.to_vec();
            raw.extend_from_slice(b"synthetic-route-payload");
            let mut probe = DispatchProbe::default();
            let mut fault = QualifiedStartupRpcFault::default();
            let mut original_calls = 0;
            let mut fixture_calls = 0;
            let reply = route_qualified_startup_rpc(
                &mut probe,
                &raw,
                &mut fault,
                |_, bytes| {
                    original_calls += 1;
                    Ok(bytes.to_vec())
                },
                |target, bytes, fault| {
                    fixture_calls += 1;
                    respond_startup_rpc_fixture_target(target, bytes, Some(fault))
                },
            )
            .unwrap();
            assert_eq!(reply, raw);
            assert_eq!(original_calls, 1);
            assert_eq!(fixture_calls, 0);
            assert_eq!(probe.calls, 0);
            assert!(!fault.consumed);
        }
    }
    #[test]
    fn capnp_route_uses_original_encoder_and_consumes_once() {
        let raw = request(wire::Action::PageVersioned, 1, 1, &digest());
        let mut probe = DispatchProbe::default();
        let mut fault = QualifiedStartupRpcFault::default();
        let mut original_calls = 0;
        let mut fixture_calls = 0;
        let first = route_qualified_startup_rpc(
            &mut probe,
            &raw,
            &mut fault,
            |_, _| {
                original_calls += 1;
                Err("unexpected original private lane".into())
            },
            |target, bytes, fault| {
                fixture_calls += 1;
                respond_startup_rpc_fixture_target(target, bytes, Some(fault))
            },
        )
        .unwrap();
        let message = response(&first);
        let r = message.get_root::<wire::response::Reader>().unwrap();
        assert_eq!(r.get_version(), 1);
        assert_eq!(r.get_digest().unwrap(), digest());
        assert_eq!(
            r.get_error().unwrap().to_str().unwrap(),
            QualifiedStartupRpcFixtureError.to_string()
        );
        assert_eq!(original_calls, 0);
        assert_eq!(fixture_calls, 1);
        assert!(fault.consumed);
        assert_eq!(probe.calls, 0);
        let second = route_qualified_startup_rpc(
            &mut probe,
            &raw,
            &mut fault,
            |_, _| {
                original_calls += 1;
                Err("unexpected original private lane".into())
            },
            |target, bytes, fault| {
                fixture_calls += 1;
                respond_startup_rpc_fixture_target(target, bytes, Some(fault))
            },
        )
        .unwrap();
        assert!(
            response(&second)
                .get_root::<wire::response::Reader>()
                .unwrap()
                .get_error()
                .unwrap()
                .is_empty()
        );
        assert_eq!(original_calls, 0);
        assert_eq!(fixture_calls, 2);
        assert!(fault.consumed);
        assert_eq!(probe.calls, 1);
    }
}
