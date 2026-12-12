import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:morrow_studio/plugins/workbench_frame_buffer.dart';

Uint8List packet(List<int> body, {int? kind}) {
  final len = body.length + (kind == null ? 0 : 1);
  final data = Uint8List(len + 4);
  ByteData.sublistView(data).setUint32(0, len, Endian.little);
  if (kind != null) data[4] = kind;
  data.setRange(data.length - body.length, data.length, body);
  return data;
}

void main() {
  test('multiple supervisor frames at every possible chunk boundary', () {
    final raw = Uint8List.fromList([
      ...packet([9, 0, 3], kind: 1),
      ...packet([], kind: 3),
      ...packet([22, 4], kind: 2),
    ]);
    for (var split = 0; split <= raw.length; split++) {
      final decoder = WorkbenchFrameBuffer(tagged: true);
      final replies = <({int? kind, Uint8List bytes})>[];
      for (final piece in [raw.sublist(0, split), raw.sublist(split)]) {
        var offset = 0;
        while (offset != piece.length) {
          final next = decoder.append(piece, offset, 4, 'limit');
          expect(next, greaterThan(offset));
          offset = next;
          final frame = decoder.take();
          if (frame != null) replies.add(frame);
        }
        piece.fillRange(0, piece.length, 0);
      }
      expect(decoder.isNotEmpty, isFalse);
      expect(replies.map((r) => r.kind), [1, 3, 2]);
      expect(replies[0].bytes, [9, 0, 3]);
      expect(replies[1].bytes, isEmpty);
      expect(replies[2].bytes, [22, 4]);
      expect(replies[0].bytes.buffer.lengthInBytes, 3);
    }
  });

  test('split length checks and partial state never survive clear', () {
    for (final tagged in [false, true]) {
      final decoder = WorkbenchFrameBuffer(tagged: tagged);
      for (final declared in [0, 33, 0xffffffff]) {
        final header = Uint8List(4);
        ByteData.sublistView(header).setUint32(0, declared, Endian.little);
        expect(decoder.append(header.sublist(0, 3), 0, 32, 'limit'), 3);
        expect(decoder.isNotEmpty, isTrue);
        expect(decoder.take(), isNull);
        expect(
          () => decoder.append(header, 3, 32, 'limit'),
          throwsFormatException,
        );
        decoder.clear();
        expect(decoder.length, 0);
      }
      final raw = packet([4, 5, 6], kind: tagged ? 1 : null);
      for (var n = 1; n < raw.length; n++) {
        expect(decoder.append(raw.sublist(0, n), 0, 32, 'limit'), n);
        expect(decoder.length, n);
        expect(decoder.take(), isNull);
        decoder.clear();
        expect(decoder.isNotEmpty, isFalse);
      }
      expect(decoder.append(raw, 0, 32, 'limit'), raw.length);
      expect(decoder.take()!.bytes, [4, 5, 6]);
      expect(decoder.take(), isNull);
    }
  });

  test('maximum response has independent bytes after fragmented delivery', () {
    const cap = 128 * 1024;
    final payload = Uint8List.fromList(List.generate(cap, (i) => i % 251));
    final raw = packet(payload);
    final decoder = WorkbenchFrameBuffer();
    for (var start = 0; start < raw.length; start += 16384) {
      final end = (start + 16384).clamp(0, raw.length);
      final piece = Uint8List.sublistView(raw, start, end);
      expect(decoder.append(piece, 0, cap, 'limit'), piece.length);
      piece.fillRange(0, piece.length, 0);
      if (end < raw.length) expect(decoder.take(), isNull);
    }
    final packet1 = decoder.take()!;
    expect(packet1.kind, isNull);
    expect(packet1.bytes, payload);
    final next = packet([31]);
    expect(decoder.append([...next, 73], 0, cap, 'limit'), next.length);
    expect(decoder.take()!.bytes, [31]);
    expect(packet1.bytes, payload);
  });
}
