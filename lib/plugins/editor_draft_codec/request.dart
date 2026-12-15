part of '../editor_draft_codec.dart';

void _writeText(wire.TextValueBuilder out, EditorDraftTextValue value) {
  out.text = value.text;
  out.selectionBase = value.selectionBase;
  out.selectionExtent = value.selectionExtent;
  out.affinity = value.affinity;
  out.directional = value.directional;
  out.composingStart = value.composingStart;
  out.composingEnd = value.composingEnd;
}

void _writeValues(wire.ValuesBuilder out, EditorDraftValues values) {
  _writeText(out.initTitle(), values.title);
  _writeText(out.initDescription(), values.description);
  _writeText(out.initHypothesis(), values.hypothesis);
  _writeText(out.initConclusion(), values.conclusion);
  _writeText(out.initTodos(), values.todos);
  out.category = values.category;
  out.stage = values.stage;
}

void _writeSelection(
  wire.AssetSelectionBuilder out,
  EditorDraftAssetSelection value,
) {
  out.origin = value.origin.index;
  out.assetId = value.assetId;
  final aliases = out.initAliases(value.aliases.length);
  for (var i = 0; i < value.aliases.length; i++) {
    aliases[i] = value.aliases[i];
  }
}

void _writeRequest(
  wire.WriteRequestBuilder out,
  EditorDraftWriteRequest request,
) {
  out.version = 1;
  out.digest = Uint8List.fromList(contract.editor_draft_apiDigest);
  out.cardId = request.cardId;
  out.draftId = request.draftId;
  out.operation = request.operation;
  out.expectedGenerationBigInt = request.expectedGeneration;
  out.sourceRevisionBigInt = request.sourceRevision;
  out.sourceKind = request.sourceKind.index;
  out.commitOperation = request.commitOperation;
  out.captureScope = request.captureScope;
  out.captureEventsBigInt = BigInt.from(request.captureEvents);
  out.predecessorOperation = request.predecessorOperation;
  out.predecessorDigest = Uint8List.fromList(request.predecessorDigest);
  _writeValues(out.initValues(), request.values);
  final assets = out.initAssets(request.assets.length);
  for (var i = 0; i < request.assets.length; i++) {
    _writeSelection(assets[i], request.assets[i]);
  }
}

void _writeParentLink(wire.ParentLinkBuilder out, EditorDraftParentLink link) {
  out.parentDraftId = link.parentDraftId;
  out.parentGenerationBigInt = link.parentGeneration;
  out.parentSaveOperation = link.parentSaveOperation;
  out.parentRequestSha256 = Uint8List.fromList(link.parentRequestSha256);
  out.committedOperation = link.committedOperation;
  out.committedSha256 = Uint8List.fromList(link.committedSha256);
  out.childOperation = link.childOperation;
}

Uint8List _encodeWrite(EditorDraftWriteRequest request) {
  _request(request);
  final message = MessageBuilder();
  _writeRequest(message.initRoot(wire.writeRequestFactory), request);
  final bytes = message.serialize();
  if (bytes.length > EditorDraftCodec.maxFrameBytes) {
    throw const FormatException('Editor draft transfer frame limit');
  }
  return bytes;
}

EditorDraftTextValue _decodeText(wire.TextValueReader? value) {
  if (value == null || value.text == null) {
    throw const FormatException('Missing editor draft text value');
  }
  final result = EditorDraftTextValue(
    text: value.text!,
    selectionBase: value.selectionBase,
    selectionExtent: value.selectionExtent,
    affinity: value.affinity,
    directional: value.directional,
    composingStart: value.composingStart,
    composingEnd: value.composingEnd,
  );
  _text(result);
  return result;
}

EditorDraftValues _decodeValues(wire.ValuesReader? value) {
  if (value == null || value.category == null || value.stage == null) {
    throw const FormatException('Missing editor draft values');
  }
  final result = EditorDraftValues(
    title: _decodeText(value.title),
    description: _decodeText(value.description),
    hypothesis: _decodeText(value.hypothesis),
    conclusion: _decodeText(value.conclusion),
    todos: _decodeText(value.todos),
    category: value.category!,
    stage: value.stage!,
  );
  _values(result);
  return result;
}

List<String> _aliases(ListReader<String?>? values) {
  if (values != null && values.length > _maxAliases) {
    throw const FormatException('Editor draft alias limit');
  }
  final result = <String>[];
  for (final alias in values ?? <String?>[]) {
    if (alias == null) {
      throw const FormatException('Missing editor draft alias');
    }
    result.add(alias);
  }
  return result;
}

EditorDraftAssetSelection _decodeSelection(
  wire.AssetSelectionReader? value, {
  required bool hasPredecessor,
  required bool hasPrevious,
  required bool isNewCard,
}) {
  if (value == null ||
      value.assetId == null ||
      value.origin >= EditorDraftAssetOrigin.values.length) {
    throw const FormatException('Missing editor draft asset selection');
  }
  final result = EditorDraftAssetSelection(
    origin: EditorDraftAssetOrigin.values[value.origin],
    assetId: value.assetId!,
    aliases: _aliases(value.aliases),
  );
  _selection(
    result,
    hasPredecessor: hasPredecessor,
    hasPrevious: hasPrevious,
    isNewCard: isNewCard,
  );
  return result;
}

EditorDraftWriteRequest _decodeRequest(wire.WriteRequestReader? value) {
  if (value == null) {
    throw const FormatException('Missing editor draft request');
  }
  _header(value.version, value.digest);
  if (value.cardId == null ||
      value.draftId == null ||
      value.operation == null ||
      value.predecessorOperation == null ||
      value.predecessorDigest == null) {
    throw const FormatException('Missing editor draft request identity');
  }
  if (value.assets != null && value.assets!.length > _maxAssets) {
    throw const FormatException('Editor draft asset limit');
  }
  if (value.sourceKind >= EditorDraftSourceKind.values.length) {
    throw const FormatException('Unknown editor draft source kind');
  }
  final sourceKind = EditorDraftSourceKind.values[value.sourceKind];
  final hasPredecessor = value.predecessorOperation!.isNotEmpty;
  final expected = value.expectedGenerationBigInt;
  final result = EditorDraftWriteRequest(
    cardId: value.cardId!,
    draftId: value.draftId!,
    operation: value.operation!,
    expectedGeneration: expected,
    sourceRevision: value.sourceRevisionBigInt,
    sourceKind: sourceKind,
    commitOperation: value.commitOperation ?? '',
    captureScope: value.captureScope ?? '',
    captureEvents: value.captureEventsBigInt > BigInt.from(1024)
        ? throw const FormatException('Draft capture event count overflow')
        : value.captureEventsBigInt.toInt(),
    predecessorOperation: value.predecessorOperation!,
    predecessorDigest: value.predecessorDigest!,
    values: _decodeValues(value.values),
    assets: [
      for (final item in value.assets ?? <wire.AssetSelectionReader>[])
        _decodeSelection(
          item,
          hasPredecessor: hasPredecessor,
          hasPrevious: expected > BigInt.zero,
          isNewCard: sourceKind == EditorDraftSourceKind.newCard,
        ),
    ],
  );
  _request(result);
  return result;
}
