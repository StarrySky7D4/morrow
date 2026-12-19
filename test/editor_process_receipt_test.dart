import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'fixtures/editor_process_receipt.dart';

void main() {
  late Directory directory;
  late File receipt;

  setUp(() {
    directory = Directory.systemTemp.createTempSync('morrow-editor-receipt-');
    receipt = File('${directory.path}/new-edit.json');
  });

  tearDown(() {
    if (receipt.existsSync()) receipt.deleteSync();
    directory.deleteSync();
  });

  final valid = {'phase': 'new-edit', 'pid': pid + 1, 'complete': true};

  testWidgets('reads a previous editor process receipt on the real clock', (
    tester,
  ) async {
    final record = {...valid, 'draft_id': '草稿 😀', 'generation': '3'};
    receipt.writeAsStringSync(jsonEncode(record), flush: true);
    expect(await readEditorPhase(tester, directory, 'new-edit'), record);
  });

  testWidgets('requires the expected phase receipt to exist', (tester) async {
    await expectLater(
      readEditorPhase(tester, directory, 'new-edit'),
      throwsStateError,
    );
  });

  for (final invalid in {
    'truncated': '{',
    'array': '[]',
    'different phase': jsonEncode({...valid, 'phase': 'new-seed'}),
    'incomplete': jsonEncode({...valid, 'complete': false}),
    'missing pid': jsonEncode({'phase': 'new-edit', 'complete': true}),
    'nonpositive pid': jsonEncode({...valid, 'pid': 0}),
    'current process': jsonEncode({...valid, 'pid': pid}),
  }.entries) {
    testWidgets('rejects invalid editor receipt (${invalid.key})', (
      tester,
    ) async {
      receipt.writeAsStringSync(invalid.value, flush: true);
      await expectLater(
        readEditorPhase(tester, directory, 'new-edit'),
        throwsFormatException,
      );
    });
  }
}
