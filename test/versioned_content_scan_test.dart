import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:morrow_studio/plugins/versioned_content.dart';
import 'package:morrow_studio/plugins/versioned_content_scan.dart';

final class _Source implements VersionedContentControl {
  _Source({required this.onPage, required this.onRead});

  final Future<VersionedContentPage> Function(String cursor, int limit) onPage;
  final Future<VersionedContentRecord> Function(String id) onRead;
  final calls = <String>[];

  @override
  Future<VersionedContentPage> page({String cursor = '', int limit = 128}) {
    calls.add('page:$cursor:$limit');
    return onPage(cursor, limit);
  }

  @override
  Future<VersionedContentRecord> read(String id) {
    calls.add('read:$id');
    return onRead(id);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('Scanner attempted a mutation or query: $invocation');
}

VersionedContentRecord _record(
  String id,
  BigInt revision, {
  int format = 1,
  bool deleted = false,
}) => VersionedContentRecord(
  id: id,
  title: id,
  revision: revision,
  formatVersion: format,
  description: '',
  category: '灵感',
  stage: '待整理',
  hypothesis: '',
  conclusion: '',
  favorite: false,
  assets: const [],
  icon: 0,
  color: 0,
  deleted: deleted,
  deletedAt: deleted ? BigInt.one : BigInt.zero,
  todos: const [],
  completed: const [],
  tasks: const [],
  origin: null,
  retiredTaskIds: const [],
  projectedStage: '待整理',
  completeCount: 0,
  incompleteCount: 0,
  ambiguousCount: 0,
);

VersionedScanPage _terminal() =>
    (page: VersionedContentPage(ids: [], nextCursor: ''), prefix: const []);

void main() {
  test('records require explicit ID and cursor fields even at end of scan', () {
    VersionedContentPage header(
      List<String?>? ids,
      String? cursor, {
      bool records = true,
      int revision = 0,
      int code = 0,
    }) => decodeVersionedPageHeader(
      ids: ids,
      cursor: cursor,
      limit: 128,
      records: records,
      revision: BigInt.from(revision),
      uiCode: code,
    );
    expect(header([], '').ids, isEmpty);
    expect(header(null, null, records: false).nextCursor, '');
    expect(() => header(null, ''), throwsFormatException);
    expect(() => header([], null), throwsFormatException);
    expect(() => header([null], 'b'), throwsFormatException);
    expect(() => header([], '', revision: 1), throwsFormatException);
    expect(() => header([], '', code: 1), throwsFormatException);
  });

  test('records follow UTF-8 physical order across hidden rows', () async {
    const ids = ['\ue000', '\u{10000}'];
    final source = _Source(
      onPage: (_, _) => throw StateError('unexpected plain page'),
      onRead: (id) async => _record(id, BigInt.one),
    );
    final rows = await scanVersionedContent(
      source,
      pages: (
        page: (cursor, limit) async => cursor.isEmpty
            ? (
                page: VersionedContentPage(ids: ids, nextCursor: '\u{10001}'),
                prefix: const <VersionedContentRecord>[],
              )
            : _terminal(),
        read: source.read,
        publish: (_) {},
      ),
    );
    expect(rows.map((r) => r.id), ids);
  });

  test('invalid physical pages stop before fallback or publication', () async {
    for (final (ids, next) in [
      (['b'], ''),
      (['b', 'c'], 'b'),
      (['c', 'b'], 'd'),
      (['a'], 'b'),
      (['0'], 'b'),
      (['\u{10000}', '\ue000'], '\u{10001}'),
      (['b/invalid'], 'c'),
      (['b\u0085'], 'c'),
      (['界' * 86], '\u{10001}'),
      (<String>[], '0'),
      (<String>[], 'b:invalid'),
      (<String>[], '界' * 86),
    ]) {
      final source = _Source(
        onPage: (_, _) => throw StateError('unexpected plain page'),
        onRead: (id) async => _record(id, BigInt.one),
      );
      var pages = 0;
      var published = 0;
      await expectLater(
        scanVersionedContent(
          source,
          pages: (
            page: (cursor, limit) async {
              pages++;
              if (pages > 2) throw StateError('unexpected retry');
              return (
                page: cursor.isEmpty
                    ? VersionedContentPage(ids: [], nextCursor: 'a')
                    : VersionedContentPage(ids: ids, nextCursor: next),
                prefix: const <VersionedContentRecord>[],
              );
            },
            read: source.read,
            publish: (_) {
              published++;
            },
          ),
        ),
        throwsFormatException,
      );
      expect(pages, 2);
      expect(published, 1);
      expect(source.calls, isEmpty);
    }
  });

  test(
    'inline prefix avoids covered reads and empty pages can advance',
    () async {
      final source = _Source(
        onPage: (_, _) => throw StateError('unexpected plain page'),
        onRead: (id) async => _record(id, BigInt.one),
      );
      final published = <List<String>>[];
      final cursors = <String>[];
      final records = await scanVersionedContent(
        source,
        pages: (
          page: (cursor, limit) async {
            expect(limit, 128);
            cursors.add(cursor);
            return switch (cursor) {
              '' => (
                page: VersionedContentPage(ids: ['a', 'b'], nextCursor: 'b'),
                prefix: [
                  _record('a', BigInt.one),
                  _record('b', BigInt.two, format: 2, deleted: true),
                ],
              ),
              'b' => (
                page: VersionedContentPage(ids: [], nextCursor: 'b-other'),
                prefix: const <VersionedContentRecord>[],
              ),
              'b-other' => (
                page: VersionedContentPage(ids: ['c', 'd'], nextCursor: 'd'),
                prefix: [_record('c', BigInt.one)],
              ),
              'd' => (
                page: VersionedContentPage(ids: ['e'], nextCursor: 'e-other'),
                prefix: const <VersionedContentRecord>[],
              ),
              'e-other' => _terminal(),
              _ => throw StateError('unexpected cursor'),
            };
          },
          read: source.read,
          publish: (rows) => published.add([for (final row in rows) row.id]),
        ),
      );
      expect(cursors, ['', 'b', 'b-other', 'd', 'e-other']);
      expect(records.map((r) => r.id), ['a', 'b', 'c', 'd', 'e']);
      expect(records[1].deleted, isTrue);
      expect(source.calls, ['read:d', 'read:e']);
      expect(published, [
        ['a', 'b'],
        [],
        ['c', 'd'],
        ['e'],
        [],
      ]);
    },
  );

  test(
    'malformed prefix, page or suffix never publishes a partial page',
    () async {
      for (final fault in ['prefix', 'suffix', 'duplicate', 'transport']) {
        final source = _Source(
          onPage: (_, _) => throw StateError('unexpected plain page'),
          onRead: (id) async => _record(id == 'c' ? 'wrong' : id, BigInt.one),
        );
        var requests = 0;
        var publications = 0;
        final scanning = scanVersionedContent(
          source,
          pages: (
            page: (cursor, limit) async {
              requests++;
              if (fault == 'transport') throw TimeoutException('no reply');
              return (
                page: VersionedContentPage(
                  ids: ['a', 'b', fault == 'duplicate' ? 'a' : 'c'],
                  nextCursor: 'c',
                ),
                prefix: [
                  _record('a', BigInt.one, deleted: true),
                  if (fault == 'prefix') _record('wrong', BigInt.one),
                ],
              );
            },
            read: source.read,
            publish: (_) {
              publications++;
            },
          ),
        );
        await expectLater(
          scanning,
          fault == 'transport'
              ? throwsA(isA<TimeoutException>())
              : throwsFormatException,
        );
        expect(requests, 1);
        expect(publications, 0);
        expect(
          source.calls,
          fault == 'suffix' ? ['read:b', 'read:c'] : isEmpty,
        );
      }
    },
  );

  test(
    'current reads repair stale prefixes and concurrent additions',
    () async {
      final known = <String, BigInt>{'a': BigInt.two};
      final source = _Source(
        onPage: (_, _) => throw StateError('unexpected plain page'),
        onRead: (id) async {
          if (id == 'a') known['added'] = BigInt.one;
          return _record(id, known[id]!);
        },
      );
      final rows = await scanVersionedContent(
        source,
        knownRevisions: () => known,
        pages: (
          page: (cursor, limit) async => cursor.isNotEmpty
              ? _terminal()
              : (
                  page: VersionedContentPage(ids: ['a', 'b'], nextCursor: 'b'),
                  prefix: [
                    _record('a', BigInt.one, deleted: true),
                    _record('b', BigInt.one),
                  ],
                ),
          read: (_) => throw StateError('all IDs covered by prefix'),
          publish: (_) {},
        ),
      );
      expect(source.calls, ['read:a', 'read:added']);
      expect(rows.map((r) => r.id), ['a', 'b', 'added']);
      expect(rows.first.revision, BigInt.two);
      expect(rows.first.deleted, isFalse);
    },
  );

  test(
    'continued changes to prefetched records retain the three-round fence',
    () async {
      final known = <String, BigInt>{'a': BigInt.two};
      final source = _Source(
        onPage: (_, _) => throw StateError('unexpected plain page'),
        onRead: (id) async {
          final revision = known[id]!;
          known[id] = revision + BigInt.one;
          return _record(id, revision);
        },
      );
      await expectLater(
        scanVersionedContent(
          source,
          knownRevisions: () => known,
          pages: (
            page: (cursor, limit) async => cursor.isNotEmpty
                ? _terminal()
                : (
                    page: VersionedContentPage(ids: ['a'], nextCursor: 'a'),
                    prefix: [_record('a', BigInt.one)],
                  ),
            read: (_) => throw StateError('unexpected suffix'),
            publish: (_) {},
          ),
        ),
        throwsStateError,
      );
      expect(source.calls, ['read:a', 'read:a', 'read:a']);
    },
  );

  test(
    'retains mixed formats, tombstones, and full unsigned u64 revisions',
    () async {
      final large = (BigInt.one << 53) + BigInt.one;
      final maximum = (BigInt.one << 64) - BigInt.one;
      final source = _Source(
        onPage: (cursor, limit) async => switch (cursor) {
          '' => VersionedContentPage(ids: ['legacy'], nextCursor: 'first'),
          'first' => VersionedContentPage(ids: ['migrated'], nextCursor: ''),
          _ => throw StateError('unexpected cursor'),
        },
        onRead: (id) async => id == 'legacy'
            ? _record(id, large)
            : _record(id, maximum, format: 2, deleted: true),
      );
      final records = await scanVersionedContent(source, pageLimit: 2);
      expect(records.map((record) => record.id), ['legacy', 'migrated']);
      expect(records.map((record) => record.formatVersion), [1, 2]);
      expect(records.map((record) => record.revision), [large, maximum]);
      expect(records.last.deleted, isTrue);
      expect(
        () => records.add(_record('extra', BigInt.one)),
        throwsUnsupportedError,
      );
      expect(source.calls, [
        'page::2',
        'read:legacy',
        'page:first:2',
        'read:migrated',
      ]);
    },
  );

  test(
    'synchronous known revisions catch new and updated IDs after async read',
    () async {
      final entered = Completer<void>();
      final release = Completer<void>();
      final known = <String, BigInt>{};
      final large = (BigInt.one << 53) + BigInt.from(7);
      final source = _Source(
        onPage: (cursor, limit) async =>
            VersionedContentPage(ids: ['a'], nextCursor: ''),
        onRead: (id) async {
          if (id == 'a' && !entered.isCompleted) {
            entered.complete();
            await release.future;
            return _record(id, BigInt.one);
          }
          return _record(
            id,
            id == 'a' ? large : (BigInt.one << 64) - BigInt.one,
          );
        },
      );
      final scanning = scanVersionedContent(
        source,
        knownRevisions: () => known,
      );
      await entered.future;
      known['a'] = large;
      known['new'] = (BigInt.one << 64) - BigInt.one;
      release.complete();
      final records = await scanning;
      expect(records.map((record) => record.id), ['a', 'new']);
      expect(records.first.revision, large);
      expect(records.last.revision, known['new']);
      expect(source.calls.where((call) => call == 'read:a').length, 2);
      expect(source.calls.where((call) => call == 'read:new').length, 1);
    },
  );

  test(
    'rechecks knowledge without await and rejects continuous updates',
    () async {
      final known = <String, BigInt>{'a': BigInt.from(2)};
      var reads = 0;
      final source = _Source(
        onPage: (cursor, limit) async =>
            VersionedContentPage(ids: ['a'], nextCursor: ''),
        onRead: (id) async {
          reads++;
          if (reads == 1) return _record(id, BigInt.one);
          final revision = known[id]!;
          known[id] = revision + BigInt.one;
          return _record(id, revision);
        },
      );
      await expectLater(
        scanVersionedContent(source, knownRevisions: () => known),
        throwsStateError,
      );
      expect(
        reads,
        4,
      ); // Initial page read and exactly three convergence reads.
    },
  );

  test(
    'rejects duplicate IDs, cursor loops, and mismatched read IDs',
    () async {
      final duplicate = _Source(
        onPage: (cursor, limit) async => cursor.isEmpty
            ? VersionedContentPage(ids: ['a'], nextCursor: 'next')
            : VersionedContentPage(ids: ['a'], nextCursor: ''),
        onRead: (id) async => _record(id, BigInt.one),
      );
      await expectLater(scanVersionedContent(duplicate), throwsFormatException);
      final cycle = _Source(
        onPage: (cursor, limit) async =>
            VersionedContentPage(ids: const [], nextCursor: 'same'),
        onRead: (id) async => _record(id, BigInt.one),
      );
      await expectLater(scanVersionedContent(cycle), throwsStateError);
      final wrongId = _Source(
        onPage: (cursor, limit) async =>
            VersionedContentPage(ids: ['a'], nextCursor: ''),
        onRead: (id) async => _record('b', BigInt.one),
      );
      await expectLater(scanVersionedContent(wrongId), throwsFormatException);
    },
  );

  test(
    'rejects unsupported format, rollback, and invalid u64 knowledge',
    () async {
      final unsupported = _Source(
        onPage: (cursor, limit) async =>
            VersionedContentPage(ids: ['a'], nextCursor: ''),
        onRead: (id) async => _record(id, BigInt.one, format: 3),
      );
      await expectLater(
        scanVersionedContent(unsupported),
        throwsFormatException,
      );

      var reads = 0;
      final rollback = _Source(
        onPage: (cursor, limit) async =>
            VersionedContentPage(ids: ['a'], nextCursor: ''),
        onRead: (id) async {
          reads++;
          return _record(id, reads == 1 ? BigInt.from(5) : BigInt.from(4));
        },
      );
      await expectLater(
        scanVersionedContent(
          rollback,
          knownRevisions: () => {'a': BigInt.from(6)},
        ),
        throwsStateError,
      );
      expect(reads, 2);

      final regular = _Source(
        onPage: (cursor, limit) async =>
            VersionedContentPage(ids: ['a'], nextCursor: ''),
        onRead: (id) async => _record(id, BigInt.one),
      );
      await expectLater(
        scanVersionedContent(
          regular,
          knownRevisions: () => {'a': BigInt.one << 64},
        ),
        throwsFormatException,
      );
      await expectLater(
        scanVersionedContent(regular, pageLimit: 0),
        throwsFormatException,
      );
    },
  );
}
