import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:morrow_studio/main.dart';
import 'package:morrow_studio/attachments/attachment.dart';
import 'package:morrow_studio/media/texture_source.dart';
import 'package:morrow_studio/plugins/codex_login.dart';
import 'package:morrow_studio/content/idea_markdown.dart';
import 'package:morrow_studio/plugins/codex_connection.dart';
import 'package:morrow_studio/plugins/studio_storage.dart';
import 'package:morrow_studio/plugins/workbench_backend.dart';
import 'package:morrow_studio/plugins/workbench_native.dart';

import 'codex_assist_test.dart' show delta, terminal;
import 'editor_draft_default_native_test.dart' show native, until;
import 'external_plugin_native_test.dart' show removeTestDirectory;

Future<void> visibleTap(WidgetTester t, Finder f) async {
  await until(t, () => f.evaluate().isNotEmpty);
  await t.ensureVisible(f.first);
  await t.pump(const Duration(milliseconds: 300));
  await until(t, () => f.first.hitTestable().evaluate().isNotEmpty);
  await t.tap(f.first);
  await t.pump();
  await t.pump(const Duration(milliseconds: 350));
}

Finder key(String value) => find.byKey(ValueKey(value));
const title = 'Field notes',
    secret = 'OCHRE-KIOSK',
    other = 'UNRELATED-CARD-TEXT';

class Desk {
  Desk(this.profile, this.workbench, this.storage);
  final Directory profile;
  final RustWorkbench workbench;
  final RustStudioStorage storage;
  static Future<Desk> open(Directory root, {bool seed = false}) async {
    final env = Platform.environment;
    final w = await RustWorkbench.open(
      executable: env['MORROW_WORKBENCH_HOST']!,
      supervisorExecutable: env['MORROW_WORKBENCH_SUPERVISOR']!,
      package: env['MORROW_WORKBENCH_PACKAGE']!,
      managed: true,
      directory: root,
    );
    if (seed) {
      final attachment = File.fromUri(root.uri.resolve('trail-notes.txt'));
      await attachment.writeAsString('The attachment codeword is MOSS-ORBIT.');
      for (final row in [
        ('field', title, secret),
        ('other', 'Other card', other),
      ]) {
        await w.apply(
          PluginAction.create,
          Idea(
            row.$2,
            row.$3,
            '灵感',
            Idea.icons.first,
            const Color(0xff334455),
            id: row.$1,
            attachments: row.$1 == 'field'
                ? [
                    IdeaAttachment(
                      source: TextureSource(
                        location: attachment.path,
                        name: 'trail-notes.txt',
                        kind: TextureKind.file,
                        local: true,
                      ),
                      size: await attachment.length(),
                    ),
                  ]
                : const [],
          ),
        );
      }
    }
    return Desk(root, w, await RustStudioStorage.open(w));
  }

  Future<void> mount(WidgetTester t) => t.pumpWidget(
    MorrowApp(
      storage: storage,
      workbench: workbench,
      libraryDirectory: profile.path,
      initialLocale: const Locale('en'),
    ),
  );
  Future<void> close(WidgetTester t) async {
    final prep = await native(t, workbench.prepareEditorDraftClose());
    await t.pumpWidget(const SizedBox.shrink());
    await native(t, workbench.finishEditorDraftClose(prep));
    await native(t, workbench.close());
    expect(await t.runAsync(() => workbench.process.exitCode), 0);
  }
}

Future<void> flip(WidgetTester t) async {
  if (key('codex-sessions').evaluate().isEmpty) {
    await visibleTap(t, key('codex-flip-open'));
  }
  await until(t, () => key('codex-sessions').evaluate().isNotEmpty);
}

Future<void> enable(WidgetTester t) async {
  await flip(t);
  await visibleTap(t, key('codex-enable'));
  await until(t, () => key('codex-actions').evaluate().isNotEmpty);
}

