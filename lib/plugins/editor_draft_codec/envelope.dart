part of '../editor_draft_codec.dart';

EditorDraftEnvelope _decodeEnvelope(Uint8List bytes) {
  try {
    final value = _read(bytes).getRoot(wire.envelopeFactory);
    _header(value.version, value.digest);
    if (value.kind == null ||
        value.cardId == null ||
        value.draftId == null ||
        value.operation == null) {
      throw const FormatException('Missing editor draft envelope identity');
    }
    final kind = EditorDraftResultKind.values[value.kind!.index];
    final cardId = value.cardId!;
    final draftId = value.draftId!;
    final operation = value.operation!;
    final expected = value.expectedGenerationBigInt;
    EditorDraftRecord? record;
    List<EditorDraftSummary>? summaries;
    EditorDraftImportedAsset? asset;
    EditorDraftLineagePage? lineagePage;
    EditorDraftHandoffProposalRecord? handoffProposal;
    EditorDraftHandoffProposalPage? handoffProposalPage;
    EditorDraftArchiveReceipt? archive;
    EditorDraftHistoryPage? history;
    EditorDraftArchiveMaintenanceReceipt? archiveMaintenance;
    if ((kind != EditorDraftResultKind.archiveMaintenance &&
            value.archiveMaintenance != null) ||
        (kind != EditorDraftResultKind.archive && value.archive != null) ||
        (kind != EditorDraftResultKind.history &&
            (value.history != null ||
                value.unarchivedCount != 0 ||
                value.archivedCount != 0 ||
                value.archivedBytesBigInt != BigInt.zero))) {
      throw const FormatException('Unexpected draft archive data');
    }
    if (kind != EditorDraftResultKind.handoffProposal &&
        value.handoffProposal != null) {
      throw const FormatException('Unexpected editor draft proposal record');
    }
    if (kind != EditorDraftResultKind.handoffProposals &&
        value.handoffProposalSummaries != null) {
      throw const FormatException('Unexpected editor draft proposal summaries');
    }
    if (kind != EditorDraftResultKind.lineages &&
        kind != EditorDraftResultKind.handoffProposals &&
        kind != EditorDraftResultKind.history &&
        (value.lineages != null ||
            value.nextCursor != null ||
            value.requestCursor != null ||
            value.requestLimit != 0)) {
      throw const FormatException('Unexpected editor draft lineage data');
    }
    switch (kind) {
      case EditorDraftResultKind.absent:
        _identity(cardId);
        _identity(draftId);
        // A draft read has no operation; a missing proposal inspect retains
        // its original child operation so the caller can bind the reply.
        if (operation.isNotEmpty) {
          _identity(operation);
        }
        if ((operation.isNotEmpty && expected != BigInt.zero) ||
            value.record != null ||
            value.summaries != null ||
            value.asset != null) {
          throw const FormatException('Invalid absent editor draft');
        }
      case EditorDraftResultKind.record:
        _identity(cardId);
        _identity(draftId);
        if (value.summaries != null || value.asset != null) {
          throw const FormatException('Invalid editor draft record envelope');
        }
        record = _decodeRecord(value.record);
        if (record.request.cardId != cardId ||
            record.request.draftId != draftId) {
          throw const FormatException('Editor draft envelope target mismatch');
        }
      case EditorDraftResultKind.list:
        if (cardId.isNotEmpty ||
            draftId.isNotEmpty ||
            operation.isNotEmpty ||
            expected != BigInt.zero ||
            value.record != null ||
            value.summaries == null ||
            value.asset != null ||
            value.summaries!.length > 16) {
          throw const FormatException('Invalid editor draft list envelope');
        }
        summaries = [for (final row in value.summaries!) _decodeSummary(row)];
        final seen = <String>{};
        for (final row in summaries) {
          if (!row.active ||
              !seen.add('${row.cardId.length}:${row.cardId}${row.draftId}')) {
            throw const FormatException(
              'Duplicate or inactive editor draft summary',
            );
          }
        }
      case EditorDraftResultKind.imported:
        _identity(cardId);
        _identity(draftId);
        if (operation.isNotEmpty ||
            value.record != null ||
            value.summaries != null) {
          throw const FormatException('Invalid imported draft envelope');
        }
        asset = _decodeImported(value.asset);
      case EditorDraftResultKind.exported:
        _identity(cardId);
        _identity(draftId);
        if (operation.isNotEmpty ||
            value.record != null ||
            value.summaries != null ||
            value.asset != null) {
          throw const FormatException('Invalid exported draft envelope');
        }
      case EditorDraftResultKind.lineages:
        if (cardId.isNotEmpty ||
            draftId.isNotEmpty ||
            operation.isNotEmpty ||
            expected != BigInt.zero ||
            value.record != null ||
            value.summaries != null ||
            value.asset != null) {
          throw const FormatException('Invalid editor draft lineages envelope');
        }
        lineagePage = _decodeLineagePage(value);
      case EditorDraftResultKind.handoffProposal:
        _identity(cardId);
        _identity(draftId);
        _identity(operation);
        if (expected != BigInt.zero ||
            value.record != null ||
            value.summaries != null ||
            value.asset != null) {
          throw const FormatException('Invalid draft proposal record envelope');
        }
        handoffProposal = _decodeProposalRecord(value.handoffProposal);
        final summary = handoffProposal.summary;
        if (summary.cardId != cardId ||
            summary.parentDraftId != draftId ||
            summary.childOperation != operation) {
          throw const FormatException(
            'Draft proposal envelope target mismatch',
          );
        }
      case EditorDraftResultKind.handoffProposals:
        if (cardId.isNotEmpty ||
            draftId.isNotEmpty ||
            operation.isNotEmpty ||
            expected != BigInt.zero ||
            value.lineages != null ||
            value.record != null ||
            value.summaries != null ||
            value.asset != null) {
          throw const FormatException('Invalid draft proposal page envelope');
        }
        handoffProposalPage = _decodeProposalPage(value);
      case EditorDraftResultKind.archive:
        _identity(cardId);
        _identity(draftId);
        if (operation.isNotEmpty) _identity(operation);
        if (value.record != null ||
            value.summaries != null ||
            value.asset != null) {
          throw const FormatException('Invalid draft archive envelope');
        }
        if (value.archive != null) {
          final item = value.archive!;
          if (item.cardId != cardId ||
              item.draftId != draftId ||
              item.operation == null ||
              item.requestSha256 == null ||
              item.slotSha256 == null ||
              item.generationBigInt <= BigInt.zero ||
              ![1, 2].contains(item.archiveVersion) ||
              item.archiveSha256 == null ||
              item.legacyAuxiliaryCount > 4864 ||
              (item.archiveVersion == 2 && item.legacyAuxiliaryCount != 0)) {
            throw const FormatException('Invalid draft archive receipt');
          }
          _identity(item.operation!);
          _digest(item.requestSha256!, emptyAllowed: false);
          _digest(item.slotSha256!, emptyAllowed: false);
          _digest(item.archiveSha256!, emptyAllowed: false);
          archive = EditorDraftArchiveReceipt(
            archiveVersion: item.archiveVersion,
            archiveSha256: item.archiveSha256!,
            legacyAuxiliaryCount: item.legacyAuxiliaryCount,
            cardId: cardId,
            draftId: draftId,
            generation: item.generationBigInt,
            requestSha256: item.requestSha256!,
            slotSha256: item.slotSha256!,
            operation: item.operation!,
            repeated: item.repeated,
          );
        }
        if (operation.isEmpty
            ? (expected != BigInt.zero ||
                  (archive != null && !archive.repeated))
            : (expected <= BigInt.zero ||
                  archive == null ||
                  archive.operation != operation ||
                  archive.generation != expected)) {
          throw const FormatException(
            'Draft archive receipt changed operation',
          );
        }
      case EditorDraftResultKind.archiveMaintenance:
        _identity(cardId);
        _identity(draftId);
        if (operation.isNotEmpty) _identity(operation);
        if (value.record != null ||
            value.summaries != null ||
            value.asset != null ||
            value.lineages != null ||
            value.handoffProposal != null) {
          throw const FormatException('Unexpected draft maintenance envelope');
        }
        final item = value.archiveMaintenance;
        if (item != null) {
          final request = item.request;
          if (request == null ||
              request.cardId != cardId ||
              request.draftId != draftId ||
              request.archiveOperation == null ||
              request.operation == null ||
              request.requestSha256 == null ||
              request.archiveSha256 == null ||
              item.auxiliarySha256 == null) {
            throw const FormatException('Missing draft maintenance binding');
          }
          _header(request.version, request.digest);
          _identity(request.archiveOperation!);
          _identity(request.operation!);
          _digest(request.requestSha256!, emptyAllowed: false);
          _digest(request.archiveSha256!, emptyAllowed: false);
          _digest(item.auxiliarySha256!, emptyAllowed: false);
          _u64(request.generationBigInt, positive: true);
          _u64(item.auxiliaryBytesBigInt, positive: true);
          if (request.archiveOperation == request.operation ||
              item.auxiliaryCount == 0 ||
              item.auxiliaryCount > 4096 ||
              item.auxiliaryBytesBigInt > BigInt.from(64 * 1024 * 1024)) {
            throw const FormatException('Invalid draft maintenance accounting');
          }
          archiveMaintenance = EditorDraftArchiveMaintenanceReceipt(
            cardId: cardId,
            draftId: draftId,
            generation: request.generationBigInt,
            requestSha256: request.requestSha256!,
            archiveOperation: request.archiveOperation!,
            archiveSha256: request.archiveSha256!,
            operation: request.operation!,
            auxiliaryCount: item.auxiliaryCount,
            auxiliaryBytes: item.auxiliaryBytesBigInt,
            auxiliarySha256: item.auxiliarySha256!,
            repeated: item.repeated,
          );
        }
        if (operation.isEmpty
            ? (expected != BigInt.zero ||
                  (archiveMaintenance != null && !archiveMaintenance.repeated))
            : (expected <= BigInt.zero ||
                  archiveMaintenance == null ||
                  archiveMaintenance.operation != operation ||
                  archiveMaintenance.generation != expected)) {
          throw const FormatException(
            'Draft maintenance receipt changed operation',
          );
        }
      case EditorDraftResultKind.history:
        if (cardId.isNotEmpty ||
            draftId.isNotEmpty ||
            operation.isNotEmpty ||
            expected != BigInt.zero ||
            value.record != null ||
            value.summaries != null ||
            value.asset != null ||
            value.lineages != null) {
          throw const FormatException('Invalid draft history envelope');
        }
        history = _decodeHistory(value);
    }
    return EditorDraftEnvelope(
      kind: kind,
      cardId: cardId,
      draftId: draftId,
      operation: operation,
      expectedGeneration: expected,
      record: record,
      summaries: summaries,
      asset: asset,
      lineagePage: lineagePage,
      handoffProposal: handoffProposal,
      handoffProposalPage: handoffProposalPage,
      archive: archive,
      history: history,
      archiveMaintenance: archiveMaintenance,
    );
  } on FormatException {
    rethrow;
  } catch (_) {
    throw const FormatException('Malformed editor draft envelope');
  }
}
