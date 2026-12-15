part of '../editor_draft_codec.dart';

Uint8List _encodeArchiveMaintenance(
  EditorDraftRecord original,
  EditorDraftArchiveReceipt archive,
  String operation,
) {
  for (final id in [
    archive.cardId,
    archive.draftId,
    archive.operation,
    operation,
  ]) {
    _identity(id);
  }
  _u64(archive.generation, positive: true);
  _digest(archive.archiveSha256, emptyAllowed: false);
  _digest(archive.requestSha256, emptyAllowed: false);
  if (archive.archiveVersion != 1 ||
      operation == archive.operation ||
      original.active ||
      original.currentActive ||
      original.generation != original.currentGeneration ||
      archive.generation != original.generation ||
      original.request.cardId != archive.cardId ||
      original.request.draftId != archive.draftId ||
      !_same(original.requestSha256, archive.requestSha256)) {
    throw const FormatException(
      'Maintenance requires the exact retired version 1 archive',
    );
  }
  final message = MessageBuilder();
  final out = message.initRoot(wire.archiveMaintenanceRequestFactory);
  out.version = 1;
  out.digest = Uint8List.fromList(contract.editor_draft_apiDigest);
  out.cardId = archive.cardId;
  out.draftId = archive.draftId;
  out.generationBigInt = archive.generation;
  out.requestSha256 = Uint8List.fromList(archive.requestSha256);
  out.archiveOperation = archive.operation;
  out.archiveSha256 = Uint8List.fromList(archive.archiveSha256);
  out.operation = operation;
  final bytes = message.serialize();
  if (bytes.length > 4096) {
    throw const FormatException('Draft maintenance request limit');
  }
  return bytes;
}

EditorDraftHistoryPage _decodeHistory(wire.EnvelopeReader value) {
  if (value.history == null ||
      value.requestCursor == null ||
      value.nextCursor == null ||
      value.requestLimit < 1 ||
      value.requestLimit > 32 ||
      value.history!.length > value.requestLimit ||
      !_lineageCursor(value.requestCursor!, allowEmpty: true) ||
      !_lineageCursor(value.nextCursor!, allowEmpty: true) ||
      value.unarchivedCount > 256 ||
      value.archivedCount > 4096 ||
      value.archivedBytesBigInt > BigInt.from(64 * 1024 * 1024)) {
    throw const FormatException('Invalid draft history bounds');
  }
  var previous = value.requestCursor!;
  final seen = <(String, String)>{};
  final rows = <EditorDraftHistoryRow>[];
  for (final row in value.history!) {
    if (row.cardId == null ||
        row.draftId == null ||
        row.requestSha256 == null ||
        row.title == null ||
        row.preview == null ||
        row.archiveOperation == null ||
        row.cursor == null ||
        row.generationBigInt <= BigInt.zero ||
        !_lineageCursor(row.cursor!) ||
        row.cursor!.compareTo(previous) <= 0 ||
        !seen.add((row.cardId!, row.draftId!))) {
      throw const FormatException('Invalid draft history row');
    }
    _identity(row.cardId!);
    _identity(row.draftId!);
    _string(row.title!, 1024);
    _string(row.preview!, 1024);
    if (row.archiveOperation!.isNotEmpty) _identity(row.archiveOperation!);
    _digest(row.requestSha256!, emptyAllowed: false);
    rows.add(
      EditorDraftHistoryRow(
        cardId: row.cardId!,
        draftId: row.draftId!,
        generation: row.generationBigInt,
        requestSha256: row.requestSha256!,
        archiveOperation: row.archiveOperation!,
        title: row.title!,
        preview: row.preview!,
        cursor: row.cursor!,
      ),
    );
    previous = row.cursor!;
  }
  if (value.nextCursor!.isNotEmpty &&
      (rows.isEmpty || value.nextCursor != rows.last.cursor)) {
    throw const FormatException('Invalid next draft history cursor');
  }
  return EditorDraftHistoryPage(
    rows: rows,
    requestCursor: value.requestCursor!,
    nextCursor: value.nextCursor!,
    requestLimit: value.requestLimit,
    unarchivedCount: value.unarchivedCount,
    archivedCount: value.archivedCount,
    archivedBytes: value.archivedBytesBigInt,
  );
}
