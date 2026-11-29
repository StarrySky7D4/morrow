import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:morrow_studio/plugins/codex_sessions.dart';

import 'codex_assist_test.dart' show delta, terminal;
import 'codex_assist_widget_native_test.dart'
    show Desk, configure, dragCard, enable, flip, key, visibleTap;
import 'editor_draft_default_native_test.dart' show until;
import 'external_plugin_native_test.dart' show removeTestDirectory;

void main() {
  testWidgets(
    'choose a discovered model, read a long message and attachment, then rename, archive, restore and delete the conversation',
    (t) async {
      SharedPreferences.setMockInitialValues({});
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(1440, 1000);
      addTearDown(t.view.reset);
      final full =
          '起点${'山路清晨。' * 4900}中段标记 JASPER-MIDDLE ${'松林晚风。' * 4200}终点 END-812';
      final middle = full.indexOf('中段标记');
      late Directory profile;
      late Desk work;
      late HttpServer server;
      final posts = <Map>[], gets = <String>[];
      late String savedId;
      await t.runAsync(() async {
        profile = await Directory.systemTemp.createTemp(
          'morrow-external-session-controls-',
        );
        work = await Desk.open(profile, seed: true);
        server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        server.listen((req) async {
          final out = req.response;
          if (req.method == 'GET') {
            gets.add(req.uri.path);
            out.headers.contentType = ContentType.json;
            out.write(
              jsonEncode({
                'data': [
                  {'id': 'fixture'},
                  {'id': 'fixture-long'},
                ],
              }),
            );
          } else {
            final body = jsonDecode(await utf8.decoder.bind(req).join()) as Map;
            posts.add(body);
            out.headers.contentType = ContentType(
              'text',
              'event-stream',
              charset: 'utf-8',
            );
            if (posts.length == 1) {
              final calls = [
                ('read-question', 'question', middle),
                ('read-file', 'card:1/attachment:1', 0),
              ];
              out.write(
                'data: ${jsonEncode({
                  'type': 'response.completed',
                  'response': {
                    'id': 'read',
                    'status': 'completed',
                    'output': [
                      for (final c in calls) {
                          'type': 'function_call',
                          'call_id': c.$1,
                          'name': 'morrow_read',
                          'arguments': jsonEncode({'ref': c.$2, 'offset': c.$3}),
                        },
                    ],
                  },
                })}\n\n',
              );
            } else {
              out.write(delta('Confirmed both reads.'));
              out.write(terminal('Confirmed both reads.'));
            }
          }
          await out.close();
        });
      });
      Future<void> menu(String value) async {
        await visibleTap(t, key('codex-session-menu'));
        await visibleTap(t, find.text(value).last);
      }

      var closed = false;
      try {
        await work.mount(t);
        await enable(t);
        await dragCard(t);
        await configure(
          t,
          'http://127.0.0.1:${server.port}/gateway/v1/responses',
        );
        await visibleTap(t, key('codex-model-picker'));
        await visibleTap(t, key('codex-model-fixture-long'));
        await visibleTap(t, key('codex-long-edit'));
        await t.enterText(key('codex-long-field'), full);
        await visibleTap(t, key('codex-long-close'));
        expect(t.widget<TextField>(key('codex-prompt')).controller!.text, full);
        await visibleTap(t, key('codex-send'));
        await until(
          t,
          () =>
              key('codex-answer-1').evaluate().isNotEmpty &&
              key('codex-stop').evaluate().isEmpty,
        );
        expect(posts.length, 2);
        expect(gets, ['/gateway/v1/models']);
        expect(posts.every((p) => p['model'] == 'fixture-long'), true);
        expect(jsonEncode(posts[0]), contains('question_ref'));
        expect(jsonEncode(posts[0]), isNot(contains('JASPER-MIDDLE')));
        expect(jsonEncode(posts[0]), isNot(contains('MOSS-ORBIT')));
        expect(jsonEncode(posts[1]), contains('JASPER-MIDDLE'));
        expect(jsonEncode(posts[1]), contains('MOSS-ORBIT'));
        await visibleTap(t, find.text('Read full question'));
        expect(find.text(full), findsOneWidget);
        await visibleTap(t, key('codex-long-close'));
        await menu('Rename');
        await t.enterText(key('codex-name-field'), 'Trail atlas');
        await visibleTap(t, key('codex-name-save'));
        await until(t, () => find.text('Trail atlas').evaluate().isNotEmpty);
        savedId = t
            .widget<DropdownButton<String>>(key('codex-sessions'))
            .value!;
        await menu('Archive');
        await until(
          t,
          () =>
              t.widget<DropdownButton<String>>(key('codex-sessions')).value !=
              savedId,
        );
        await work.close(t);
        closed = true;
        work = (await t.runAsync(() => Desk.open(profile)))!;
        closed = false;
        await work.mount(t);
        await flip(t);
        await menu('Archived conversations');
        expect(find.text('Trail atlas'), findsOneWidget);
        await visibleTap(t, key('codex-restore-$savedId'));
        await until(t, () => key('codex-answer-1').evaluate().isNotEmpty);
        expect(find.text('fixture-long'), findsOneWidget);
        await menu('Delete conversation');
        await visibleTap(t, find.text('Cancel').last);
        expect(key('codex-answer-1'), findsOneWidget);
        await menu('Delete conversation');
        await visibleTap(t, key('codex-confirm-delete'));
        await until(t, () => key('codex-answer-1').evaluate().isEmpty);
        await work.close(t);
        closed = true;
        await t.runAsync(() async {
          final book = CodexSessions(profile.path);
          await book.ready();
          expect(book.items.any((s) => s.id == savedId), false);
          expect((await book.files.list('t-$savedId-')), isEmpty);
          expect(await book.files.read('s-$savedId'), isNull);
          book.dispose();
        });
      } finally {
        if (!closed) await work.close(t);
        await t.runAsync(() async {
          await server.close(force: true);
          await removeTestDirectory(profile);
        });
      }
    },
    skip:
        !Platform.isWindows ||
        Platform.environment['MORROW_CODEX_ASSIST_BUNDLE'] == null,
    timeout: const Timeout(Duration(minutes: 4)),
  );
}
