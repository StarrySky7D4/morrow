import 'editor_draft.dart';
import 'editor_draft_assets.dart';
import 'editor_draft_retirement.dart';

/// A read-only recovery projection. It carries no live capture, replay grant,
/// draft owner or business acknowledgement authority.
final class EditorDraftReview {
  EditorDraftReview({
    required this.record,
    required List<EditorDraftAssetView> views,
    this.captureArchive,
    this.commit,
  }) : views = List.unmodifiable(views);
  final EditorDraftRecord record;
  final List<EditorDraftAssetView> views;
  final String? captureArchive;
  final EditorDraftCommitEvidence? commit;

  // A fresh editor must reserve the previous editor's business operation.
  bool get hasOriginalCommitOperation =>
      record.request.commitOperation.isNotEmpty;

  // These observations can rule out opening a new capture. Missing evidence
  // is never authority to write. The host still validates the saved source.
  bool mayStartResume(BigInt? knownRevision) =>
      hasOriginalCommitOperation &&
      commit == null &&
      (knownRevision == null || knownRevision <= record.request.sourceRevision);
}

abstract interface class WorkbenchEditorDraftRecovery {
  EditorDraftControl get editorDrafts;
  Future<EditorDraftReview> inspectEditorDraft(EditorDraftSummary original);
  Future<String> exportEditorDraft(
    EditorDraftReview review,
    String selectedDirectory,
  );
}

/// Platform document pickers can save a verified copy without exposing a
/// writable filesystem path to the workbench.
abstract interface class WorkbenchEditorDraftDocumentExport {
  bool get supportsDraftDocumentExport;
  Future<bool> exportDraftDocument(
    EditorDraftReview review, {
    required bool Function() isCurrent,
  });
  Future<bool> exportDraftHistoryDocument(
    EditorDraftRecord record, {
    required bool Function() isCurrent,
  });
}

abstract interface class WorkbenchEditorDraftMaintenance {
  /// Retained by the workbench, including after a dialog is closed. This never
  /// takes over a live editor owner or retires an S1/S2 handoff parent.
  EditorDraftRetirementAttempt retirementFor(EditorDraftReview review);
}
