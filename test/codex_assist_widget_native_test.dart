import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:morrow_studio/main.dart';
import 'package:morrow_studio/plugins/codex_assist.dart';
import 'package:morrow_studio/plugins/endpoint_control.dart';
import 'package:morrow_studio/plugins/studio_storage.dart';
import 'package:morrow_studio/plugins/workbench_backend.dart';
import 'package:morrow_studio/plugins/workbench_native.dart';

import 'codex_assist_test.dart' show delta, terminal;
import 'editor_draft_default_native_test.dart' show native, until;
import 'external_plugin_native_test.dart' show removeTestDirectory;

void main() {
  final env = Platform.environment;
  testWidgets(
    'card details and plugin settings open the packaged form and save reviewed drafts',
    (t) async {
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

      Future<void> visibleTap(Finder finder) async {
        await until(t, () => finder.evaluate().isNotEmpty);
        await t.ensureVisible(finder.first);
        await t.pump(const Duration(milliseconds: 300));
        await until(t, () => finder.first.hitTestable().evaluate().isNotEmpty);
        await t.tap(finder.first);
        await t.pump();
        await t.pump(const Duration(milliseconds: 350));
      }

      await t.runAsync(() async {
        profile = await Directory.systemTemp.createTemp(
          'morrow-external-codex-form-',
        );
        server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        connection = server.listen((req) async {
          posts++;
          final data = jsonDecode(await utf8.decoder.bind(req).join());
          sent.add(jsonDecode(data['input'] as String));
          req.response.headers.contentType = ContentType(
            'text',
            'event-stream',
            charset: 'utf-8',
          );
          req.response.bufferOutput = false;
          final reply = posts == 1 ? answer : steps;
          req.response.write(delta(reply));
          await req.response.flush();
          await finish.future;
          try {
            req.response.write(terminal(reply));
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
        await visibleTap(find.text(title));
        await visibleTap(find.byKey(const ValueKey('card-codex')));
        await visibleTap(find.text('Enable Codex assistance'));
        await visibleTap(find.byKey(const ValueKey('codex-confirm')));
        await until(
          t,
          () => find
              .text('Configure endpoint and credentials')
              .evaluate()
              .isNotEmpty,
        );
        final service = CodexAssist(
          desk,
          desk,
          desk,
          isCurrent: () => true,
          bundlePath: desk.bundledCodexPackage,
        );
        final catalog = await native(t, service.catalog());
        final transport = catalog.find(codexTransportId)!;
        await native(
          t,
          desk.saveEndpoint(
            reference: Uint8List(0),
            expectedRevision: BigInt.zero,
            registryRevision: catalog.revision,
            lifetimeDays: 1,
            policy: EndpointPolicy(
              packageId: transport.id,
              packageDigest: transport.digest,
              origin: 'http://127.0.0.1:${server.port}',
              profile: 2,
              methods: ['POST'],
              credentialReference: Uint8List(0),
              rootCertificate: Uint8List(0),
              maxRequestBytes: 65536,
              maxResponseBytes: 65536,
              maxHeaderBytes: 16384,
              maxConcurrent: 1,
              timeoutMs: 20000,
              maxFrameBytes: 131072,
            ),
          ),
        );
        await visibleTap(find.text('Configure endpoint and credentials'));
        await visibleTap(find.text('Done'));
        await until(
          t,
          () => find.textContaining('127.0.0.1').evaluate().isNotEmpty,
        );
        final model = find.byWidgetPredicate(
          (w) => w is TextField && w.decoration?.labelText == 'Model name',
        );
        await until(t, () {
          final buttons = find.widgetWithText(FilledButton, 'Rewrite text');
          return buttons.evaluate().length == 1 &&
              t.widget<FilledButton>(buttons).onPressed != null &&
              find.text('Done').evaluate().isEmpty;
        });
        await t.enterText(model, 'fixture-only');
        await visibleTap(find.text('Rewrite text'));
        await t.pump(const Duration(milliseconds: 350));
        expect(
          find.textContaining('Send the selected titles'),
          findsOneWidget,
          reason: t
              .widgetList<SelectableText>(find.byType(SelectableText))
              .map((v) => v.data)
              .join(' / '),
        );
        await visibleTap(find.text('Cancel'));
        expect(posts, 0);
        await visibleTap(find.text('Rewrite text'));
        await visibleTap(find.byKey(const ValueKey('codex-confirm')));
        await until(t, () => find.text(answer).evaluate().isNotEmpty);
        expect(find.text('Review in original draft'), findsNothing);
        finish.complete();
        await until(
          t,
          () => find.text('Review in original draft').evaluate().isNotEmpty,
        );
        expect((await native(t, desk.load())).single.description, body);
        await visibleTap(find.text('Review in original draft'));
        await until(t, () => find.byType(NewIdeaDialog).evaluate().isNotEmpty);
        final field = find.byKey(const ValueKey('idea-description'));
        expect(t.widget<TextField>(field).controller!.text, answer);
        expect((await native(t, desk.load())).single.description, body);
        await visibleTap(find.byKey(const ValueKey('idea-save')));
        await until(t, () => find.byType(NewIdeaDialog).evaluate().isEmpty);
        expect((await native(t, desk.load())).single.description, answer);
        expect(posts, 1);
        expect(
          (sent.single as Map)['selected_cards'].single['id'],
          'itinerary',
        );
        expect((await native(t, desk.ioStatus())).key, isNull);
        await visibleTap(find.byKey(const ValueKey('plugin-settings-open')));
        await visibleTap(find.text('Codex interaction card'));
        await visibleTap(find.byKey(const ValueKey('codex-add-card')));
        await visibleTap(find.text(title).last);
        await t.enterText(model, 'fixture-only');
        await visibleTap(find.text('Break into tasks'));
        await visibleTap(find.byKey(const ValueKey('codex-confirm')));
        await visibleTap(find.text('Review in new draft'));
        await until(t, () => find.byType(NewIdeaDialog).evaluate().isNotEmpty);
        expect((await native(t, desk.load())).length, 1);
        await t.enterText(
          find.byKey(const ValueKey('idea-title')),
          checklistTitle,
        );
        await visibleTap(find.byKey(const ValueKey('idea-save')));
        await until(t, () => find.byType(NewIdeaDialog).evaluate().isEmpty);
        expect(
          (await native(
            t,
            desk.load(),
          )).singleWhere((i) => i.title == checklistTitle).todos,
          steps.split('\n'),
        );
        expect(posts, 2);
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
}