Future<void> dragCard(WidgetTester t) async {
  final card = key('card-drag:field'), rail = key('codex-drop-target');
  await until(t, () => card.evaluate().isNotEmpty);
  await t.ensureVisible(card);
  await t.pump();
  final start = t.getCenter(card), end = t.getCenter(rail);
  final gesture = await t.startGesture(start);
  await gesture.moveBy(const Offset(25, 1));
  await t.pump();
  await gesture.moveTo(end);
  await t.pump();
  await gesture.up();
  await t.pump();
  await until(
    t,
    () => find.widgetWithText(InputChip, title).evaluate().isNotEmpty,
  );
}

Future<void> send(WidgetTester t, String text) async {
  await t.enterText(key('codex-prompt'), text);
  await visibleTap(t, key('codex-send'));
}

Future<void> configure(WidgetTester t, String base, {bool first = true}) async {
  await visibleTap(t, key('codex-connection'));
  if (first) await visibleTap(t, key('codex-api-mode'));
  await t.enterText(key('codex-service-url'), base);
  if (first) {
    await t.enterText(key('codex-model'), 'fixture');
    await t.enterText(key('codex-api-key'), 'fixture-key');
  }
  await visibleTap(t, key('codex-save-connection'));
  await until(
    t,
    () =>
        key('codex-save-connection').evaluate().isEmpty &&
        find.text('fixture').evaluate().isNotEmpty,
  );
}

String chatChunk(Map d, String? reason) =>
    'data: ${jsonEncode({
      'id': 'test',
      'choices': [
        {'index': 0, 'delta': d, 'finish_reason': reason},
      ],
    })}\n\n';
