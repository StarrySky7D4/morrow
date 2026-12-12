import 'package:flutter_test/flutter_test.dart';
import 'package:morrow_studio/plugins/versioned_content_scan.dart';

String _longId(int index) => '${'卡' * 82}${index.toString().padLeft(10, '0')}';

// A real host may shorten any page to keep the complete reply within 128 KiB.
List<String> _deliver(List<String> ids, {int frameItems = 4096}) {
  final result = VersionedQueryCollector();
  var offset = 0;
  while (offset < ids.length) {
    final count = result.limit.clamp(1, frameItems);
    final end = (offset + count).clamp(0, ids.length);
    result.addPage(
      ids.getRange(offset, end),
      end == ids.length ? '' : 'cursor-$end',
    );
    offset = end;
  }
  return result.finish();
}

void main() {
  test('first page requests 128 and subsequent pages request 4096', () {
    final result = VersionedQueryCollector();
    expect(result.cursor, isEmpty);
    expect(result.limit, 128);
    result.addPage(['z'], 'one');
    expect(result.cursor, 'one');
    expect(result.limit, 4096);
    expect(result.finish, throwsStateError);
    result.addPage(['b'], 'two');
    expect(result.cursor, 'two');
    expect(result.limit, 4096);
    result.addPage(['a'], '');
    expect(result.cursor, isEmpty);
    final ids = result.finish();
    expect(ids, ['z', 'b', 'a']);
    expect(() => ids.add('extra'), throwsUnsupportedError);
    expect(() => result.addPage(['extra'], ''), throwsStateError);
  });

  test('10,000 short IDs retain the order delivered across 4096', () {
    final ids = List.generate(10000, (i) => 'card-${9999 - i}');
    expect(_deliver(ids), ids);
  });

  test('10,000 maximum UTF-8 IDs fit across byte-limited pages', () {
    final ids = List.generate(10000, _longId);
    expect(_deliver(ids, frameItems: 400), ids);
  });

  test('enforces the actual request limit for each page', () {
    final result = VersionedQueryCollector();
    expect(
      () => result.addPage(Iterable.generate(129, (i) => '$i'), ''),
      throwsFormatException,
    );
    expect(result.finish, throwsStateError);
    final continuation = VersionedQueryCollector()..addPage(['first'], 'one');
    expect(
      () => continuation.addPage(Iterable.generate(4097, (i) => '$i'), ''),
      throwsFormatException,
    );
    expect(continuation.finish, throwsStateError);
  });

  test('100,000 short IDs fit and one more fails without a partial list', () {
    final ids = List.generate(100000, (i) => '$i');
    expect(_deliver(ids), hasLength(100000));
    ids.add('overflow');
    expect(() => _deliver(ids), throwsFormatException);
  });

  test('counts version, tags and varints at the exact 4 MiB boundary', () {
    // 2 + 16193 * 259 + (2 + 127) + (3 + 128) + (2 + 53) = 4194304.
    final ids = List.generate(16193, _longId)
      ..addAll(['a' * 127, 'b' * 128, 'c' * 53]);
    expect(_deliver(ids, frameItems: 400), hasLength(16196));
    ids.last = 'c' * 54;
    expect(() => _deliver(ids, frameItems: 400), throwsFormatException);
  });

  test('rejects null, empty and overlong IDs using UTF-8 byte lengths', () {
    for (final id in [null, '', 'x' * 257, '${_longId(1)}x']) {
      final result = VersionedQueryCollector();
      expect(() => result.addPage([id], ''), throwsFormatException);
      expect(result.finish, throwsStateError);
    }
  });

  test('accepts an empty result but rejects empty nonterminal pages', () {
    final empty = VersionedQueryCollector()..addPage([], '');
    expect(empty.finish(), isEmpty);
    final result = VersionedQueryCollector()..addPage(['a'], 'one');
    expect(() => result.addPage([], 'two'), throwsFormatException);
    expect(result.finish, throwsStateError);
  });

  test('rejects duplicate IDs both within and across pages', () {
    final first = VersionedQueryCollector();
    expect(() => first.addPage(['a', 'a'], ''), throwsFormatException);
    final result = VersionedQueryCollector()..addPage(['a'], 'one');
    expect(() => result.addPage(['b', 'a'], ''), throwsFormatException);
    expect(() => result.addPage(['c'], ''), throwsStateError);
    expect(result.finish, throwsStateError);
  });

  test('rejects cursor cycles and tokens beyond the host byte budget', () {
    final result = VersionedQueryCollector()
      ..addPage(['a'], 'one')
      ..addPage(['b'], 'two');
    expect(() => result.addPage(['c'], 'one'), throwsFormatException);
    expect(result.finish, throwsStateError);
    final oversized = VersionedQueryCollector();
    expect(() => oversized.addPage(['a'], '卡' * 27), throwsFormatException);
  });
}
