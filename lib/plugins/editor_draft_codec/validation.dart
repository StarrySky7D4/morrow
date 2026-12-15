part of '../editor_draft_codec.dart';

const int _maxTextBytes = 512 * 1024;
const int _maxAssets = 20;
const int _maxAliases = 8;
final BigInt _maxU64 = VersionedContentCodec.maxU64;

bool _same(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

void _digest(List<int> bytes, {required bool emptyAllowed}) {
  if (bytes.length != 32 && !(emptyAllowed && bytes.isEmpty)) {
    throw const FormatException('Invalid editor draft digest');
  }
  for (final byte in bytes) {
    if (byte < 0 || byte > 255) {
      throw const FormatException('Invalid editor draft digest byte');
    }
  }
}

// Dart strings are UTF-16. Its UTF-8 encoder can replace an unmatched
// surrogate, which would silently change the user's raw editor value.
void _string(String value, int maxBytes) {
  final units = value.codeUnits;
  for (var i = 0; i < units.length; i++) {
    final unit = units[i];
    if (unit >= 0xd800 && unit <= 0xdbff) {
      if (++i >= units.length || units[i] < 0xdc00 || units[i] > 0xdfff) {
        throw const FormatException('Unpaired editor draft surrogate');
      }
    } else if (unit >= 0xdc00 && unit <= 0xdfff) {
      throw const FormatException('Unpaired editor draft surrogate');
    }
  }
  if (utf8.encode(value).length > maxBytes) {
    throw const FormatException('Editor draft text limit');
  }
}

void _identity(String value) {
  _string(value, 256);
  if (value.isEmpty ||
      value.runes.any(
        (rune) =>
            rune < 0x20 ||
            (rune >= 0x7f && rune <= 0x9f) ||
            rune == 0x2f ||
            rune == 0x5c ||
            rune == 0x3a,
      )) {
    throw const FormatException('Invalid editor draft identity');
  }
}

void _u64(BigInt value, {bool positive = false, bool canBeMax = true}) {
  if (value < (positive ? BigInt.one : BigInt.zero) ||
      value > _maxU64 ||
      (!canBeMax && value == _maxU64)) {
    throw const FormatException('Editor draft unsigned value is out of range');
  }
}

void _text(EditorDraftTextValue value) {
  _string(value.text, _maxTextBytes);
  if (value.affinity < 0 || value.affinity > 1) {
    throw const FormatException('Invalid editor draft affinity');
  }
  final units = value.text.length;
  bool offset(int n) => n == -1 || (n >= 0 && n <= units);
  if (!offset(value.selectionBase) ||
      !offset(value.selectionExtent) ||
      !offset(value.composingStart) ||
      !offset(value.composingEnd) ||
      (value.composingStart >= 0 &&
          value.composingEnd >= 0 &&
          value.composingStart > value.composingEnd)) {
    throw const FormatException('Invalid editor draft UTF-16 offset');
  }
}

void _values(EditorDraftValues values) {
  for (final value in [
    values.title,
    values.description,
    values.hypothesis,
    values.conclusion,
    values.todos,
  ]) {
    _text(value);
  }
  _string(values.category, 16 * 1024);
  _string(values.stage, 16 * 1024);
}

void _selection(
  EditorDraftAssetSelection asset, {
  required bool hasPredecessor,
  required bool hasPrevious,
  required bool isNewCard,
}) {
  _identity(asset.assetId);
  if ((isNewCard &&
          (asset.origin == EditorDraftAssetOrigin.source ||
              asset.origin == EditorDraftAssetOrigin.predecessor)) ||
      (asset.origin == EditorDraftAssetOrigin.predecessor && !hasPredecessor) ||
      (asset.origin == EditorDraftAssetOrigin.previousDraft && !hasPrevious) ||
      (asset.origin == EditorDraftAssetOrigin.parentDraft &&
          (hasPrevious || hasPredecessor)) ||
      asset.aliases.length > _maxAliases) {
    throw const FormatException('Invalid editor draft asset origin');
  }
  for (final alias in asset.aliases) {
    _string(alias, 16 * 1024);
    if (alias.isEmpty) {
      throw const FormatException('Empty editor draft alias');
    }
  }
}

void _request(EditorDraftWriteRequest request) {
  _identity(request.cardId);
  _identity(request.draftId);
  _identity(request.operation);
  if (request.commitOperation.isNotEmpty) {
    _identity(request.commitOperation);
    if (request.commitOperation == request.operation ||
        request.commitOperation == request.predecessorOperation) {
      throw const FormatException('Draft and business operations must differ');
    }
  }
  if (request.captureScope.isNotEmpty) _identity(request.captureScope);
  if (request.captureEvents < 0 ||
      request.captureEvents > 1024 ||
      (request.captureScope.isEmpty && request.captureEvents != 0)) {
    throw const FormatException('Invalid draft capture identity');
  }
  _u64(request.expectedGeneration, canBeMax: false);
  final isNewCard = request.sourceKind == EditorDraftSourceKind.newCard;
  _u64(request.sourceRevision, positive: !isNewCard);
  if (isNewCard &&
      (request.sourceRevision != BigInt.zero ||
          request.predecessorOperation.isNotEmpty ||
          request.predecessorDigest.isNotEmpty)) {
    throw const FormatException('Invalid new-card draft source');
  }
  final hasPredecessor = request.predecessorOperation.isNotEmpty;
  if (hasPredecessor) _identity(request.predecessorOperation);
  _digest(request.predecessorDigest, emptyAllowed: !hasPredecessor);
  if (hasPredecessor != request.predecessorDigest.isNotEmpty) {
    throw const FormatException('Editor draft predecessor pair mismatch');
  }
  _values(request.values);
  if (request.assets.length > _maxAssets) {
    throw const FormatException('Editor draft asset limit');
  }
  final ids = <String>{};
  for (final asset in request.assets) {
    _selection(
      asset,
      hasPredecessor: hasPredecessor,
      hasPrevious: request.expectedGeneration > BigInt.zero,
      isNewCard: isNewCard,
    );
    if (!ids.add(asset.assetId)) {
      throw const FormatException('Duplicate editor draft asset');
    }
  }
}

void _linkShape(EditorDraftParentLink link) {
  for (final value in [
    link.parentDraftId,
    link.parentSaveOperation,
    link.committedOperation,
    link.childOperation,
  ]) {
    _identity(value);
  }
  _u64(link.parentGeneration, positive: true, canBeMax: false);
  _digest(link.parentRequestSha256, emptyAllowed: false);
  _digest(link.committedSha256, emptyAllowed: false);
}

void _parentLink(EditorDraftWriteRequest request, EditorDraftParentLink link) {
  _request(request);
  _linkShape(link);
  if (request.sourceKind != EditorDraftSourceKind.existingCard ||
      request.predecessorOperation.isNotEmpty ||
      request.predecessorDigest.isNotEmpty ||
      link.parentDraftId == request.draftId ||
      (request.expectedGeneration == BigInt.zero &&
          link.childOperation != request.operation)) {
    throw const FormatException('Invalid editor draft parent binding');
  }
}

MessageReader _read(Uint8List bytes) {
  if (bytes.length < 8 || bytes.length > EditorDraftCodec.maxFrameBytes) {
    throw const FormatException('Editor draft frame length');
  }
  final view = ByteData.sublistView(bytes);
  final count = view.getUint32(0, Endian.little) + 1;
  if (count > 512) throw const FormatException('Editor draft segment count');
  var total = ((count + 2) ~/ 2) * 8;
  if (total > bytes.length) {
    throw const FormatException('Editor draft frame header');
  }
  for (var i = 0; i < count; i++) {
    total += view.getUint32(4 + i * 4, Endian.little) * 8;
    if (total > bytes.length) {
      throw const FormatException('Editor draft segment length');
    }
  }
  if (total != bytes.length) {
    throw const FormatException('Trailing editor draft frame data');
  }
  return MessageReader.deserialize(
    bytes,
    MessageReaderOptions(
      traversalLimitInWords: EditorDraftCodec.maxFrameBytes ~/ 8 * 4,
      nestingLimit: 24,
      maxSegments: 512,
    ),
  );
}

void _header(int version, Uint8List? digest) {
  if (version != 1 ||
      digest == null ||
      !_same(digest, contract.editor_draft_apiDigest)) {
    throw const FormatException('Editor draft protocol mismatch');
  }
}
