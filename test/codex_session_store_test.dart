import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:morrow_studio/plugins/codex_connection.dart';
import 'package:morrow_studio/plugins/codex_session_files.dart';
import 'package:morrow_studio/plugins/codex_sessions.dart';
import 'package:morrow_studio/plugins/codex_reference.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'external_plugin_native_test.dart' show removeTestDirectory;

void main() {
  test('Android API connections stay with their workbench library', () async {
    final root = await Directory.systemTemp.createTemp('morrow-external-codex-api-');
    addTearDown(() => removeTestDirectory(root));
    final first = CodexSessionFiles('${root.path}/first');
    final other = CodexSessionFiles('${root.path}/other');
    SharedPreferences.setMockInitialValues({
      CodexConnection.key(null): jsonEncode({
        'subscription': true,
        'reference': '',
        'url': '',
        'model': 'desktop-model',
        'api': 'responses',
      }),
    });

    final initial = await CodexConnection.load(null, androidFiles: first);
    expect(initial.subscription, isFalse);
    expect(initial.url, isEmpty);
    expect(initial.disableThinking, isFalse);

    const connection = CodexConnection(
      subscription: false,
      reference: 'stored-endpoint',
      url: 'https://models.example.invalid/v1/chat/completions',
      model: 'library-model',
      api: CodexApi.chat,
      disableThinking: true,
    );
    await connection.save(null, androidFiles: first);
    final reopened = await CodexConnection.load(
      null,
      androidFiles: CodexSessionFiles('${root.path}/first'),
    );
    expect(reopened.reference, connection.reference);
    expect(reopened.model, connection.model);
    expect(reopened.api, CodexApi.chat);
    expect(reopened.disableThinking, isTrue);
    final old = (await first.read('connection'))!..remove('disableThinking');
    await first.write('connection', old);
    expect(
      (await CodexConnection.load(null, androidFiles: first)).disableThinking,
      isFalse,
    );
    await first.write('connection', {
      ...old,
      'api': 'responses',
      'disableThinking': true,
    });
    expect(
      (await CodexConnection.load(null, androidFiles: first)).disableThinking,
      isFalse,
    );
    expect((await CodexConnection.load(null, androidFiles: other)).url, isEmpty);
    expect((await CodexConnection.load(null)).model, 'desktop-model');
    await expectLater(
      const CodexConnection().save(null, androidFiles: first),
      throwsStateError,
    );
  });

  test('previous conversations, names and models survive restart; interrupted deletion purges only its owner', () async {
    final dir = await Directory.systemTemp.createTemp(
      'morrow-external-session-management-',
    );
    try {
      final a = CodexSessions(dir.path);
      await a.ready();
      final old = a.current!;
      final t = await a.begin(old, 'first', 'codex.assist.ask');
      t.status = CodexTurnStatus.complete;
      t.answer = 'persist me';
      await a.record(old, t);
      await expectLater(a.remove(old), throwsStateError);
      a.runningId = null;
      old.models['codex'] = 'model-a';
      await a.rename(old, 'My archive');
      final retained = await a.create();
      retained.draft = 'Keep independently';
      await a.meta(retained);
      await a.archive(old, true);
      a.dispose();
      final b = CodexSessions(dir.path);
      await b.ready();
      final restored = b.items.singleWhere((s) => s.id == old.id);
      expect(restored.archived, true);
      expect(restored.title, 'My archive');
      expect(b.current!.draft, 'Keep independently');
      expect(restored.models['codex'], 'model-a');
      await b.archive(restored, false);
      await b.select(restored);
      expect(restored.turns!.single.answer, 'persist me');
      // A metadata file from before model selection or archiving still opens.
      final prior = await b.files.read('s-${retained.id}');
      prior!.remove('models');
      prior.remove('archived');
      await b.files.write('s-${retained.id}', prior);
      await b.files.write('d-${old.id}', {'deleted': true});
      b.dispose();
      final c = CodexSessions(dir.path);
      await c.ready();
      expect(c.items.map((s) => s.id), [retained.id]);
      expect(c.current!.models, isEmpty);
      expect(await c.files.list('t-${old.id}-'), isEmpty);
      expect(await c.files.read('d-${old.id}'), isNull);
      await c.remove(c.current!);
      expect(c.current!.id, isNot(retained.id));
      expect(c.current!.turns, isEmpty);
      c.dispose();
    } finally {
      await removeTestDirectory(dir);
    }
  }, skip: !Platform.isWindows);

  test('long sessions reopen with on-demand earlier turns, isolated libraries and an interrupted partial answer', () async {
    final dir = await Directory.systemTemp.createTemp(
      'morrow-external-session-history-',
    );
    final elsewhere = await Directory.systemTemp.createTemp(
      'morrow-external-session-history-',
    );
    try {
      final a = CodexSessions(dir.path);
      await a.ready();
      final original = a.current!;
      a.attach(original, 'local-id', 'Sample reference');
      for (var i = 1; i <= 125; i++) {
        final t = await a.begin(original, 'Question $i', 'codex.assist.ask');
        t.answer = i == 1 ? 'EARLY-CUE' : 'Later material 😀 ${'x' * 420}';
        t.status = CodexTurnStatus.complete;
        await a.record(original, t);
        a.runningId = null;
      }
      final partial = await a.begin(
        original,
        'Interrupted query',
        'codex.assist.ask',
      );
      partial.answer = 'Visible before close';
      await a.record(original, partial);
      final second = await a.create();
      second.draft = 'new draft';
      await a.meta(second);
      a.dispose();
      final b = CodexSessions(dir.path);
      await b.ready();
      expect(b.current!.draft, 'new draft');
      expect(b.current!.turns, isEmpty);
      await b.select(b.items.singleWhere((s) => s.id == original.id));
      final restored = b.current!;
      expect(restored.turns!.length, 126);
      expect(restored.turns!.last.status, CodexTurnStatus.interrupted);
      expect(restored.turns!.last.answer, 'Visible before close');
      final next = await b.begin(
        restored,
        'Recall the earliest cue',
        'codex.assist.ask',
      );
      final recent = b.recent(restored, next);
      expect(jsonEncode(recent), isNot(contains('EARLY-CUE')));
      expect(recent.last['turn'], 125);
      final reader = CodexReferenceReader(
        restored,
        next,
        (id) => throw StateError('not available'),
      );
      expect(
        reader.read({'ref': 'turn:1', 'offset': 0}),
        contains('EARLY-CUE'),
      );
      expect(
        reader.read({'ref': 'history', 'offset': 0}),
        contains('Question 1'),
      );
      expect(reader.read({'ref': 'turn:126', 'offset': 0}), contains('error'));
      expect(
        reader.read({'ref': 'card:2', 'offset': 0}),
        contains('not linked'),
      );
      b.dispose();
      final c = CodexSessions(elsewhere.path);
      await c.ready();
      expect(c.items.length, 1);
      expect(c.current!.turns, isEmpty);
      expect(c.current!.references, isEmpty);
      c.dispose();
    } finally {
      await removeTestDirectory(dir);
      await removeTestDirectory(elsewhere);
    }
  }, skip: !Platform.isWindows);
}
