//! Dispatch local and worker-owned requests after checking the command lane.
#[cfg(not(target_arch = "wasm32"))]
use super::endpoints;
use super::{
    Result, WorkbenchState, cards, editor,
    frame::{ResponseTarget, validated_request},
    is_service_admin_action, plugins, preferences,
    routing::{is_command_frame, is_scheduler_action},
    text, wire,
};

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

pub(super) fn handle_business(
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
        wire::Action::EndpointPage
        | wire::Action::EndpointSave
        | wire::Action::EndpointDisable
        | wire::Action::CredentialPage
        | wire::Action::CredentialSave
        | wire::Action::CredentialDisable => endpoints::handle(host, action, r, out)?,
        wire::Action::PluginCatalog
        | wire::Action::PluginInspect
        | wire::Action::PluginImport
        | wire::Action::PluginApprove
        | wire::Action::PluginApproveFsWatch
        | wire::Action::PluginApproveBlobUpload
        | wire::Action::PluginApproveIo
        | wire::Action::PluginRemove
        | wire::Action::PluginContentTask
        | wire::Action::PluginTransform
        | wire::Action::ExternalUiOpen
        | wire::Action::ExternalUiEvent
        | wire::Action::ExternalUiClose
        | wire::Action::PluginState
        | wire::Action::PluginConfigure
        | wire::Action::UiOpen
        | wire::Action::UiEvent
        | wire::Action::UiClose => plugins::handle(host, action, &id, r, out)?,
        wire::Action::ReadUiFont
        | wire::Action::SaveUiFont
        | wire::Action::ReadUiLocale
        | wire::Action::SaveUiLocale
        | wire::Action::ReadPreferences
        | wire::Action::PendingPreferences
        | wire::Action::AcknowledgePreferences
        | wire::Action::AbandonPreferences
        | wire::Action::ReadPreferencesPart
        | wire::Action::BeginPreferences
        | wire::Action::AppendPreferences
        | wire::Action::FinishPreferences
        | wire::Action::AbortPreferences
        | wire::Action::SavePreferences => preferences::handle(host, action, r, out)?,
        wire::Action::OauthControl => {
            return Err("account controls require the original Windows workbench".into());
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
        wire::Action::Read
        | wire::Action::Page
        | wire::Action::Mutate
        | wire::Action::Query
        | wire::Action::ImportFile
        | wire::Action::ExportFile => cards::handle(host, action, &id, r, out)?,
        wire::Action::OpenCaptureScope
        | wire::Action::CloseCaptureScope
        | wire::Action::BeginCaptureUpload
        | wire::Action::AppendCaptureUpload
        | wire::Action::AbortCaptureUpload
        | wire::Action::FinishPaste
        | wire::Action::InspectEditorCommit
        | wire::Action::InspectEditorRecoveries
        | wire::Action::ResumeEditorRecovery
        | wire::Action::AcknowledgeEditorRecovery
        | wire::Action::AbandonEditorRecovery
        | wire::Action::FinishCapturedCard
        | wire::Action::FinishCapturedSave
        | wire::Action::Capture => editor::handle(host, action, &id, r, out)?,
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
