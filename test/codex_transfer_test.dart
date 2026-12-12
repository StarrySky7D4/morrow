import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:morrow_studio/plugins/codex_assist.dart';
import 'package:morrow_studio/plugins/codex_connection.dart';
import 'package:morrow_studio/plugins/codex_connection_dialog.dart';
import 'package:morrow_studio/plugins/codex_session_files.dart';
import 'package:morrow_studio/plugins/io_task_control.dart';

import 'http_task_manager_test.dart'
    show
        FakeEndpoints,
        FakeTasks,
        cleanExit,
        endpoint,
        identity,
        plugin,
        snapshot;
import 'plugin_library_test.dart' show FakeBackend;

void main() {
  final catalog = CodexCatalog(BigInt.one, [plugin(id: codexTransportId)]);
  final connection = endpoint(packageId: codexTransportId);

  testWidgets('thinking opt-in is specific to an Android chat connection', (
    tester,
  ) async {
    final toggle = find.byKey(const ValueKey('codex-disable-thinking'));
    final address = find.byKey(const ValueKey('codex-service-url'));
    Future<void> open({required bool android}) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CodexConnectionDialog(
              key: ValueKey(android),
              connection: const CodexConnection(subscription: false),
              assist: CodexAssist(
                FakeBackend([]),
                FakeEndpoints(),
                FakeTasks(),
                isCurrent: () => true,
                bundlePath: (_) => null,
                androidBundled: android,
              ),
              endpoints: const [],
              credentials: null,
              library: null,
              androidFiles: android ? CodexSessionFiles(null) : null,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    Future<void> setApi(CodexApi api) async {
      await tester.enterText(
        address,
        'http://127.0.0.1:11434/v1/${api.suffix}',
      );
      await tester.pumpAndSettle();
    }

    await open(android: true);
    expect(toggle, findsNothing);
    await setApi(CodexApi.chat);
    expect(tester.widget<SwitchListTile>(toggle).value, isFalse);
    await tester.ensureVisible(toggle);
    await tester.pumpAndSettle();
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(tester.widget<SwitchListTile>(toggle).value, isTrue);
    await setApi(CodexApi.responses);
    expect(toggle, findsNothing);
    await setApi(CodexApi.chat);
    expect(tester.widget<SwitchListTile>(toggle).value, isFalse);
    await open(android: false);
    await setApi(CodexApi.chat);
    expect(toggle, findsNothing);
  });

  for (final (fault, cancelled, stale, expected) in [
    (IoExecutionFault.limits, false, false, CodexTransferFailure.limit),
    (IoExecutionFault.deadline, false, false, CodexTransferFailure.deadline),
    (IoExecutionFault.none, false, false, isA<StateError>()),
    (IoExecutionFault.deadline, true, false, isA<StateError>()),
    (IoExecutionFault.limits, false, true, isA<StateError>()),
  ]) {
    test('unconfirmed $fault, cancelled=$cancelled, stale=$stale', () async {
      final io = FakeTasks();
      io.start = (request) async => io.state = snapshot(
        submission: request.submission,
        storage: IoStoragePhase.reclaimed,
        delivery: IoDeliveryPhase.ready,
        exit: cleanExit,
      );
      io.read = (key) async {
        io.state = snapshot(
          key: key,
          submission: io.state.submission,
          storage: IoStoragePhase.reclaimed,
          delivery: IoDeliveryPhase.consumed,
          exit: cleanExit,
        );
        return IoTaskRead(
          snapshot: stale
              ? snapshot(key: key, submission: identity(9))
              : io.state,
          result: IoTaskResult(
            cancelled: cancelled,
            unknown: true,
            calls: BigInt.one,
            chargedBytes: BigInt.zero,
            executionFault: fault,
            exitCode: 0,
            http: null,
          ),
        );
      };
      await expectLater(
        CodexRequest(io).run(catalog, connection, Uint8List(0), (_) {
          fail('An unknown outcome cannot produce a reply');
        }),
        throwsA(expected),
      );
      expect(io.starts, hasLength(1));
      expect(io.starts.single.timeoutMs, 30000);
      expect(io.reads, hasLength(1));
      expect(io.acknowledgements.single, io.reads.single);
      expect(io.cancels, isEmpty);
    });
  }
}
