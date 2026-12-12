import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show Color;

import 'package:flutter_test/flutter_test.dart';
import 'package:morrow_studio/fonts/font_choice.dart';
import 'package:morrow_studio/main.dart' show Idea;
import 'package:morrow_studio/plugins/versioned_content.dart';
import 'package:morrow_studio/plugins/versioned_idea_view.dart';
import 'package:morrow_studio/plugins/workbench_native.dart';

import 'support/startup_native_profile.dart';

class _Host extends Fake implements RustWorkbench {
  _Host(this.cards, {this.failClose = false});
  final List<Idea> cards;
  final bool failClose;
  final calls = <String>[];

  @override
  bool get writable => true;

  @override
  Future<Uint8List?> readPreferences() async {
    calls.add('preferences');
    return null;
  }

  @override
  Future<List<Idea>> loadWorkspaceContent() async {
    calls.add('workspace');
    return cards;
  }

  @override
  Future<String> readUiLocale() async {
    calls.add('locale');
    return 'system';
  }

  @override
  Future<FontChoice> readUiFont() async {
    calls.add('font');
    return const FontChoice();
  }

  @override
  Future<void> close() async {
    calls.add('close');
    if (failClose) throw StateError('Host failed to close');
  }
}

List<Idea> _mixedCards() {
  final modern = VersionedIdeaView.fromRecord(
    VersionedContentRecord(
      id: 'modern',
      title: 'Synthetic title',
      revision: BigInt.two,
      formatVersion: 2,
      description: '',
      category: '进行中',
      stage: '计划中',
      hypothesis: '',
      conclusion: '',
      favorite: false,
      assets: const [],
      icon: 0,
      color: 0xff123456,
      deleted: false,
      deletedAt: BigInt.zero,
      todos: const [],
      completed: const [],
      tasks: const [
        VersionedTask(
          id: 'task',
          text: 'Synthetic task',
          completion: VersionedTaskCompletion.incomplete,
          legacyCompleted: false,
          legacyDuplicates: 0,
        ),
      ],
      origin: null,
      retiredTaskIds: const [],
      projectedStage: '计划中',
      completeCount: 0,
      incompleteCount: 1,
      ambiguousCount: 0,
    ),
  );
  return [
    Idea(
      'Legacy',
      '',
      '进行中',
      Idea.icons.first,
      const Color(0xff123456),
      id: 'legacy',
      todos: const ['same', 'same'],
    ),
    Idea(
      modern.source.title,
      '',
      '进行中',
      Idea.icons.first,
      const Color(0xff123456),
      id: modern.id,
      versioned: modern,
    ),
  ];
}

void main() {
  late Map<String, String> env;
  late File database;
  late File output;

  setUp(() async {
    final temp = await Directory.systemTemp.createTemp(
      'morrow-startup-contract-',
    );
    addTearDown(() => temp.delete(recursive: true));
    database = File('${temp.path}/workbench.db');
    await database.writeAsBytes([1, 2, 3]);
    output = File('${temp.path}/report.json');
    env = {
      'MORROW_WORKBENCH_HOST': 'stub-host',
      'MORROW_WORKBENCH_PACKAGE': 'stub-package',
      'MORROW_STARTUP_LIBRARY': temp.path,
      'MORROW_STARTUP_OUTPUT': output.path,
    };
  });

  test(
    'original four settings measure the typed snapshot exactly once',
    () async {
      final host = _Host(_mixedCards());
      expect(NativeStartupProfile.requested(env), isTrue);
      await NativeStartupProfile.fromEnvironment(env).run(() async => host);
      expect(host.calls, [
        'preferences',
        'workspace',
        'locale',
        'font',
        'close',
      ]);
      final raw = await output.readAsString();
      expect(raw, isNot(contains('Synthetic')));
      final result = jsonDecode(raw) as Map<String, dynamic>;
      expect(result['cards'], 2);
      expect(result['legacy_cards'], 1);
      expect(result['versioned_cards'], 1);
      expect(result['tasks'], 3);
      expect(result['attachments'], 0);
      expect(result['writable'], true);
      expect(result['host_mode'], 'direct');
      expect(result['database_bytes_before_open'], 3);
      expect(result['test_process_rss_bytes_at_ready'], greaterThan(0));
      for (final key in [
        'host_open_ms',
        'preferences_ms',
        'content_ms',
        'locale_ms',
        'font_ms',
        'storage_open_ms',
        'presentation_ms',
        'ready_ms',
      ]) {
        expect(result[key], greaterThanOrEqualTo(0), reason: key);
      }
      expect(
        result['ready_ms'],
        closeTo(
          result['host_open_ms'] +
              result['storage_open_ms'] +
              result['presentation_ms'],
          0.001,
        ),
      );
    },
  );

  test('an optional exact card count is checked and recorded', () async {
    env['MORROW_STARTUP_EXPECTED_CARDS'] = '1000';
    final host = _Host(_mixedCards());
    await expectLater(
      NativeStartupProfile.fromEnvironment(env).run(() async => host),
      throwsStateError,
    );
    expect(host.calls.last, 'close');
    expect(await output.exists(), isFalse);
    env['MORROW_STARTUP_EXPECTED_CARDS'] = '2';
    await NativeStartupProfile.fromEnvironment(env)
        .run(() async => _Host(_mixedCards()));
    expect(jsonDecode(await output.readAsString())['expected_cards'], 2);
  });

  test(
    'partial settings and invalid counts cannot silently skip a requested run',
    () {
      expect(
        NativeStartupProfile.requested({'MORROW_WORKBENCH_HOST': 'host'}),
        isFalse,
      );
      for (final raw in ['', '0', '-1', '1.5']) {
        env['MORROW_STARTUP_EXPECTED_CARDS'] = raw;
        expect(
          () => NativeStartupProfile.fromEnvironment(env),
          throwsArgumentError,
        );
      }
      env.remove('MORROW_STARTUP_EXPECTED_CARDS');
      env.remove('MORROW_STARTUP_OUTPUT');
      expect(NativeStartupProfile.requested(env), isTrue);
      expect(
        () => NativeStartupProfile.fromEnvironment(env),
        throwsArgumentError,
      );
    },
  );

  test(
    'missing or empty DB cannot trigger creation of a fresh library',
    () async {
      final request = NativeStartupProfile.fromEnvironment(env);
      await database.writeAsBytes([]);
      await expectLater(
        request.run(() async => fail('opened empty DB')),
        throwsStateError,
      );
      await database.delete();
      await expectLater(
        request.run(() async => fail('created missing DB')),
        throwsStateError,
      );
      expect(await output.exists(), isFalse);
    },
  );

  test('empty snapshots and close errors do not publish a sample', () async {
    final request = NativeStartupProfile.fromEnvironment(env);
    for (final host in [_Host([]), _Host(_mixedCards(), failClose: true)]) {
      await expectLater(request.run(() async => host), throwsStateError);
      expect(host.calls.last, 'close');
      expect(await output.exists(), isFalse);
    }
  });
}
