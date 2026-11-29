import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:morrow_studio/plugins/codex_sessions.dart';
import 'package:morrow_studio/plugins/codex_reference.dart';

import 'external_plugin_native_test.dart' show removeTestDirectory;

void main() {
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
