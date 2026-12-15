part of '../editor_draft_codec.dart';

EditorDraftParentRetirement _decodeRetirement(
  wire.ParentRetirementReader? value,
  EditorDraftWriteRequest request,
  BigInt generation,
  bool active,
) {
  if (value == null ||
      value.childDraftId == null ||
      value.childOperation == null ||
      value.operation == null) {
    throw const FormatException('Missing editor draft parent retirement');
  }
  for (final id in [
    value.childDraftId!,
    value.childOperation!,
    value.operation!,
  ]) {
    _identity(id);
  }
  final parentGeneration = value.parentGenerationBigInt;
  _u64(parentGeneration, positive: true, canBeMax: false);
  if (active ||
      value.childDraftId == request.draftId ||
      parentGeneration + BigInt.one != generation ||
      parentGeneration != request.expectedGeneration + BigInt.one) {
    throw const FormatException('Invalid editor draft parent retirement');
  }
  return EditorDraftParentRetirement(
    childDraftId: value.childDraftId!,
    childOperation: value.childOperation!,
    operation: value.operation!,
    parentGeneration: parentGeneration,
  );
}

bool _sameSelection(EditorDraftAssetSelection a, EditorDraftAssetSelection b) {
  if (a.origin != b.origin ||
      a.assetId != b.assetId ||
      a.aliases.length != b.aliases.length) {
    return false;
  }
  for (var i = 0; i < a.aliases.length; i++) {
    if (a.aliases[i] != b.aliases[i]) return false;
  }
  return true;
}

EditorDraftStoredAsset _decodeStoredAsset(
  wire.StoredAssetReader value,
  EditorDraftWriteRequest request,
) {
  if (value.name == null || value.mediaType == null || value.sha256 == null) {
    throw const FormatException('Missing stored editor draft asset');
  }
  final selection = _decodeSelection(
    value.selection,
    hasPredecessor: request.predecessorOperation.isNotEmpty,
    hasPrevious: request.expectedGeneration > BigInt.zero,
    isNewCard: request.sourceKind == EditorDraftSourceKind.newCard,
  );
  _string(value.name!, 16 * 1024);
  _string(value.mediaType!, 1024);
  _digest(value.sha256!, emptyAllowed: false);
  final bytes = value.bytesBigInt;
  if (bytes > BigInt.from(64 * 1024 * 1024)) {
    throw const FormatException('Stored editor draft asset budget');
  }
  return EditorDraftStoredAsset(
    selection: selection,
    name: value.name!,
    mediaType: value.mediaType!,
    bytes: bytes,
    sha256: value.sha256!,
  );
}

