import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:morrow_studio/main.dart' show Idea;
import 'package:morrow_studio/plugins/versioned_content.dart';
import 'package:morrow_studio/plugins/workbench_backend.dart';
import 'package:morrow_studio/plugins/workbench_native.dart';

import 'support/native_scale_fixture.dart';

class _Host extends Fake implements RustWorkbench {
  final rows = <String, Idea>{};
  final operations = <String>[];
  final opened = <String>[];
  var closes = 0;
  Object? wideError;
  bool failSave = false;
  bool failClose = false;
  bool failNarrow = false;
  bool omitBroadHit = false;
  bool wrongOrder = false;

  Future<RustWorkbench> open(Directory library) async {
    if (opened.isEmpty) {
      expect(await library.list().isEmpty, isTrue);
      await File('${library.path}/workbench.db').writeAsBytes([1]);
    } else {
      expect(library.path, opened.first);
      expect(closes, opened.length);
    }
    opened.add(library.path);
    return this;
  }

  @override
  bool get writable => true;
  @override
  VersionedContentControl get versionedContent => _Migration(rows);
  @override
  Future<void> close() async {
    closes++;
    if (failClose) throw StateError('owner close unconfirmed');
  }

  @override
  Future<Idea> apply(
    PluginAction action,
    Idea idea, {
    String text = '',
    bool flag = false,
    String? operation,
    BigInt? sourceRevision,
  }) async {
    operations.add(operation!);
    if (action == PluginAction.create) {
      expect(rows.containsKey(idea.id), isFalse);
    } else {
      expect(action, PluginAction.edit);
      expect(sourceRevision, BigInt.one);
      if (failSave) throw StateError('unknown save outcome');
    }
    return rows[idea.id] = Idea(
      idea.title,
      idea.description,
      idea.category,
      idea.icon,
      idea.color,
      id: idea.id,
      todos: idea.todos,
      completed: idea.completed,
      contentRevision: action == PluginAction.create ? BigInt.one : BigInt.two,
    );
  }

  @override
  Future<List<String>> query(
    String section,
    String filter,
    String text,
    String sort, {
    String? operation,
  }) async {
    operations.add(operation!);
    if (text.isNotEmpty && failNarrow) throw StateError('reply lost');
    if (text.isEmpty && wideError != null) throw wideError!;
    final hits = [
      for (final row in rows.values)
        if (row.description.contains(text) &&
            !(omitBroadHit && text.isEmpty && row.id == rows.keys.first))
          row.id,
    ];
    return wrongOrder ? hits : hits.reversed.toList();
  }
}

class _Migration extends Fake implements VersionedContentControl {
  _Migration(this.rows);
  final Map<String, Idea> rows;
  @override
  Future<TasksMigrationPlan> planMigration(String id) async =>
      TasksMigrationPlan(
        id: id,
        operation: 'migrate-$id',
        sourceRevision: rows[id]!.contentRevision!,
      );

  @override
  Future<VersionedMutationResult> migrate(TasksMigrationPlan plan) async {
    final row = rows[plan.id]!;
    final revision = plan.sourceRevision + BigInt.one;
    return VersionedMutationResult(
      receipt: VersionedCommitReceipt(
        id: plan.id,
        operation: plan.operation,
        revision: revision,
        repeated: false,
      ),
      current: VersionedContentRecord(
        id: plan.id,
        title: row.title,
        revision: revision,
        formatVersion: 2,
        description: row.description,
        category: row.category,
        stage: row.stage,
        hypothesis: '',
        conclusion: '',
        favorite: false,
        assets: const [],
        icon: 0,
        color: 0xff8866aa,
        deleted: false,
        deletedAt: BigInt.zero,
        todos: const [],
        completed: const [],
        tasks: [
          for (final text in row.todos)
            VersionedTask(
              id: 'id-$text',
              text: text,
              completion: row.completed.contains(text)
                  ? VersionedTaskCompletion.complete
                  : VersionedTaskCompletion.incomplete,
              legacyCompleted: row.completed.contains(text),
              legacyDuplicates: 0,
            ),
        ],
        origin: null,
        retiredTaskIds: const [],
        projectedStage: row.stage,
        completeCount: 1,
        incompleteCount: 1,
        ambiguousCount: 0,
      ),
    );
  }
}

