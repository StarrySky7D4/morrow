part of '../editor_draft_codec.dart';

bool _lineageCursor(String value, {bool allowEmpty = false}) =>
    (allowEmpty && value.isEmpty) ||
    RegExp(r'^morrow-host-editor-draft-[0-9a-f]{64}$').hasMatch(value);

void _validateRetirement(EditorDraftRetirementRequest request) {
  for (final id in [
    request.cardId,
    request.childDraftId,
    request.parentDraftId,
    request.childOperation,
    request.operation,
  ]) {
    _identity(id);
  }
  _u64(request.parentGeneration, positive: true, canBeMax: false);
  if (request.childDraftId == request.parentDraftId) {
    throw const FormatException('Parent and child draft IDs must differ');
  }
}

void _validateLineagePageRequest({String cursor = '', int limit = 32}) {
  if (!_lineageCursor(cursor, allowEmpty: true) || limit < 1 || limit > 32) {
    throw const FormatException('Invalid editor draft lineage page request');
  }
}

EditorDraftLineage _decodeLineage(wire.LineageReader value) {
  if (value.cardId == null ||
      value.childDraftId == null ||
      value.cursor == null) {
    throw const FormatException('Missing editor draft lineage identity');
  }
  _identity(value.cardId!);
  _identity(value.childDraftId!);
  final childGeneration = value.childGenerationBigInt;
  final parentGeneration = value.parentGenerationBigInt;
  _u64(childGeneration, positive: true);
  _u64(parentGeneration, positive: true);
  final link = _decodeParentLink(value.parentLink, null);
  if (link.parentDraftId == value.childDraftId ||
      parentGeneration < link.parentGeneration ||
      (value.parentActive
          ? parentGeneration != link.parentGeneration
          : parentGeneration != link.parentGeneration + BigInt.one) ||
      !_lineageCursor(value.cursor!)) {
    throw const FormatException('Invalid editor draft lineage');
  }
  return EditorDraftLineage(
    cardId: value.cardId!,
    childDraftId: value.childDraftId!,
    childGeneration: childGeneration,
    childActive: value.childActive,
    parentGeneration: parentGeneration,
    parentActive: value.parentActive,
    parentLink: link,
    cursor: value.cursor!,
  );
}

EditorDraftLineagePage _decodeLineagePage(wire.EnvelopeReader value) {
  if (value.lineages == null ||
      value.nextCursor == null ||
      value.requestCursor == null ||
      value.requestLimit < 1 ||
      value.requestLimit > 32 ||
      value.lineages!.length > value.requestLimit ||
      !_lineageCursor(value.requestCursor!, allowEmpty: true) ||
      !_lineageCursor(value.nextCursor!, allowEmpty: true)) {
    throw const FormatException('Invalid editor draft lineage page');
  }
  final entries = <EditorDraftLineage>[
    for (final row in value.lineages!) _decodeLineage(row),
  ];
  var cursor = value.requestCursor!;
  final seen = <String>{};
  for (final row in entries) {
    if (row.cursor.compareTo(cursor) <= 0 ||
        !seen.add('${row.cardId.length}:${row.cardId}${row.childDraftId}')) {
      throw const FormatException('Unordered or duplicate draft lineage');
    }
    cursor = row.cursor;
  }
  if (value.nextCursor!.isNotEmpty &&
      (entries.isEmpty || value.nextCursor != entries.last.cursor)) {
    throw const FormatException('Invalid next editor draft lineage cursor');
  }
  return EditorDraftLineagePage(
    lineages: entries,
    nextCursor: value.nextCursor!,
    requestCursor: value.requestCursor!,
    requestLimit: value.requestLimit,
  );
}