void main() {
  final env = Platform.environment;
  final unavailable =
      !Platform.isWindows || env['MORROW_CODEX_ASSIST_BUNDLE'] == null;
  testWidgets(
    'rail streams distinct frames, reads dropped references on demand, switches and reopens conversations',
    (t) async {
      SharedPreferences.setMockInitialValues({});
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(1500, 1000);
      addTearDown(t.view.reset);
      late Directory profile;
      late Desk w;
      late HttpServer server;
      final release2 = Completer<void>(),
          release3 = Completer<void>(),
          releaseEnd = Completer<void>();
      final requests = <Map>[];
      final auth = <String?>[];
      final receivedPaths = <String>[];
      late StreamSubscription<HttpRequest> listener;
      var closed = false, ok = false;
      await t.runAsync(() async {
        profile = await Directory.systemTemp.createTemp(
          'morrow-external-session-rail-',
        );
        w = await Desk.open(profile, seed: true);
        server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        listener = server.listen((req) async {
          final data = jsonDecode(await utf8.decoder.bind(req).join()) as Map;
          requests.add(data);
          receivedPaths.add(req.uri.path);
          auth.add(req.headers.value('authorization'));
          final n = requests.length,
              chat = req.uri.path.endsWith('completions');
          final out = req.response;
          out.headers.contentType = ContentType(
            'text',
            'event-stream',
            charset: 'utf-8',
          );
          out.bufferOutput = false;
          try {
            if (n == 1 || n == 3) {
              if (chat) {
                out.write(
                  chatChunk({
                    'tool_calls': [
                      {
                        'index': 0,
                        'id': 'r1',
                        'type': 'function',
                        'function': {
                          'name': 'morrow_read',
                          'arguments': '{"ref":"turn:1","offset":0}',
                        },
                      },
                    ],
                  }, null),
                );
                out.write(chatChunk({}, 'tool_calls'));
                out.write('data: [DONE]\n\n');
              } else {
                out.write(
                  'data: ${jsonEncode({
                    'type': 'response.completed',
                    'response': {
                      'id': 'tool-test',
                      'status': 'completed',
                      'output': [
                        {'type': 'function_call', 'call_id': 'r1', 'name': 'morrow_read', 'arguments': '{"ref":"card:1","offset":0}'},
                      ],
                    },
                  })}\n\n',
                );
              }
            } else if (n == 2) {
              out.write(delta('First. '));
              await out.flush();
              await release2.future;
              out.write(delta('Second. '));
              await out.flush();
              await release3.future;
              out.write(delta('Third.'));
              await out.flush();
              await releaseEnd.future;
              out.write(terminal('First. Second. Third.'));
            } else if (n == 4) {
              out.write(
                chatChunk({
                  'content': 'Our first answer had three parts.',
                }, null),
              );
              out.write(chatChunk({}, 'stop'));
              out.write('data: [DONE]\n\n');
            } else {
              out.write(chatChunk({'content': 'Partial to keep'}, null));
              await out.flush();
              await Future<void>.delayed(const Duration(seconds: 2));
            }
            await out.close();
          } on IOException {
            /* a stopped turn closes the response */
          }
        });
      });
      try {
        await w.mount(t);
        await enable(t);
        await dragCard(t);
        expect(requests, isEmpty);
        final base = 'http://127.0.0.1:${server.port}/gateway';
        await configure(t, '$base/v1/responses');
        expect(
          (await SharedPreferences.getInstance()).getString(
            CodexConnection.key(profile.path),
          ),
          isNot(contains('fixture-key')),
        );
        await visibleTap(t, key('codex-actions'));
        await visibleTap(t, find.text('Rewrite text'));
        await send(t, 'Rewrite the field note');
        await until(t, () => find.text('First. ').evaluate().isNotEmpty);
        expect(requests.length, 2);
        expect(jsonEncode(requests.first), isNot(contains(secret)));
        expect(jsonEncode(requests.first), contains('card:1'));
        expect(jsonEncode(requests[1]), contains(secret));
        expect(jsonEncode(requests), isNot(contains(other)));
        expect(find.text('Review in original draft'), findsNothing);
        await visibleTap(t, key('codex-new-session'));
        await until(t, () => find.text('First. ').evaluate().isEmpty);
        await t.enterText(key('codex-prompt'), 'a separate draft');
        await visibleTap(t, key('codex-sessions'));
        await visibleTap(
          t,
          find.textContaining('Rewrite the field note').hitTestable(),
        );
        await until(t, () => find.text('First. ').evaluate().isNotEmpty);
        release2.complete();
        await until(
          t,
          () => find.text('First. Second. ').evaluate().isNotEmpty,
        );
        release3.complete();
        await until(
          t,
          () => find.text('First. Second. Third.').evaluate().isNotEmpty,
        );
        releaseEnd.complete();
        await visibleTap(t, find.text('Review in original draft'));
        await until(t, () => find.byType(NewIdeaDialog).evaluate().isNotEmpty);
        expect(
          t.widget<TextField>(key('idea-description')).controller!.text,
          'First. Second. Third.',
        );
        await visibleTap(t, key('idea-save'));
        await until(t, () => find.byType(NewIdeaDialog).evaluate().isEmpty);
        await configure(t, '$base/chat/completions', first: false);
        await send(t, 'What did we discuss first?');
        await visibleTap(t, find.text('Confirm send'));
        await until(
          t,
          () =>
              key('codex-answer-2').evaluate().isNotEmpty &&
              key('codex-stop').evaluate().isEmpty,
        );
        expect(
          t.widget<IdeaMarkdown>(key('codex-answer-2')).data,
          contains('three parts'),
        );
        expect(jsonEncode(requests[3]), contains('First. Second. Third.'));
        expect(auth, everyElement('Bearer fixture-key'));
        expect(
          receivedPaths.skip(2),
          everyElement('/gateway/chat/completions'),
        );
        await send(t, 'Stop during this reply');
        await until(
          t,
          () => find.text('Partial to keep').evaluate().isNotEmpty,
        );
        await visibleTap(t, key('codex-stop'));
        await until(t, () => find.text('Stopped').evaluate().isNotEmpty);
        expect(find.text('Partial to keep'), findsOneWidget);
        expect(requests.length, 5);
        await w.close(t);
        closed = true;
        w = (await t.runAsync(() => Desk.open(profile)))!;
        closed = false;
        await w.mount(t);
        await flip(t);
        await until(t, () => find.text('Stopped').evaluate().isNotEmpty);
        expect(find.text('Partial to keep'), findsOneWidget);
        await visibleTap(t, key('codex-sessions'));
        await visibleTap(t, find.text('New conversation').hitTestable());
        await until(
          t,
          () =>
              t.widget<TextField>(key('codex-prompt')).controller!.text ==
              'a separate draft',
        );
        expect(key('codex-answer-1'), findsNothing);
        await w.close(t);
        closed = true;
        ok = true;
      } finally {
        for (final c in [release2, release3, releaseEnd]) {
          if (!c.isCompleted) c.complete();
        }
        if (!closed) await w.close(t);
        await t.runAsync(() async {
          await server.close(force: true);
          await listener.cancel();
          if (ok) await removeTestDirectory(profile);
        });
      }
    },
    skip: unavailable,
    timeout: const Timeout(Duration(minutes: 5)),
  );
  testWidgets(
    'signed-in Codex resolves a reference and paints multiple partial answers in the rail',
    (t) async {
      SharedPreferences.setMockInitialValues({});
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(1280, 900);
      addTearDown(t.view.reset);
      late Directory profile;
      late Desk w;
      await t.runAsync(() async {
        profile = await Directory.systemTemp.createTemp(
          'morrow-external-session-plan-',
        );
        w = await Desk.open(profile, seed: true);
      });
      var ok = false;
      try {
        await w.mount(t);
        await enable(t);
        await dragCard(t);
        final discovered = await t.runAsync(() => CodexLogin().models());
        final model = discovered!.firstWhere((m) => m.isDefault).id;
        await visibleTap(t, key('codex-model-picker'));
        await visibleTap(t, key('codex-model-$model'));
        final entries = List.generate(
          550,
          (i) => '观测记录第$i项，今天木栈道干燥，溪流清澈。',
        ).join('\n');
        final message =
            '$entries\nThe final marker is CEDAR-FOLD. Read the linked card and its trail-notes.txt attachment. Start with all three markers (card, attachment, final marker), then write eight different complete English sentences about a woodland trail.';
        expect(message.runes.length, greaterThan(4096));
        debugPrint(
          'Selected catalog model $model; question ${message.runes.length} Unicode characters.',
        );
        await send(t, message);
        final seen = <String>{};
        final end = DateTime.now().add(const Duration(minutes: 3));
        while (DateTime.now().isBefore(end)) {
          final answer = key('codex-answer-1');
          if (answer.evaluate().isNotEmpty) {
            final widget = t.widget(answer);
            if (widget is SelectableText && widget.data?.isNotEmpty == true) {
              seen.add(widget.data!);
            }
            if (widget is IdeaMarkdown) {
              expect(widget.data, contains(secret));
              expect(widget.data, contains('MOSS-ORBIT'));
              expect(widget.data, contains('CEDAR-FOLD'));
              expect(
                seen.where((v) => v.length < widget.data.length).length,
                greaterThanOrEqualTo(2),
              );
              ok = true;
              break;
            }
          }
          if (find.text('Request failed').evaluate().isNotEmpty) break;
          await t.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 25)),
          );
          await t.pump(const Duration(milliseconds: 25));
        }
        expect(ok, isTrue);
        debugPrint(
          'Windows rail rendered ${seen.length} distinct partial answers before completion.',
        );
      } finally {
        await w.close(t);
        if (ok) await t.runAsync(() => removeTestDirectory(profile));
      }
    },
    skip: unavailable || env['MORROW_TEST_CODEX_INCLUDED_USAGE'] != '1',
    timeout: const Timeout(Duration(minutes: 5)),
  );
}
