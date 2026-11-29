import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show Color;

import 'package:morrow_studio/plugins/workbench_backend.dart' show PluginAction;
import 'package:flutter_test/flutter_test.dart';
import 'package:morrow_studio/main.dart' show Idea;
import 'package:morrow_studio/plugins/codex_assist.dart';
import 'package:morrow_studio/plugins/endpoint_control.dart';
import 'package:morrow_studio/plugins/editor_session.dart';
import 'package:morrow_studio/plugins/workbench_native.dart';
import 'package:morrow_studio/plugins/workbench_channel_supervised.dart';

import 'codex_assist_test.dart' show delta, terminal;
import 'external_plugin_native_test.dart' show removeTestDirectory;

void main() {
  final env = Platform.environment;
  final path = env['MORROW_CODEX_ASSIST_BUNDLE'];
  test(
    'packaged plugins select cards, stream once, stage proposals and reopen the reviewed edit',
    () async {
      final dir = await Directory.systemTemp.createTemp(
        'morrow-external-codex-card-',
      );
      var passed = false;
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      RustWorkbench? owner;
      String answer = 'Replacement 😀', mode = 'ok';
      var calls = 0;
      List<String> expectedIds = [];
      List<String> captured = [];
      Completer<void>? finish;
      final incoming = server.listen((r) async {
        calls++;
        final data = jsonDecode(await utf8.decoder.bind(r).join());
        expect(r.method, 'POST');
        expect(r.uri.path, '/v1/responses');
        expect(data['model'], 'local-fixture');
        expect(data['store'], false);
        expect(data['stream'], true);
        expect(r.headers.value('authorization'), 'Bearer test-card-only');
        final context = jsonDecode(data['input'] as String);
        captured = [
          for (final c in context['selected_cards']) c['id'] as String,
        ];
        expect(captured, expectedIds);
        r.response.headers.contentType = ContentType(
          'text',
          'event-stream',
          charset: 'utf-8',
        );
        r.response.bufferOutput = false;
        try {
          r.response.write(delta(answer));
          await r.response.flush();
          if (finish != null) {
            await finish!.future.timeout(const Duration(seconds: 12));
          }
          if (mode == 'ok') r.response.write(terminal(answer));
          await r.response.close();
        } on IOException {
          /* A cancelled local request may already have closed its socket. */
        }
      });
      Future<RustWorkbench> open() => RustWorkbench.open(
        executable: env['MORROW_WORKBENCH_HOST']!,
        supervisorExecutable: env['MORROW_WORKBENCH_SUPERVISOR']!,
        package: env['MORROW_WORKBENCH_PACKAGE']!,
        directory: dir,
        managed: true,
      );
      Future<void> close(RustWorkbench desk) async {
        final session = desk.channel as SupervisedWorkbenchChannel;
        await desk.close();
        expect(await desk.process.exitCode, 0);
        final status = session.supervision.value!;
        expect(status.released, isTrue);
        expect(status.record['child_exit_code'], 0);
      }

      try {
        final desk = owner = await open();
        final svc = CodexAssist(
          desk,
          desk,
          desk,
          isCurrent: () => true,
          bundlePath: (name) => '$path/$name.morrowplugin',
        );
        final previous = env['MORROW_PREVIOUS_CODEX_PACKAGE'];
        if (previous != null) {
          final before = await svc.catalog();
          final old = (await desk.inspectPlugin(previous)).entries.single;
          expect(old.id, codexPluginId);
          expect(old.version, isIn(['0.1.0', '0.2.0', '0.3.0']));
          await desk.importPlugin(previous, old.digest, before.revision);
          expect((await svc.catalog()).cardReady, isFalse);
        }
        final state = await svc.enableBundled();
        expect(state.find(codexPluginId)!.version, '0.4.0');
        await svc.requireBundled(state);
        expect(state.ready, isTrue);
        expect(
          (await svc.card(
            state,
            true,
          )).nodes.where((n) => codexActions.contains(n.action)).length,
          4,
        );
        final (bounded, shortened) = CodexAssist.contextBytes(
          'codex.assist.rewrite',
          'local-fixture',
          '',
          [
            CodexCardSource(
              'large',
              '标题',
              '😀' * 70000,
              '实验',
              '待验证',
              BigInt.one,
              [],
            ),
          ],
        );
        expect(shortened, isTrue);
        final largeRequest = await svc.invoke(
          state,
          'codex.assist.rewrite',
          bounded,
        );
        final largeInput = jsonDecode(
          jsonDecode(utf8.decode(largeRequest))['input'] as String,
        );
        expect(
          largeInput['selected_cards'].single['body'],
          jsonDecode(utf8.decode(bounded))['cards'].single['body'],
        );
        final p = state.find(codexTransportId)!;
        final cred = await desk.saveCredential(
          reference: Uint8List(0),
          expectedRevision: BigInt.zero,
          headerName: 'Authorization',
          headerValue: 'Bearer test-card-only',
          lifetimeDays: 2,
        );
        final endpoint = await desk.saveEndpoint(
          reference: Uint8List(0),
          expectedRevision: BigInt.zero,
          registryRevision: state.revision,
          lifetimeDays: 1,
          policy: EndpointPolicy(
            packageId: p.id,
            packageDigest: p.digest,
            origin: 'http://127.0.0.1:${server.port}',
            profile: 2,
            methods: ['POST'],
            credentialReference: cred.reference,
            rootCertificate: Uint8List(0),
            maxRequestBytes: 65536,
            maxResponseBytes: 65536,
            maxHeaderBytes: 16384,
            maxConcurrent: 1,
            timeoutMs: 12000,
            maxFrameBytes: 131072,
          ),
        );
        expect((await svc.choices(state)).single.reference, endpoint.reference);
        for (final (id, title, body) in [
          ('selected-a', 'First', 'Original A'),
          ('selected-b', 'Second', 'Original B'),
          ('private-c', 'Private', 'Unselected private body'),
        ]) {
          await desk.apply(
            PluginAction.create,
            Idea(
              title,
              body,
              '灵感',
              Idea.icons.first,
              const Color(0xff445566),
              id: id,
            ),
          );
        }
        final cards = (await desk.load())..sort((a, b) => a.id.compareTo(b.id));
        expect(cards.length, greaterThan(1));
        final baseline = cards.singleWhere((c) => c.id == 'selected-a');
        CodexCardSource source(Idea i) => CodexCardSource(
          i.id,
          i.title,
          i.description,
          i.category,
          i.stage,
          i.contentRevision,
          [],
        );
        Future<CodexProposal> obtain(
          String action,
          List<Idea> chosen, {
          bool checkProgress = false,
          bool cancel = false,
        }) async {
          final selected = chosen.map(source).toList();
          expectedIds = chosen.map((i) => i.id).toList();
          final input = CodexAssist.contextBytes(
            action,
            'local-fixture',
            '',
            selected,
          ).$1;
          final body = await svc.invoke(state, action, input);
          final run = CodexRequest(desk);
          var midstream = false;
          if (checkProgress) finish = Completer<void>();
          try {
            final raw = await run.run(state, endpoint, body, (progress) {
              if (progress == answer &&
                  finish != null &&
                  !finish!.isCompleted) {
                midstream = true;
                if (cancel) {
                  unawaited(
                    run.cancel().whenComplete(() => finish!.complete()),
                  );
                } else {
                  finish!.complete();
                }
              }
            });
            if (checkProgress) expect(midstream, isTrue);
            return await svc.proposal(state, action, raw);
          } finally {
            if (finish != null && !finish!.isCompleted) finish!.complete();
            finish = null;
          }
        }

        final rewrite = await obtain('codex.assist.rewrite', [
          baseline,
        ], checkProgress: true);
        expect(rewrite.body, answer);
        answer = 'Step one\nStep two';
        expect((await obtain('codex.assist.breakdown', [baseline])).todos, [
          'Step one',
          'Step two',
        ]);
        answer = 'Summary';
        expect(
          (await obtain(
            'codex.assist.summarize',
            cards.where((c) => c.id.startsWith('selected')).toList(),
          )).body,
          answer,
        );
        final untouched = (await desk.load()).singleWhere(
          (i) => i.id == baseline.id,
        );
        expect(untouched.description, baseline.description);
        expect(untouched.contentRevision, baseline.contentRevision);
        answer = 'Incomplete';
        mode = 'broken';
        await expectLater(
          obtain('codex.assist.rewrite', [baseline]),
          throwsA(anything),
        );
        mode = 'ok';
        answer = 'Cancelled';
        await expectLater(
          obtain(
            'codex.assist.rewrite',
            [baseline],
            checkProgress: true,
            cancel: true,
          ),
          throwsA(anything),
        );
        expect(calls, 5);
        expect((await desk.ioStatus()).key, isNull);
        final editor = await desk.openEditor(baseline.id, create: false);
        try {
          final copy = Idea(
            baseline.title,
            rewrite.body!,
            baseline.category,
            baseline.icon,
            baseline.color,
            id: baseline.id,
            stage: baseline.stage,
            hypothesis: baseline.hypothesis,
            conclusion: baseline.conclusion,
            favorite: baseline.favorite,
            todos: baseline.todos,
            completed: baseline.completed,
            attachments: baseline.attachments,
          );
          await editor.save(
            copy,
            EditorFields(
              title: copy.title,
              description: copy.description,
              hypothesis: copy.hypothesis,
              conclusion: copy.conclusion,
              todos: copy.todos.join('\n'),
            ),
          );
        } finally {
          await editor.close();
        }
        await close(desk);
        owner = null;
        final reopened = owner = await open();
        final saved = (await reopened.load()).singleWhere(
          (i) => i.id == baseline.id,
        );
        expect(saved.description, rewrite.body);
        expect(calls, 5);
        await close(reopened);
        owner = null;
        passed = true;
      } finally {
        if (finish != null && !finish!.isCompleted) finish!.complete();
        await owner?.close();
        await incoming.cancel();
        await server.close(force: true);
        if (passed) {
          await removeTestDirectory(dir);
        } else {
          stderr.writeln('Retained failed Codex library: ${dir.path}');
        }
      }
    },
    skip:
        !Platform.isWindows ||
        path == null ||
        env['MORROW_WORKBENCH_HOST'] == null,
    timeout: const Timeout(Duration(minutes: 3)),
  );
}
