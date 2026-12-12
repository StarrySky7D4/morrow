import 'dart:convert';
import 'dart:io';
import 'dart:ui' show Color;

import 'package:morrow_studio/main.dart' show Idea;
import 'package:morrow_studio/plugins/workbench_backend.dart';
import 'package:morrow_studio/plugins/workbench_native.dart';

/// Deterministic inputs. The normal run always creates a new empty library.
class NativeScaleFixture {
  NativeScaleFixture._(
    this.parent,
    this.cards,
    this.migrations,
    this.executable,
    this.package,
    this.supervisor,
  );

  final Directory parent;
  final int cards, migrations;
  final String executable, package;
  final String? supervisor;

  factory NativeScaleFixture.fromEnvironment(Map<String, String> env) {
    String requiredValue(String key) {
      final value = env[key];
      if (value == null || value.trim().isEmpty) {
        throw ArgumentError('Missing $key');
      }
      return value;
    }

    final count = int.parse(requiredValue('MORROW_SCALE_CARDS'), radix: 10);
    final migrate = int.parse(env['MORROW_SCALE_MIGRATIONS'] ?? '0', radix: 10);
    if (count <= 0 || count > 100000 || migrate < 0 || migrate > count) {
      throw ArgumentError('Expected 1..100000 cards and 0..cards migrations');
    }
    return NativeScaleFixture._(
      Directory(requiredValue('MORROW_SCALE_PARENT')).absolute,
      count,
      migrate,
      requiredValue('MORROW_WORKBENCH_HOST'),
      requiredValue('MORROW_WORKBENCH_PACKAGE'),
      Platform.isWindows && env.containsKey('MORROW_WORKBENCH_SUPERVISOR')
          ? requiredValue('MORROW_WORKBENCH_SUPERVISOR')
          : null,
    );
  }

  static const _marker = 'c10-saved-needle';
  static String _id(int i) => 'card-${i.toString().padLeft(6, '0')}';

  static Idea _card(int i) => Idea(
    'Card ${_id(i)}',
    'Synthetic workbench card. ' * (1 + i % 4),
    '进行中',
    Idea.icons[i % Idea.icons.length],
    const Color(0xff8866aa),
    id: _id(i),
    stage: '计划中',
    todos: const ['Read', 'Review'],
    completed: const {'Read'},
  );

  Future<Map<String, Object>> run(
    Future<RustWorkbench> Function(Directory) open, {
    required void Function(Directory) onCreated,
  }) async {
    final root = await parent.createTemp('morrow-c10-$cards-');
    final library = await root.createTemp('library-');
    onCreated(root);
    return _measure(root, library, open);
  }

  /// Only accept the one-use handoff from tool/profile_scale_queries.py.
  /// The original library path is never passed to the host.
  Future<Map<String, Object>> runPreparedCopy(
    Future<RustWorkbench> Function(Directory) open, {
    required String ticket,
  }) async {
    if (supervisor == null || !RegExp(r'^[0-9a-f]{32}$').hasMatch(ticket)) {
      throw ArgumentError('Expected a supervised scale copy ticket');
    }
    final library = Directory('${parent.path}/query-copy-$ticket').absolute;
    final db = File('${library.path}/workbench.db');
    final key = File('${db.path}.audit-key');
    final handoff = jsonDecode(
      await File('${parent.path}/copy.json').readAsString(),
    );
    if (handoff['ticket'] != ticket ||
        handoff['cards'] != cards ||
        handoff['database_bytes'] != await db.length() ||
        await db.length() == 0 ||
        await key.length() == 0 ||
        !await Directory('${library.path}/plugin-manager').exists()) {
      throw StateError('Missing or inconsistent scale copy');
    }
    for (final entry in <FileSystemEntity>[parent, library, db, key]) {
      if (File(await entry.resolveSymbolicLinks()).uri.normalizePath() !=
          File(entry.absolute.path).uri.normalizePath()) {
        throw StateError('Redirected scale copy');
      }
    }
    // An interrupted or unsuccessful run still consumes its ticket.
    await File('${parent.path}/claimed').create(exclusive: true);
    return _measure(parent, library, open, ticket: ticket);
  }

