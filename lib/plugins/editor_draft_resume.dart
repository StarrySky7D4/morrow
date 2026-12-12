import 'package:flutter/foundation.dart' show listEquals;

import 'editor_draft.dart';
import 'editor_draft_owner.dart';
import 'editor_draft_review.dart';

typedef EditorDraftResumeAction = ({
  bool inspectOnly,
  Future<EditorDraftOwner> Function() run,
});

abstract interface class WorkbenchEditorDraftResumeSupport {
  /// Bind the displayed action before opening the read-only review dialog.
  EditorDraftResumeAction? draftResumeAction(EditorDraftReview original);

  /// Retains the original attempt in the workbench. A second call inspects a
  /// dispatched successor; it never allocates another operation or scope.
  Future<EditorDraftOwner> resumeEditorDraft(EditorDraftReview original);
}

/// An inspection can finish a dispatched successor even if the card changed
/// afterwards. It must never fall back to starting a new capture.
EditorDraftResumeAction? pendingDraftResumeAction(
  EditorDraftReview review, {
  required EditorDraftResumeRequest? Function() pending,
  required Future<EditorDraftOwner> Function() inspect,
}) {
  final proposal = pending();
  if (proposal == null) return null;
  final record = review.record;
  final link = proposal.resumeLink;
  if (record.request.cardId != proposal.request.cardId ||
      record.request.draftId != link.parentDraftId ||
      record.generation != link.parentGeneration ||
      record.request.operation != link.parentSaveOperation ||
      record.request.commitOperation != link.parentBusinessOperation ||
      record.requestSha256.length != 32 ||
      !listEquals(record.requestSha256, link.parentRequestSha256)) {
    return null;
  }
  return (
    inspectOnly: true,
    run: () async {
      if (!identical(pending(), proposal)) {
        throw StateError('Original draft resume is no longer pending');
      }
      return inspect();
    },
  );
}