EditorDraftRecord _decodeRecord(wire.RecordReader? value) {
  if (value == null) {
    throw const FormatException('Missing editor draft record');
  }
  final request = _decodeRequest(value.request);
  final generation = value.generationBigInt;
  final current = value.currentGenerationBigInt;
  final source = value.sourceRevisionBigInt;
  final predecessor = value.predecessorRevisionBigInt;
  if (generation == BigInt.zero ||
      current < generation ||
      (request.sourceKind == EditorDraftSourceKind.newCard
          ? value.sourceFormat != 0
          : value.sourceFormat < 1 || value.sourceFormat > 2) ||
      source != request.sourceRevision ||
      value.sourceSha256 == null ||
      value.predecessorSha256 == null ||
      value.requestSha256 == null) {
    throw const FormatException('Invalid editor draft record identity');
  }
  _digest(value.requestSha256!, emptyAllowed: false);
  final isNewCard = request.sourceKind == EditorDraftSourceKind.newCard;
  _digest(value.sourceSha256!, emptyAllowed: isNewCard);
  if (isNewCard && value.sourceSha256!.isNotEmpty) {
    throw const FormatException('New-card draft has a source hash');
  }
  final hasPredecessor = request.predecessorOperation.isNotEmpty;
  _digest(value.predecessorSha256!, emptyAllowed: !hasPredecessor);
  if (hasPredecessor != value.predecessorSha256!.isNotEmpty ||
      (hasPredecessor && predecessor != source + BigInt.one) ||
      (!hasPredecessor && predecessor != BigInt.zero) ||
      generation !=
          request.expectedGeneration + BigInt.from(value.active ? 1 : 2) ||
      (!value.repeated &&
          (current != generation || value.currentActive != value.active))) {
    throw const FormatException('Invalid editor draft record revision');
  }
  if (value.assets != null && value.assets!.length > _maxAssets) {
    throw const FormatException('Stored editor draft asset limit');
  }
  final assets = <EditorDraftStoredAsset>[
    for (final item in value.assets ?? <wire.StoredAssetReader>[])
      _decodeStoredAsset(item, request),
  ];
  if (assets.length != request.assets.length) {
    throw const FormatException('Editor draft selected assets changed');
  }
  for (var i = 0; i < assets.length; i++) {
    if (!_sameSelection(assets[i].selection, request.assets[i])) {
      throw const FormatException('Editor draft selected asset mismatch');
    }
  }
  final parentLink = value.parentLink == null
      ? null
      : _decodeParentLink(value.parentLink, request);
  final resumeLink = value.resumeLink == null
      ? null
      : _decodeResumeLink(value.resumeLink, request);
  if (parentLink != null && resumeLink != null) {
    throw const FormatException(
      'A child cannot have two parent relation kinds',
    );
  }
  if ((parentLink == null &&
          resumeLink == null &&
          request.assets.any(
            (asset) => asset.origin == EditorDraftAssetOrigin.parentDraft,
          )) ||
      (request.expectedGeneration > BigInt.zero &&
          request.assets.any(
            (asset) => asset.origin == EditorDraftAssetOrigin.parentDraft,
          ))) {
    throw const FormatException('Unbound editor draft parent asset');
  }
  final retirement = value.retirement == null
      ? null
      : _decodeRetirement(value.retirement, request, generation, value.active);

  final discard = value.discardOperation ?? '';
  if (discard.isNotEmpty) {
    _identity(discard);
    if (value.active ||
        retirement != null ||
        discard == request.operation ||
        discard == request.commitOperation) {
      throw const FormatException('Invalid ordinary draft retirement receipt');
    }
  }
  return EditorDraftRecord(
    request: request,
    generation: generation,
    active: value.active,
    currentGeneration: current,
    currentActive: value.currentActive,
    repeated: value.repeated,
    sourceFormat: value.sourceFormat,
    sourceRevision: source,
    sourceSha256: value.sourceSha256!,
    predecessorRevision: predecessor,
    predecessorSha256: value.predecessorSha256!,
    assets: assets,
    requestSha256: value.requestSha256!,
    parentLink: parentLink,
    resumeLink: resumeLink,
    retirement: retirement,
    discardOperation: discard,
  );
}

EditorDraftSummary _decodeSummary(wire.SummaryReader value) {
  if (value.cardId == null || value.draftId == null) {
    throw const FormatException('Missing editor draft summary');
  }
  _identity(value.cardId!);
  _identity(value.draftId!);
  final generation = value.generationBigInt;
  _u64(generation, positive: true);
  return EditorDraftSummary(
    cardId: value.cardId!,
    draftId: value.draftId!,
    generation: generation,
    active: value.active,
  );
}

EditorDraftImportedAsset _decodeImported(wire.ImportedAssetReader? value) {
  if (value == null ||
      value.id == null ||
      value.name == null ||
      value.kind == null) {
    throw const FormatException('Missing imported editor draft asset');
  }
  _identity(value.id!);
  _string(value.name!, 16 * 1024);
  _string(value.kind!, 1024);
  return EditorDraftImportedAsset(
    id: value.id!,
    name: value.name!,
    kind: value.kind!,
    bytes: value.bytesBigInt,
  );
}