  Future<Map<String, Object>> _measure(
    Directory root,
    Directory library,
    Future<RustWorkbench> Function(Directory) open, {
    String? ticket,
  }) async {
    final db = File('${library.path}/workbench.db');
    final journal = File('${root.path}/progress.jsonl');
    final queries = <Map<String, Object>>[];
    final result = <String, Object>{
      'schema_version': 1,
      'library': library.path,
      'host_mode': supervisor == null ? 'direct' : 'supervised',
      'requested_cards': cards,
      'requested_migrations': migrations,
      'created_cards': 0,
      'migrated_cards': 0,
      if (ticket != null) 'copied_cards': cards,
      'queries': queries,
      'queries_passed': false,
      'library_ready': false,
    };
    Future<void> log(Map<String, Object> event) async {
      await journal.writeAsString(
        '${jsonEncode(event)}\n',
        mode: FileMode.append,
        flush: true,
      );
    }

    String phase = 'start';
    Future<T> timed<T>(String label, Future<T> Function() action) async {
      phase = label;
      final clock = Stopwatch()..start();
      try {
        return await action();
      } finally {
        result['${label}_ms'] = clock.elapsedMicroseconds / 1000;
      }
    }

    // Keep the primary failure if the original connection also fails to close.
    Future<void> withClose(
      RustWorkbench host,
      String label,
      Future<void> Function() action,
    ) async {
      var completed = false;
      try {
        await action();
        completed = true;
      } finally {
        try {
          await host.close();
        } catch (error) {
          result['close_failure'] = error.toString();
          result['close_failure_type'] = error.runtimeType.toString();
          if (completed) {
            phase = label;
            rethrow;
          }
        }
      }
    }

    Future<void> seed() async {
      final writer = await timed('initial_open', () => open(library));
      await withClose(writer, 'writer_close', () async {
        if (!writer.writable) throw StateError('Host is not writable');
        late Idea last;
        await timed('create', () async {
          for (var i = 0; i < cards; i++) {
            final operation = 'create-${_id(i)}';
            result['pending_operation'] = operation;
            last = await writer.apply(
              PluginAction.create,
              _card(i),
              operation: operation,
            );
            if (last.id != _id(i) ||
                last.contentRevision != BigInt.one ||
                last.todos.length != 2 ||
                !last.completed.contains('Read')) {
              throw StateError('Unexpected create result for ${_id(i)}');
            }
            result.remove('pending_operation');
            result['created_cards'] = i + 1;
            if ((i + 1) % 1000 == 0 || i + 1 == cards) {
              await log({'created_cards': i + 1});
            }
          }
        });
        result['tasks'] = cards * 2;
        last.description += _marker;
        result['pending_operation'] = 'save-last';
        final saved = await timed(
          'save',
          () => writer.apply(
            PluginAction.edit,
            last,
            operation: 'save-last',
            sourceRevision: BigInt.one,
          ),
        );
        if (saved.id != last.id ||
            saved.contentRevision != BigInt.two ||
            !saved.description.contains(_marker)) {
          throw StateError('Edited content was not confirmed');
        }
        result.remove('pending_operation');
        await log({'saved': saved.id, 'revision': 2});
        if (migrations != 0) {
          await timed('migration', () async {
            final content = writer.versionedContent;
            for (var i = 0; i < migrations; i++) {
              final id = _id(i);
              final plan = await content.planMigration(id);
              final baseline = i == cards - 1 ? BigInt.two : BigInt.one;
              if (plan.id != id || plan.sourceRevision != baseline) {
                throw StateError('Unexpected migration source for $id');
              }
              result['pending_operation'] = plan.operation;
              final migrated = await content.migrate(plan);
              final receipt = migrated.receipt;
              final current = migrated.current;
              if (receipt.id != id ||
                  receipt.operation != plan.operation ||
                  receipt.repeated ||
                  receipt.revision != baseline + BigInt.one ||
                  current.id != id ||
                  current.revision != receipt.revision ||
                  current.formatVersion != 2 ||
                  current.tasks.length != 2) {
                throw StateError('Unconfirmed task migration for $id');
              }
              result.remove('pending_operation');
              result['migrated_cards'] = i + 1;
            }
          });
        }
      });
      final bytes = await db.length();
      if (bytes == 0) throw StateError('Empty fixture database');
      result['database_bytes_after_seed'] = bytes;
    }

    try {
      await log({'library': library.path, 'requested_cards': cards});
      if (ticket == null) await seed();
      final sizeKey = ticket == null
          ? 'database_bytes_after_seed'
          : 'database_bytes_after_copy';
      if (ticket != null) result[sizeKey] = await db.length();
      result['library_ready'] = true;
      await log({'library_ready': true, sizeKey: result[sizeKey]!});

      // Each width gets a new host process. OS caches are never purged.
      // The second query has a fresh identity to avoid historical replay.
      for (final width in ['narrow', 'wide']) {
        final reader = await timed('${width}_open', () => open(library));
        await withClose(reader, '$width-close', () async {
          for (final pass in ['first', 'warm']) {
            phase = '$width-$pass';
            final sample = await _query(reader, width, pass, ticket);
            queries.add(sample);
            await log(sample);
            if (sample['status'] != 'ok') break;
          }
        });
        if (queries.last['status'] == 'unknown') break;
      }
      result['queries_passed'] =
          queries.length == 4 &&
          queries.every((sample) => sample['status'] == 'ok');
      return result;
    } catch (error) {
      result['failed_phase'] = phase;
      result['failure_type'] = error.runtimeType.toString();
      result['failure'] = error.toString();
      rethrow;
    } finally {
      if (await db.exists()) result['database_bytes_final'] = await db.length();
      await File('${root.path}/scale.json').writeAsString(
        const JsonEncoder.withIndent('  ').convert(result),
        flush: true,
      );
    }
  }

  Future<Map<String, Object>> _query(
    RustWorkbench host,
    String width,
    String pass,
    String? ticket,
  ) async {
    final narrow = width == 'narrow';
    final prefix = ticket == null ? 'c10' : 'c10-$ticket';
    final operation = '$prefix-$width-$pass';
    final sample = <String, Object>{
      'operation': operation,
      'width': width,
      'pass': pass,
      'expected': narrow ? 1 : cards,
    };
    final clock = Stopwatch()..start();
    try {
      final ids = await host.query(
        '概览',
        '全部',
        narrow ? _marker : '',
        '最近添加',
        operation: operation,
      );
      clock.stop();
      // Each ID is unique and created in increasing order. A dropped,
      // repeated or transposed page must fail even with the same hit count.
      final valid = narrow
          ? ids.length == 1 && ids.single == _id(cards - 1)
          : ids.length == cards &&
                Iterable<int>.generate(cards)
                    .every((i) => ids[i] == _id(cards - 1 - i));
      sample['hits'] = ids.length;
      sample['status'] = valid ? 'ok' : 'mismatch';
    } catch (error) {
      clock.stop();
      sample['status'] = error is QueryFailure && error.terminal
          ? 'failed'
          : 'unknown';
      sample['failure'] = error.toString();
      if (error is QueryFailure) sample['capacity'] = error.capacity;
    }
    sample['elapsed_ms'] = clock.elapsedMicroseconds / 1000;
    return sample;
  }
}
