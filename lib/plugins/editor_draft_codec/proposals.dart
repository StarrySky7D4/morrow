part of '../editor_draft_codec.dart';

bool _proposalCursor(String value, {bool allowEmpty = false}) =>
    (allowEmpty && value.isEmpty) ||
    RegExp(r'^morrow-host-editor-handoff-proposal-[0-9a-f]{64}$')
        .hasMatch(value);

void _validateHandoffProposalIdentity(
  String cardId,
  String parentDraftId,
  String childOperation,
) {
  _identity(cardId);
  _identity(parentDraftId);
  _identity(childOperation);
}

void _validateHandoffProposalPageRequest({
  required String cursor,
  required int limit,
}) {
  if (!_proposalCursor(cursor, allowEmpty: true) || limit < 1 || limit > 32) {
    throw const FormatException('Invalid editor draft proposal page request');
  }
}

EditorDraftHandoffProposalSummary _decodeProposalSummary(
  wire.HandoffProposalSummaryReader value,
) {
  if (value.cardId == null ||
      value.parentDraftId == null ||
      value.childDraftId == null ||
      value.childOperation == null ||
      value.retirementOperation == null ||
      value.cursor == null) {
    throw const FormatException('Missing editor draft proposal summary');
  }
  _validateHandoffProposalIdentity(
    value.cardId!,
    value.parentDraftId!,
    value.childOperation!,
  );
  _identity(value.childDraftId!);
  _identity(value.retirementOperation!);
  final statusIndex = value.status;
  if (statusIndex >= EditorDraftHandoffProposalStatus.values.length) {
    throw const FormatException('Unknown editor draft proposal status');
  }
  final status = EditorDraftHandoffProposalStatus.values[statusIndex];
  final revision = value.revisionBigInt;
  final parentGeneration = value.parentGenerationBigInt;
  final childGeneration = value.childGenerationBigInt;
  _u64(revision, positive: true);
  _u64(parentGeneration);
  _u64(childGeneration);
  if (value.parentDraftId == value.childDraftId ||
      value.childOperation == value.retirementOperation ||
      !_proposalCursor(value.cursor!) ||
      (parentGeneration == BigInt.zero && value.parentActive) ||
      (childGeneration == BigInt.zero && value.childActive) ||
      (status == EditorDraftHandoffProposalStatus.cancelled &&
          revision != BigInt.from(2)) ||
      (status != EditorDraftHandoffProposalStatus.cancelled &&
          status != EditorDraftHandoffProposalStatus.conflict &&
          revision != BigInt.one) ||
      (status == EditorDraftHandoffProposalStatus.pending &&
          (!value.parentActive || childGeneration != BigInt.zero)) ||
      (status == EditorDraftHandoffProposalStatus.childCommitted &&
          (!value.parentActive ||
              !value.childActive ||
              childGeneration == BigInt.zero)) ||
      (status == EditorDraftHandoffProposalStatus.parentRetired &&
          (value.parentActive ||
              parentGeneration == BigInt.zero ||
              childGeneration == BigInt.zero)) ||
      (status == EditorDraftHandoffProposalStatus.cancelled &&
          childGeneration != BigInt.zero)) {
    throw const FormatException('Invalid editor draft proposal summary');
  }
  return EditorDraftHandoffProposalSummary(
    cardId: value.cardId!,
    parentDraftId: value.parentDraftId!,
    childDraftId: value.childDraftId!,
    childOperation: value.childOperation!,
    retirementOperation: value.retirementOperation!,
    revision: revision,
    status: status,
    parentGeneration: parentGeneration,
    parentActive: value.parentActive,
    childGeneration: childGeneration,
    childActive: value.childActive,
    cursor: value.cursor!,
  );
}

EditorDraftHandoffProposalRecord _decodeProposalRecord(
  wire.HandoffProposalRecordReader? value,
) {
  if (value == null || value.summary == null) {
    throw const FormatException('Missing editor draft proposal record');
  }
  final proposal = _decodeProposal(value.proposal);
  final summary = _decodeProposalSummary(value.summary!);
  final request = proposal.handoff.request;
  final linkedGeneration = proposal.handoff.parentLink.parentGeneration;
  if (summary.cardId != request.cardId ||
      summary.parentDraftId != proposal.handoff.parentLink.parentDraftId ||
      summary.childDraftId != request.draftId ||
      summary.childOperation != request.operation ||
      summary.retirementOperation != proposal.retirementOperation ||
      ((summary.status == EditorDraftHandoffProposalStatus.pending ||
              summary.status ==
                  EditorDraftHandoffProposalStatus.childCommitted) &&
          summary.parentGeneration != linkedGeneration) ||
      (summary.status == EditorDraftHandoffProposalStatus.parentRetired &&
          summary.parentGeneration != linkedGeneration + BigInt.one)) {
    throw const FormatException('Editor draft proposal record mismatch');
  }
  return EditorDraftHandoffProposalRecord(proposal: proposal, summary: summary);
}

EditorDraftHandoffProposalPage _decodeProposalPage(wire.EnvelopeReader value) {
  final rows = value.handoffProposalSummaries;
  if (rows == null ||
      value.nextCursor == null ||
      value.requestCursor == null ||
      value.requestLimit < 1 ||
      value.requestLimit > 32 ||
      rows.length > value.requestLimit ||
      !_proposalCursor(value.requestCursor!, allowEmpty: true) ||
      !_proposalCursor(value.nextCursor!, allowEmpty: true)) {
    throw const FormatException('Invalid editor draft proposal page');
  }
  final proposals = <EditorDraftHandoffProposalSummary>[
    for (final row in rows) _decodeProposalSummary(row),
  ];
  var cursor = value.requestCursor!;
  final seen = <String>{};
  for (final row in proposals) {
    final identity =
        '${row.cardId.length}:${row.cardId}${row.parentDraftId.length}:${row.parentDraftId}${row.childOperation}';
    if (row.cursor.compareTo(cursor) <= 0 || !seen.add(identity)) {
      throw const FormatException('Unordered or duplicate draft proposal');
    }
    cursor = row.cursor;
  }
  if (value.nextCursor!.isNotEmpty &&
      (proposals.isEmpty || value.nextCursor != proposals.last.cursor)) {
    throw const FormatException('Invalid next draft proposal cursor');
  }
  return EditorDraftHandoffProposalPage(
    proposals: proposals,
    nextCursor: value.nextCursor!,
    requestCursor: value.requestCursor!,
    requestLimit: value.requestLimit,
  );
}
