import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:morrow_studio/main.dart';
import 'package:morrow_studio/content/idea_markdown.dart';
import 'package:morrow_studio/plugins/codex_assist_card.dart';
import 'package:morrow_studio/plugins/codex_connection.dart';
import 'package:morrow_studio/plugins/studio_storage.dart';
import 'package:morrow_studio/plugins/workbench_backend.dart';
import 'package:morrow_studio/plugins/workbench_native.dart';

import 'codex_assist_test.dart' show delta, terminal;
import 'editor_draft_default_native_test.dart' show native, until;
import 'external_plugin_native_test.dart' show removeTestDirectory;

Future<void> visibleTap(WidgetTester t, Finder finder) async {
  await until(t, () => finder.evaluate().isNotEmpty);
  await t.ensureVisible(finder.first);
  await t.pump(const Duration(milliseconds: 300));
  await until(t, () => finder.first.hitTestable().evaluate().isNotEmpty);
  await t.tap(finder.first);
  await t.pump();
  await t.pump(const Duration(milliseconds: 350));
}

void main() {
  final env = Platform.environment;
  testWidgets(
    'card details and plugin settings open the packaged form and save reviewed drafts',
    (t) async {
      SharedPreferences.setMockInitialValues({});
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(1560, 1200);
      addTearDown(t.view.reset);
      const title = 'Draft an itinerary';
      const body = 'A walk around the lake';
      const answer = 'Walk around the lake at sunrise.';
      const steps = 'Choose a trail\nPack water';
      const checklistTitle = 'Walk checklist';
      late Directory profile;
      late RustWorkbench desk;
      late RustStudioStorage storage;
      late HttpServer server;
      late StreamSubscription<HttpRequest> connection;
      final finish = Completer<void>();
      var posts = 0;
      var closed = false;
      var passed = false;
      final sent = <Object?>[];
      final paths = <String>[];
      final authorization = <String?>[];

      Future<RustWorkbench> open() => RustWorkbench.open(
        executable: env['MORROW_WORKBENCH_HOST']!,
        supervisorExecutable: env['MORROW_WORKBENCH_SUPERVISOR']!,
        package: env['MORROW_WORKBENCH_PACKAGE']!,
        managed: true,
        directory: profile,
      );

      Future<void> closeDesk() async {
        final preparation = await native(t, desk.prepareEditorDraftClose());
        await t.pumpWidget(const SizedBox.shrink());
        await native(t, desk.finishEditorDraftClose(preparation));
        await native(t, desk.close());
        closed = true;
      }

      Future<void> openFromSettings() async {
        await visibleTap(t, find.text('Codex interaction card'));
        final addCard = find.byKey(const ValueKey('codex-add-card'));
        await until(
          t,
          () =>
              addCard.evaluate().isNotEmpty &&
              t.widget<PopupMenuButton<String>>(addCard).enabled,
        );
        await visibleTap(t, addCard);
        await visibleTap(t, find.widgetWithText(PopupMenuItem<String>, title));
      }

      await t.runAsync(() async {
        profile = await Directory.systemTemp.createTemp(
          'morrow-external-codex-form-',
        );
        server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        connection = server.listen((req) async {
          posts++;
          final data = jsonDecode(await utf8.decoder.bind(req).join());
          paths.add(req.uri.path);
          authorization.add(req.headers.value('authorization'));
          final chat = req.uri.path.endsWith('/chat/completions');
          sent.add(
            jsonDecode(
              chat
                  ? data['messages'].last['content'] as String
                  : data['input'] as String,
            ),
          );
          req.response.headers.contentType = ContentType(
            'text',
            'event-stream',
            charset: 'utf-8',
          );
          req.response.bufferOutput = false;
          final reply = posts == 1 ? answer : steps;
          String chunk(String text, String? finish) =>
              'data: ${jsonEncode({
                'id': 'fixture-chat',
                'choices': [
                  {
                    'index': 0,
                    'delta': {'content': text},
                    'finish_reason': finish,
                  },
                ],
              })}\n\n';
          req.response.write(chat ? chunk(reply, null) : delta(reply));
          await req.response.flush();
          await finish.future;
          try {
            req.response.write(
              chat ? '${chunk('', 'stop')}data: [DONE]\n\n' : terminal(reply),
            );
            await req.response.close();
          } on IOException {
            /* The window may have closed on a failed assertion. */
          }
        });
        desk = await open();
        await desk.apply(
          PluginAction.create,
          Idea(
            title,
            body,
            '灵感',
            Idea.icons.first,
            const Color(0xff445566),
            id: 'itinerary',
          ),
        );
        storage = await RustStudioStorage.open(desk);
      });
      try {
        await t.pumpWidget(
          MorrowApp(
            storage: storage,
            workbench: desk,
            initialLocale: const Locale('en'),
            libraryDirectory: profile.path,
          ),
        );
        await visibleTap(t, find.text(title));
        await visibleTap(t, find.byKey(const ValueKey('card-codex')));
        await visibleTap(t, find.byKey(const ValueKey('codex-enable')));
        await until(
          t,
          () =>
              find.byKey(const ValueKey('codex-prompt')).evaluate().isNotEmpty,
        );
        expect(find.text('Codex sign-in'), findsOneWidget);
        await visibleTap(t, find.byKey(const ValueKey('codex-connection')));
        await visibleTap(t, find.byKey(const ValueKey('codex-api-mode')));
        await t.enterText(
          find.byKey(const ValueKey('codex-service-url')),
          'http://127.0.0.1:${server.port}/gateway/v1/responses',
        );
        await t.enterText(
          find.byKey(const ValueKey('codex-model')),
          'fixture-only',
        );
        await t.enterText(
          find.byKey(const ValueKey('codex-api-key')),
          'local-fixture-key',
        );
        await visibleTap(
          t,
          find.byKey(const ValueKey('codex-save-connection')),
        );
        await until(
          t,
          () =>
              find
                  .byKey(const ValueKey('codex-save-connection'))
                  .evaluate()
                  .isEmpty &&
              find.text('fixture-only').evaluate().isNotEmpty,
        );
        expect(find.text('API Key'), findsNothing);
        expect(
          (await SharedPreferences.getInstance()).getString(
            CodexConnection.key(profile.path),
          ),
          isNot(contains('local-fixture-key')),
        );
        expect(posts, 0);
        await visibleTap(t, find.text('Rewrite text'));
        await visibleTap(t, find.byKey(const ValueKey('codex-send')));
        await t.pump(const Duration(milliseconds: 350));
        expect(
          find.textContaining('Send the selected titles'),
          findsOneWidget,
          reason: t
              .widgetList<SelectableText>(find.byType(SelectableText))
              .map((v) => v.data)
              .join(' / '),
        );
        await visibleTap(t, find.text('Cancel'));
        expect(posts, 0);
        await visibleTap(t, find.byKey(const ValueKey('codex-send')));
        await visibleTap(t, find.byKey(const ValueKey('codex-confirm')));
        await until(t, () => find.text(answer).evaluate().isNotEmpty);
        expect(find.text('Review in original draft'), findsNothing);
        finish.complete();
        await until(
          t,
          () => find.text('Review in original draft').evaluate().isNotEmpty,
        );
        expect((await native(t, desk.load())).single.description, body);
        await visibleTap(t, find.text('Review in original draft'));
        await until(t, () => find.byType(NewIdeaDialog).evaluate().isNotEmpty);
        final field = find.byKey(const ValueKey('idea-description'));
        expect(t.widget<TextField>(field).controller!.text, answer);
        expect((await native(t, desk.load())).single.description, body);
        await visibleTap(t, find.byKey(const ValueKey('idea-save')));
        await until(t, () => find.byType(NewIdeaDialog).evaluate().isEmpty);
        expect((await native(t, desk.load())).single.description, answer);
        expect(posts, 1);
        expect(
          (sent.single as Map)['selected_cards'].single['id'],
          'itinerary',
        );
        expect((await native(t, desk.ioStatus())).key, isNull);
        await visibleTap(t, find.byKey(const ValueKey('plugin-settings-open')));
        await openFromSettings();
        expect(find.text('fixture-only'), findsOneWidget);
        await visibleTap(t, find.text('Break into tasks'));
        await visibleTap(t, find.byKey(const ValueKey('codex-send')));
        await visibleTap(t, find.byKey(const ValueKey('codex-confirm')));
        await visibleTap(t, find.text('Review in new draft'));
        await until(t, () => find.byType(NewIdeaDialog).evaluate().isNotEmpty);
        expect((await native(t, desk.load())).length, 1);
        await t.enterText(
          find.byKey(const ValueKey('idea-title')),
          checklistTitle,
        );
        await visibleTap(t, find.byKey(const ValueKey('idea-save')));
        await until(t, () => find.byType(NewIdeaDialog).evaluate().isEmpty);
        expect(
          (await native(
            t,
            desk.load(),
          )).singleWhere((i) => i.title == checklistTitle).todos,
          steps.split('\n'),
        );
        expect(posts, 2);
        expect(paths, everyElement('/gateway/v1/responses'));
        expect(authorization, everyElement('Bearer local-fixture-key'));
        await openFromSettings();
        await visibleTap(t, find.byKey(const ValueKey('codex-connection')));
        await t.enterText(
          find.byKey(const ValueKey('codex-service-url')),
          'http://127.0.0.1:${server.port}/gateway/chat/completions',
        );
        await visibleTap(
          t,
          find.byKey(const ValueKey('codex-save-connection')),
        );
        await until(
          t,
          () =>
              find.text('Save connection').evaluate().isEmpty &&
              t
                      .widget<TextField>(
                        find.byKey(const ValueKey('codex-prompt')),
                      )
                      .enabled ==
                  true,
        );
        final prompt = find.byKey(const ValueKey('codex-prompt'));
        await t.enterText(prompt, 'What should I bring?');
        await visibleTap(t, find.byKey(const ValueKey('codex-send')));
        await visibleTap(t, find.byKey(const ValueKey('codex-confirm')));
        await visibleTap(t, find.byKey(const ValueKey('codex-follow-up')));
        await t.enterText(prompt, 'Which step comes first?');
        await visibleTap(t, find.byKey(const ValueKey('codex-send')));
        await visibleTap(t, find.byKey(const ValueKey('codex-confirm')));
        await until(
          t,
          () => find
              .byKey(const ValueKey('codex-follow-up'))
              .evaluate()
              .isNotEmpty,
        );
        expect(paths.skip(2), everyElement('/gateway/chat/completions'));
        expect(authorization, everyElement('Bearer local-fixture-key'));
        expect(
          (sent.last as Map)['previous_answer'],
          contains('What should I bring?'),
        );
        expect(
          (sent.last as Map)['user_instructions'],
          'Which step comes first?',
        );
        expect(posts, 4);
        expect((await native(t, desk.ioStatus())).key, isNull);
        await closeDesk();
        expect(await t.runAsync(() => desk.process.exitCode), 0);
        await t.runAsync(() async {
          final reopened = await open();
          try {
            final saved = await reopened.load();
            expect(
              saved.singleWhere((i) => i.id == 'itinerary').description,
              answer,
            );
            expect(
              saved.singleWhere((i) => i.title == checklistTitle).todos,
              steps.split('\n'),
            );
          } finally {
            await reopened.close();
          }
        });
        passed = true;
      } finally {
        if (!finish.isCompleted) finish.complete();
        if (!closed) await closeDesk();
        await t.runAsync(() async {
          await server.close(force: true);
          await connection.cancel();
          if (passed) {
            await removeTestDirectory(profile);
          } else {
            debugPrint('Retained failed Codex form profile: ${profile.path}');
          }
        });
      }
    },
    skip: !Platform.isWindows || env['MORROW_CODEX_ASSIST_BUNDLE'] == null,
    timeout: const Timeout(Duration(minutes: 4)),
  );

  testWidgets(
    'the Windows card answers from its selected text using the signed-in Codex plan',
    (t) async {
      SharedPreferences.setMockInitialValues({});
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(1280, 1000);
      addTearDown(t.view.reset);
      late Directory profile;
      late RustWorkbench desk;
      late RustStudioStorage storage;
      const title = 'Rehearsal cue';
      const body = 'The rehearsal code word is MARIGOLD.';
      await t.runAsync(() async {
        profile = await Directory.systemTemp.createTemp(
          'morrow-external-codex-plan-',
        );
        desk = await RustWorkbench.open(
          executable: env['MORROW_WORKBENCH_HOST']!,
          supervisorExecutable: env['MORROW_WORKBENCH_SUPERVISOR']!,
          package: env['MORROW_WORKBENCH_PACKAGE']!,
          managed: true,
          directory: profile,
        );
        await desk.apply(
          PluginAction.create,
          Idea(
            title,
            body,
            '灵感',
            Idea.icons.first,
            const Color(0xff445566),
            id: 'rehearsal',
          ),
        );
        storage = await RustStudioStorage.open(desk);
      });
      var passed = false;
      try {
        await t.pumpWidget(
          MorrowApp(
            storage: storage,
            workbench: desk,
            initialLocale: const Locale('en'),
            libraryDirectory: profile.path,
          ),
        );
        await visibleTap(t, find.text(title));
        await visibleTap(t, find.byKey(const ValueKey('card-codex')));
        await visibleTap(t, find.byKey(const ValueKey('codex-enable')));
        final prompt = find.byKey(const ValueKey('codex-prompt'));
        await until(t, () => prompt.evaluate().isNotEmpty);
        expect(find.text('Codex sign-in'), findsOneWidget);
        await t.enterText(
          prompt,
          'What is the rehearsal code word? Answer with only that word in uppercase.',
        );
        await visibleTap(t, find.byKey(const ValueKey('codex-send')));
        await visibleTap(t, find.byKey(const ValueKey('codex-confirm')));
        final completed = find.byKey(const ValueKey('codex-follow-up'));
        final end = DateTime.now().add(const Duration(minutes: 3));
        while (completed.evaluate().isEmpty && DateTime.now().isBefore(end)) {
          await t.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 75)),
          );
          await t.pump(const Duration(milliseconds: 75));
          final error = t.takeException();
          if (error != null) throw error;
          if (find.byType(LinearProgressIndicator).evaluate().isEmpty &&
              find.byKey(const ValueKey('codex-confirm')).evaluate().isEmpty &&
              completed.evaluate().isEmpty) {
            fail(
              t
                  .widgetList<SelectableText>(find.byType(SelectableText))
                  .map((w) => w.data ?? w.textSpan?.toPlainText())
                  .join(' '),
            );
          }
        }
        expect(completed, findsOneWidget);
        final answer = find.descendant(
          of: find.byType(CodexAssistCard),
          matching: find.byType(IdeaMarkdown),
        );
        expect(t.widget<IdeaMarkdown>(answer).data.trim(), 'MARIGOLD');
        expect((await native(t, desk.load())).single.description, body);
        passed = true;
      } finally {
        final preparation = await native(t, desk.prepareEditorDraftClose());
        await t.pumpWidget(const SizedBox.shrink());
        await native(t, desk.finishEditorDraftClose(preparation));
        await native(t, desk.close());
        expect(await t.runAsync(() => desk.process.exitCode), 0);
        if (passed) await t.runAsync(() => removeTestDirectory(profile));
      }
    },
    skip:
        !Platform.isWindows ||
        env['MORROW_CODEX_ASSIST_BUNDLE'] == null ||
        env['MORROW_TEST_CODEX_INCLUDED_USAGE'] != '1',
    timeout: const Timeout(Duration(minutes: 5)),
  );
}
