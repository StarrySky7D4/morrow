//! Classify commands before borrowing the worker or the local owner.
use super::{is_service_run_action, wire};

pub(super) fn is_scheduler_action(action: wire::Action) -> bool {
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

#[cfg(any(test, not(target_arch = "wasm32")))]
pub(super) fn requires_writable_state(action: wire::Action) -> bool {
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

pub(super) fn is_history_delivery_action(action: wire::Action) -> bool {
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
pub(super) fn is_command_frame(action: wire::Action) -> bool {
    matches!(
        action,
        wire::Action::CommandFrameBegin
            | wire::Action::CommandFrameAppend
            | wire::Action::CommandFrameFinish
            | wire::Action::CommandFrameAbort
    )
}
