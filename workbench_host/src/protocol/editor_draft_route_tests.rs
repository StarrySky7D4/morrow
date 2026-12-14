use super::{routing::requires_writable_state, wire};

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
