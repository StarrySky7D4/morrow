import 'dart:math' as math;
import 'dart:typed_data';

/// Bounded little-endian frame assembly. A supervisor frame includes a kind
/// byte in its declared length. Neither header nor kind is part of the payload.
final class WorkbenchFrameBuffer {
  WorkbenchFrameBuffer({this.tagged = false});

  final bool tagged;
  final _header = Uint8List(4);
  int _headerBytes = 0;
  int? _kind;
  Uint8List? _payload;
  int _written = 0;

  bool get isNotEmpty => _headerBytes != 0;
  int get length => _headerBytes + (_kind == null ? 0 : 1) + _written;

  /// Consume at most one frame. The returned offset can point to another
  /// frame in the same chunk. The caller always retains ownership of [bytes].
  int append(List<int> bytes, int start, int limit, String sizeError) {
    if (_headerBytes < 4) {
      final n = math.min(4 - _headerBytes, bytes.length - start);
      _header.setRange(_headerBytes, _headerBytes + n, bytes, start);
      _headerBytes += n;
      start += n;
      if (_headerBytes != 4) return start;
    }
    final length = ByteData.sublistView(_header).getUint32(0, Endian.little);
    if (length == 0 || length > limit) throw FormatException(sizeError);
    if (tagged && _kind == null) {
      if (start == bytes.length) return start;
      _kind = bytes[start++];
    }
    final data = _payload ??= Uint8List(length - (tagged ? 1 : 0));
    final n = math.min(data.length - _written, bytes.length - start);
    data.setRange(_written, _written + n, bytes, start);
    _written += n;
    return start + n;
  }

  /// Transfer only complete frames. A transferred buffer is never reused.
  ({int? kind, Uint8List bytes})? take() {
    final data = _payload;
    if (data == null || _written != data.length) return null;
    final kind = _kind;
    _payload = null;
    clear();
    return (kind: kind, bytes: data);
  }

  void clear() {
    _header.fillRange(0, _headerBytes, 0);
    _headerBytes = 0;
    _kind = null;
    _payload?.fillRange(0, _written, 0);
    _payload = null;
    _written = 0;
  }
}