void main() {
  late Map<String, String> env;
  late Directory root;
  late File sentinel;
  setUp(() async {
    final parent = await Directory.systemTemp.createTemp('c10-scale-contract-');
    addTearDown(() => parent.delete(recursive: true));
    sentinel = File('${parent.path}/workbench.db');
    await sentinel.writeAsString('untouched');
    env = {
      'MORROW_WORKBENCH_HOST': 'stub',
      'MORROW_WORKBENCH_PACKAGE': 'stub',
      'MORROW_SCALE_PARENT': parent.path,
      'MORROW_SCALE_CARDS': '3',
    };
  });
  Future<Map<String, Object>> run(_Host host) =>
      NativeScaleFixture.fromEnvironment(env)
          .run(host.open, onCreated: (value) => root = value);
  Future<Map<String, dynamic>> report() async =>
      jsonDecode(await File('${root.path}/scale.json').readAsString())
          as Map<String, dynamic>;

  test(
    'configured scales and migration counts are checked before any open',
    () {
      for (final count in [1, 1000, 10000, 100000]) {
        env['MORROW_SCALE_CARDS'] = '$count';
        expect(NativeScaleFixture.fromEnvironment(env).cards, count);
      }
      for (final count in [0, -1, 100001]) {
        env['MORROW_SCALE_CARDS'] = '$count';
        expect(
          () => NativeScaleFixture.fromEnvironment(env),
          throwsArgumentError,
        );
      }
      env['MORROW_SCALE_CARDS'] = '3';
      env['MORROW_SCALE_MIGRATIONS'] = '4';
      expect(
        () => NativeScaleFixture.fromEnvironment(env),
        throwsArgumentError,
      );
    },
  );

  test(
    'fresh retained libraries, confirmed save and four independent queries',
    () async {
      env['MORROW_SCALE_MIGRATIONS'] = '3';
      final host = _Host();
      final result = await run(host);
      expect(await report(), result);
      expect(result['created_cards'], 3);
      expect(result['migrated_cards'], 3);
      expect(result['tasks'], 6);
      expect(result['library_ready'], isTrue);
      expect(result['queries_passed'], isTrue);
      expect(result['create_ms'], greaterThanOrEqualTo(0));
      expect(result['save_ms'], greaterThanOrEqualTo(0));
      final samples = result['queries'] as List<Map<String, Object>>;
      expect(samples.map((e) => e['hits']), [1, 1, 3, 3]);
      expect(host.operations.toSet(), hasLength(8));
      expect(host.opened, hasLength(3));
      expect(host.closes, 3);
      final later = await run(_Host());
      expect(later['library'], isNot(result['library']));
      expect(await File('${result["library"]}/workbench.db').exists(), isTrue);
      expect(await sentinel.readAsString(), 'untouched');
    },
  );

  test('equal membership in the wrong order fails the wide query', () async {
    final host = _Host()..wrongOrder = true;
    final result = await run(host);
    expect(result['queries_passed'], isFalse);
    final samples = (await report())['queries'] as List;
    expect(samples.last['hits'], 3);
    expect(samples.last['status'], 'mismatch');
    expect(host.operations, isNot(contains('c10-wide-warm')));
  });

  test(
    'terminal, uncertain and incomplete query outcomes remain distinct',
    () async {
      final failures = <String, _Host>{
        'failed': _Host()
          ..wideError = const QueryFailure(
            'limit',
            terminal: true,
            capacity: true,
          ),
        'unknown': _Host()
          ..wideError = const QueryFailure('lost reply', terminal: false),
        'mismatch': _Host()..omitBroadHit = true,
      };
      for (final entry in failures.entries) {
        final result = await run(entry.value);
        expect(result['queries_passed'], isFalse);
        expect(result['library_ready'], isTrue);
        final samples = (await report())['queries'] as List;
        expect(samples, hasLength(3));
        expect(samples.last['status'], entry.key);
        expect(entry.value.operations, isNot(contains('c10-wide-warm')));
        expect(entry.value.closes, 3);
      }
    },
  );

  test(
    'uncertain writes are preserved without replay or declaring readiness',
    () async {
      final host = _Host()..failSave = true;
      await expectLater(run(host), throwsStateError);
      final result = await report();
      expect(result['failed_phase'], 'save');
      expect(result['library_ready'], isFalse);
      expect(result['queries'], isEmpty);
      expect(host.operations.where((op) => op == 'save-last'), hasLength(1));
      expect(host.closes, 1);
    },
  );
  test(
    'a lost reply and close failure retain both errors and one operation',
    () async {
      final host = _Host()
        ..failSave = true
        ..failClose = true;
      await expectLater(
        run(host),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'primary error',
            'unknown save outcome',
          ),
        ),
      );
      final result = await report();
      expect(result['failed_phase'], 'save');
      expect(result['failure'], contains('unknown save outcome'));
      expect(result['close_failure'], contains('owner close unconfirmed'));
      expect(result['pending_operation'], 'save-last');
      expect(result['library_ready'], isFalse);
      expect(host.operations.where((op) => op == 'save-last'), hasLength(1));
      expect(host.closes, 1);
    },
  );

  test(
    'unconfirmed close after successful writes is not a failed save',
    () async {
      final host = _Host()..failClose = true;
      await expectLater(run(host), throwsStateError);
      final result = await report();
      expect(result['failed_phase'], 'writer_close');
      expect(result.containsKey('pending_operation'), isFalse);
      expect(result['library_ready'], isFalse);
      expect(host.opened, hasLength(1));
    },
  );

  test('no second query or reopen after a lost first query reply', () async {
    final host = _Host()..failNarrow = true;
    final result = await run(host);
    expect(result['queries_passed'], isFalse);
    expect((result['queries'] as List).single['status'], 'unknown');
    expect(host.opened, hasLength(2));
    expect(host.operations.last, 'c10-narrow-first');
  });

  group('one-use supervised copy', () {
    const ticket = '1234567890abcdef1234567890abcdef';
    late Directory copy;
    late _Host host;
    late NativeScaleFixture fixture;

    Future<RustWorkbench> open(Directory library) async {
      expect(library.absolute.uri, copy.absolute.uri);
      expect(host.closes, host.opened.length);
      host.opened.add(library.path);
      return host;
    }

    setUp(() async {
      host = _Host();
      await run(host);
      host.operations.clear();
      host.opened.clear();
      host.closes = 0;
      root = await sentinel.parent.createTemp('queries-');
      root = Directory(await root.resolveSymbolicLinks());
      env['MORROW_SCALE_PARENT'] = root.path;
      env['MORROW_WORKBENCH_SUPERVISOR'] = 'stub';
      fixture = NativeScaleFixture.fromEnvironment(env);
      copy = await Directory('${root.path}/query-copy-$ticket').create();
      await Directory('${copy.path}/plugin-manager').create();
      await File('${copy.path}/workbench.db').writeAsBytes([1]);
      await File('${copy.path}/workbench.db.audit-key').writeAsBytes([2]);
      await File('${root.path}/copy.json').writeAsString(
        jsonEncode({'ticket': ticket, 'cards': 3, 'database_bytes': 1}),
      );
    });

    test('no reseed, unique operations, exact results and no reuse', () async {
      final result = await fixture.runPreparedCopy(open, ticket: ticket);
      expect(result, await report());
      expect(result['queries_passed'], isTrue);
      expect(result['copied_cards'], 3);
      expect(result['created_cards'], 0);
      expect(result.containsKey('save_ms'), isFalse);
      expect(host.operations, [
        for (final width in ['narrow', 'wide'])
          for (final pass in ['first', 'warm']) 'c10-$ticket-$width-$pass',
      ]);
      expect(host.closes, 2);
      await expectLater(
        fixture.runPreparedCopy(open, ticket: ticket),
        throwsA(isA<FileSystemException>()),
      );
      expect(host.opened, hasLength(2));
      expect(await report(), result);
    });

    test('lost response consumes ticket and stops all queries', () async {
      host.failNarrow = true;
      final result = await fixture.runPreparedCopy(open, ticket: ticket);
      expect(result['queries_passed'], isFalse);
      expect(host.operations, ['c10-$ticket-narrow-first']);
      expect((result['queries'] as List).single['status'], 'unknown');
      expect(host.closes, 1);
      await expectLater(
        fixture.runPreparedCopy(open, ticket: ticket),
        throwsA(isA<FileSystemException>()),
      );
      expect(host.opened, hasLength(1));
    });

    test('invalid ticket or missing copy cannot open an empty DB', () async {
      await expectLater(
        fixture.runPreparedCopy(open, ticket: '../old'),
        throwsArgumentError,
      );
      await File('${copy.path}/workbench.db').writeAsBytes([]);
      await expectLater(
        fixture.runPreparedCopy(open, ticket: ticket),
        throwsStateError,
      );
      expect(host.opened, isEmpty);
    });

    test('open failure is retained without reporting a query', () async {
      await expectLater(
        fixture.runPreparedCopy(
          (_) async => throw StateError('open failed'),
          ticket: ticket,
        ),
        throwsStateError,
      );
      final result = await report();
      expect(result['failed_phase'], 'narrow_open');
      expect(result['queries'], isEmpty);
      expect(result['queries_passed'], isFalse);
    });
  }, skip: !Platform.isWindows);
}
