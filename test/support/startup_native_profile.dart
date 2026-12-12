import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart' show Fake;
import 'package:morrow_studio/fonts/font_choice.dart';
import 'package:morrow_studio/main.dart' show Idea;
import 'package:morrow_studio/plugins/studio_storage.dart';
import 'package:morrow_studio/plugins/workbench_native.dart';

/// A fresh host on an existing, isolated DB. The OS cache is left untouched.
/// This measures a typed storage snapshot, before drawing or running queries.
class NativeStartupProfile {
  NativeStartupProfile._(
    this.executable,
    this.package,
    this.supervisor,
    this.library,
    this.output,
    this.expectedCards,
  );

  final String executable;
  final String package;
  final String? supervisor;
  final Directory library;
  final File output;
  final int? expectedCards;

  static bool requested(Map<String, String> env) =>
      env.containsKey('MORROW_STARTUP_LIBRARY') ||
      env.containsKey('MORROW_STARTUP_OUTPUT') ||
      env.containsKey('MORROW_STARTUP_EXPECTED_CARDS');

  factory NativeStartupProfile.fromEnvironment(Map<String, String> env) {
    String requiredValue(String key) {
      final value = env[key];
      if (value == null || value.trim().isEmpty) {
        throw ArgumentError('Missing $key');
      }
      return value;
    }

    final raw = env['MORROW_STARTUP_EXPECTED_CARDS'];
    final expected = raw == null ? null : int.tryParse(raw, radix: 10);
    if (raw != null && (expected == null || expected <= 0)) {
      throw ArgumentError('MORROW_STARTUP_EXPECTED_CARDS must be positive');
    }
    return NativeStartupProfile._(
      requiredValue('MORROW_WORKBENCH_HOST'),
      requiredValue('MORROW_WORKBENCH_PACKAGE'),
      Platform.isWindows && env.containsKey('MORROW_WORKBENCH_SUPERVISOR')
          ? requiredValue('MORROW_WORKBENCH_SUPERVISOR')
          : null,
      Directory(requiredValue('MORROW_STARTUP_LIBRARY')),
      File(requiredValue('MORROW_STARTUP_OUTPUT')),
      expected,
    );
  }

  Future<void> run(Future<RustWorkbench> Function() open) async {
    // RustWorkbench.open can create a missing library. Never time that fallback.
    final db = File('${library.path}/workbench.db');
    if (!await db.exists() || await db.length() == 0) {
      throw StateError('An existing nonempty workbench.db is required');
    }
    if (await output.exists()) {
      throw StateError('Choose a new profile output file');
    }
    final report = <String, Object>{
      'schema_version': 2,
      'route': 'RustStudioStorage.open/loadWorkspaceContent/read',
      'host_mode': supervisor == null ? 'direct' : 'supervised',
      'database_bytes_before_open': await db.length(),
      'test_process_rss_bytes_before_open': ProcessInfo.currentRss,
      'expected_cards': ?expectedCards,
    };
    final clock = Stopwatch()..start();
    final host = await open();
    try {
      final opened = clock.elapsedMicroseconds;
      final storage = await RustStudioStorage.open(_TimedReads(host, report));
      final loaded = clock.elapsedMicroseconds;
      final snapshot = storage.read();
      final ready = clock.elapsedMicroseconds;
      report['test_process_rss_bytes_at_ready'] = ProcessInfo.currentRss;
      final cards = (snapshot['workspaceIdeas'] as List).cast<Idea>();
      if (cards.isEmpty ||
          (expectedCards != null && cards.length != expectedCards)) {
        throw StateError(
          'Expected ${expectedCards ?? "a positive number of"} visible cards, got ${cards.length}',
        );
      }
      var versioned = 0, tasks = 0, attachments = 0;
      for (final card in cards) {
        if (card.versioned != null) versioned++;
        tasks += card.versioned?.tasks.length ?? card.todos.length;
        attachments += card.attachments.length;
      }
      report.addAll({
        'host_open_ms': opened / 1000,
        // Includes the four timed reads and the storage adapter's own work.
        'storage_open_ms': (loaded - opened) / 1000,
        'presentation_ms': (ready - loaded) / 1000,
        'ready_ms': ready / 1000,
        'cards': cards.length,
        'legacy_cards': cards.length - versioned,
        'versioned_cards': versioned,
        'tasks': tasks,
        'attachments': attachments,
        'writable': host.writable,
      });
    } finally {
      await host.close();
    }
    await output.create(exclusive: true);
    await output.writeAsString(
      const JsonEncoder.withIndent('  ').convert(report),
    );
  }
}

/// Forward the production storage adapter's reads once each. Unsupported calls
/// fail, so a new storage path cannot silently turn into an unmeasured fallback.
class _TimedReads extends Fake implements RustWorkbench {
  _TimedReads(this.host, this.report);
  final RustWorkbench host;
  final Map<String, Object> report;

  Future<T> _time<T>(String phase, Future<T> Function() read) async {
    final clock = Stopwatch()..start();
    final value = await read();
    report[phase] = clock.elapsedMicroseconds / 1000;
    return value;
  }

  @override
  Future<Uint8List?> readPreferences() =>
      _time('preferences_ms', host.readPreferences);
  @override
  Future<List<Idea>> loadWorkspaceContent() =>
      _time('content_ms', host.loadWorkspaceContent);
  @override
  Future<String> readUiLocale() => _time('locale_ms', host.readUiLocale);
  @override
  Future<FontChoice> readUiFont() => _time('font_ms', host.readUiFont);
}
