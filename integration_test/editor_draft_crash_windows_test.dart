// Two native Windows clients share only a new managed library and receipts.
// The controller retains the actual processes and supplies the termination
// evidence. A seed receipt alone never certifies an unexpected exit.
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:morrow_i18n/morrow_i18n.dart';
import 'package:morrow_studio/main.dart' show MorrowApp, NewIdeaDialog;
import 'package:morrow_studio/main_rust.dart' as desktop;
import 'package:morrow_studio/plugins/editor_draft.dart';
import 'package:morrow_studio/plugins/editor_draft_codec.dart';
import 'package:morrow_studio/plugins/session_coordinator.dart';
import 'package:morrow_studio/plugins/workbench_channel_supervised.dart';
import 'package:morrow_studio/plugins/workbench_native.dart';
import 'package:morrow_studio/plugins/workbench_owner_management.dart';
import 'package:morrow_studio/plugins/workbench_recovery.dart';
import 'package:window_manager/window_manager.dart';

import 'editor_reply_crash_scenario.dart';
import 'live_ui_helpers.dart' show tapVisible, waitForUi;

Finder _key(String name) => find.byKey(ValueKey(name));
String _hash(String text) => sha256.convert(utf8.encode(text)).toString();
String _requestHash(EditorDraftRecord record) =>
    sha256.convert(EditorDraftCodec.encodeWrite(record.request)).toString();

void _requireType(String path, FileSystemEntityType type) {
  if (FileSystemEntity.typeSync(path, followLinks: false) != type) {
    throw StateError('Unexpected crash fixture path: $path');
  }
}

void _publish(File receipt, Map<String, Object?> result) {
  final temporary = File('${receipt.path}.tmp');
  temporary.createSync(exclusive: true);
  temporary.writeAsStringSync(jsonEncode(result), flush: true);
  _requireType(receipt.path, FileSystemEntityType.notFound);
  temporary.renameSync(receipt.path);
}

Future<WorkbenchOwnerPreview> _recoverOwner(
  WidgetTester tester,
  Directory library,
  Map<String, dynamic> seed,
) async {
  // Independently bind the read-only preview to the exact first supervisor.
  // Only the workbench's own on-screen confirmation may authorize recovery.
  final bundle = File(Platform.resolvedExecutable).parent.path;
  final manager = WorkbenchOwnerManager(
    supervisor: '$bundle/morrow-workbench-supervisor.exe',
    host: '$bundle/morrow-workbench-host.exe',
    package: '$bundle/plugins/workbench.morrowplugin',
    directory: library,
  );
  final preview = await manager.preview();
  expect(preview.eligible, isTrue, reason: preview.reason);
  expect(preview.reason, 'eligible_resource_only');
  expect(preview.record['business_outcome'], 'Unknown');
  for (final key in ownerIdentityFields) {
    expect(preview.record[key], seed['owner'][key], reason: key);
  }
  await waitForUi(
    tester,
    () =>
        find.byType(WorkbenchRecovery).evaluate().length == 1 &&
        tester
                .widget<WorkbenchRecovery>(find.byType(WorkbenchRecovery))
                .session
                ?.transportExitCode !=
            null,
    reason: 'retained library owner and ended startup transport',
  );
  expect(find.byType(MorrowApp), findsNothing);
  final session = tester
      .widget<WorkbenchRecovery>(find.byType(WorkbenchRecovery))
      .session!;
  expect(session.owner, isNotNull);
  // Preview on the initial failure screen. The same screen and approved
  // resource identity must survive the close deadline without a second tap.
  final initial = tester.element(find.byType(WorkbenchRecovery));
  final phaseBefore = session.phase;
  await tapVisible(tester, _key('preview-owner-recovery'));
  final recover = _key('recover-owner');
  await waitForUi(
    tester,
    () =>
        recover.evaluate().length == 1 &&
        tester.widget<OutlinedButton>(recover).onPressed != null,
    reason: 'resource preview authorizes explicit owner recovery',
  );
  await waitForUi(
    tester,
    () =>
        session.phase == SessionPhase.closingUnconfirmed &&
        session.closeError != null &&
        find.byType(WorkbenchRecovery).evaluate().length == 1 &&
        identical(
          tester
              .widget<WorkbenchRecovery>(find.byType(WorkbenchRecovery))
              .failure,
          session.closeError,
        ),
    reason: 'retained owner reported by the close coordinator',
  );
  expect(tester.element(find.byType(WorkbenchRecovery)), same(initial));
  expect(tester.widget<OutlinedButton>(recover).onPressed, isNotNull);
  debugPrint(
    'Recovery preview retained: ${phaseBefore.name} -> ${session.phase.name}',
  );
  await tapVisible(tester, recover);
  final confirm = _key('confirm-owner-recovery');
  final check = find.descendant(
    of: find.byType(AlertDialog),
    matching: find.byType(CheckboxListTile),
  );
  await waitForUi(
    tester,
    () => check.evaluate().length == 1,
    reason: 'explicit resource recovery consent',
  );
  expect(tester.widget<CheckboxListTile>(check).value, false);
  expect(tester.widget<FilledButton>(confirm).onPressed, isNull);
  await tapVisible(tester, check);
  expect(tester.widget<CheckboxListTile>(check).value, true);
  expect(tester.widget<FilledButton>(confirm).onPressed, isNotNull);
  await tapVisible(tester, confirm);
  await waitForUi(
    tester,
    () =>
        session.owner == null &&
        _key('recover-owner').evaluate().isEmpty &&
        tester.widget<FilledButton>(_key('retry-workbench')).onPressed != null,
    reason: 'resource-only recovery confirmed by the workbench',
  );
  final accepted = await manager.preview();
  expect(accepted.confirmedRecovery?.hasOriginalResourceProof, isTrue);
  expect(
    accepted.value['recovery_original_digest'],
    preview.value['original_digest'],
  );
  for (final key in ownerIdentityFields) {
    expect(accepted.record[key], preview.record[key], reason: key);
  }
  await tapVisible(tester, _key('retry-workbench'));
  return accepted;
}

Future<EditorDraftRecord> _autosave(
  WidgetTester tester,
  String title,
  String body,
) async {
  await tapVisible(
    tester,
    find.text(L10n.forLocale(const Locale('en')).mainNewIdea),
  );
  final dialog = find.byType(NewIdeaDialog);
  await waitForUi(
    tester,
    () => dialog.evaluate().length == 1,
    reason: 'new card editor',
  );
  final owner = tester.widget<NewIdeaDialog>(dialog).draftOwner!;
  final session = owner.session;
  expect(session.sourceKind, EditorDraftSourceKind.newCard);
  // Let the initial empty journal finish before typing. Neither write is
  // requested by the fixture, and the empty journal cannot satisfy the test.
  await waitForUi(
    tester,
    () => session.confirmed != null && !session.saving && !session.dirty,
    reason: 'initial blank journal',
  );
  final empty = session.confirmed!;
  expect(empty.request.values.description.text, isEmpty);
  await tester.enterText(_key('idea-title'), title);
  await tester.enterText(_key('idea-description'), body);
  await waitForUi(
    tester,
    () {
      final latest = session.confirmed;
      return latest != null &&
          latest.generation > empty.generation &&
          latest.request.values.title.text == title &&
          latest.request.values.description.text == body &&
          !session.dirty &&
          !session.saving &&
          !session.unknown &&
          session.pendingRequest == null;
    },
    timeout: const Duration(seconds: 45),
    reason: 'latest editing snapshot confirmed by automatic journal save',
  );
  expect(owner.commit, isNull);
  expect(session.lastFailure, isNull);
  expect(session.confirmed!.request.operation, isNot(empty.request.operation));
  return session.confirmed!;
}

Future<EditorDraftRecord> _openReview(
  WidgetTester tester,
  Map<String, dynamic> seed,
) async {
  for (final id in [
    'editor-recovery-open',
    'editor-recovery-menu-drafts',
    'draft-journal-${seed['draft_id']}',
  ]) {
    final target = _key(id);
    await waitForUi(
      tester,
      () => target.evaluate().length == 1,
      reason: 'original draft review control $id',
    );
    await tapVisible(tester, target);
  }
  final dialog = find.byType(NewIdeaDialog);
  await waitForUi(
    tester,
    () => dialog.evaluate().length == 1,
    reason: 'read-only review of the original draft',
  );
  final view = tester.widget<NewIdeaDialog>(dialog);
  expect(view.draftOwner, isNull);
  expect(view.savedDraft!.commit, isNull);
  expect(_key('idea-save'), findsNothing);
  expect(_key('idea-resume-live-draft'), findsOneWidget);
  return view.savedDraft!.record;
}

Future<Map<String, Object?>> _autosaveProof(
  WidgetTester tester,
  RustWorkbench host,
  String title,
  String body,
  Map<String, dynamic>? seed,
) async {
  final first = seed == null;
  final record = seed == null
      ? await _autosave(tester, title, body)
      : await _openReview(tester, seed);
  final request = record.request;
  expect(request.sourceKind, EditorDraftSourceKind.newCard);
  expect(request.sourceRevision, BigInt.zero);
  expect(request.values.title.text, title);
  expect(request.values.description.text, body);
  expect(request.operation, isNotEmpty);
  expect(record.currentActive && record.active, isTrue);
  expect(record.currentGeneration, record.generation);
  final row = (await host.editorDrafts.list()).single;
  expect(row.active, isTrue);
  expect(row.cardId, request.cardId);
  expect(row.draftId, request.draftId);
  expect(row.generation, record.generation);
  final durable = (await host.editorDrafts.read(row.cardId, row.draftId))!;
  expect(durable.generation, row.generation);
  expect(durable.currentActive, true);
  expect(_requestHash(durable), _requestHash(record));
  expect(
    (await host.loadWorkspaceContent()).any((card) => card.id == row.cardId),
    false,
  );

  await tester.ensureVisible(_key('idea-description'));
  await waitForUi(
    tester,
    () => _key('idea-description').hitTestable().evaluate().length == 1,
    reason: 'original editor text field visible',
  );
  final field = tester.widget<TextField>(_key('idea-description'));
  final shown = field.controller!.text;
  expect(field.readOnly, !first);
  expect(shown, body);
  expect(tester.widget<TextField>(_key('idea-title')).controller!.text, title);
  final proof = {
    'body_sha256': _hash(shown),
    'card_id': row.cardId,
    'draft_id': row.draftId,
    'generation': row.generation.toString(),
    'save_operation': request.operation,
    'request_sha256': _requestHash(record),
  };
  if (seed != null) {
    for (final entry in proof.entries) {
      expect(entry.value, seed[entry.key], reason: entry.key);
    }
  }
  if (first) {
    final live = tester
        .widget<NewIdeaDialog>(find.byType(NewIdeaDialog))
        .draftOwner!;
    expect(live.commit, isNull);
    expect(live.session.confirmed, same(record));
    expect(
      live.session.dirty || live.session.saving || live.session.unknown,
      false,
    );
  }
  return proof;
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  final phase = Platform.environment['MORROW_CRASH_PHASE'];
  final scenario = Platform.environment['MORROW_CRASH_CASE'] ?? 'autosave';
  final committed = scenario == 'committed';
  final nonce = Platform.environment['MORROW_CRASH_NONCE'];
  final path = Platform.environment['MORROW_CRASH_ROOT'];
  if ((!committed && scenario != 'autosave') ||
      !Platform.isWindows ||
      Platform.resolvedExecutable.toLowerCase().contains('flutter_tester') ||
      (phase != 'seed' && phase != 'recover') ||
      nonce == null ||
      !RegExp(r'^[a-f0-9]{32}$').hasMatch(nonce) ||
      path == null ||
      !Directory(path).isAbsolute) {
    throw StateError(
      'Native Windows crash qualification requires an isolated fixture',
    );
  }
  final first = phase == 'seed';
  testWidgets(
    'managed Windows $scenario across forced UI termination ($phase)',
    (tester) async {
      final title = 'C3 $nonce';
      final body = committed
          ? 'C3 V2 😀  \nWindows  $nonce\n最后一行'
          : '  C3 草稿 😀\nWindows autosave $nonce\n最后一行  ';
      final library = Directory('$path${Platform.pathSeparator}library');
      final receipt = File('$path/$phase.json');
      final original = File('$path/seed.json');
      for (var dir = Directory(path); ; dir = dir.parent) {
        _requireType(dir.path, FileSystemEntityType.directory);
        if (dir.path == dir.parent.path) break;
      }
      _requireType(receipt.path, FileSystemEntityType.notFound);
      _requireType('${receipt.path}.tmp', FileSystemEntityType.notFound);
      _requireType(
        library.path,
        first ? FileSystemEntityType.notFound : FileSystemEntityType.directory,
      );
      Map<String, dynamic>? seed;
      if (!first) {
        _requireType(original.path, FileSystemEntityType.file);
        seed = jsonDecode(original.readAsStringSync()) as Map<String, dynamic>;
        expect(seed['phase'], 'seed');
        expect(seed['scenario'], scenario);
        expect(seed['nonce'], nonce);
        expect(seed['verified'], true);
        expect(seed['visible'], true);
        expect(seed['pid'], isNot(pid));
        expect(seed['body_sha256'], _hash(body));
        expect(seed['executable'], Platform.resolvedExecutable);
        expect(seed['library'], library.path);
      }

      await desktop
          .main([
            '--data-directory=${library.path}',
            '--managed-library',
            '--locale=en',
          ])
          .timeout(const Duration(seconds: 60));
      await windowManager.setTitle('Morrow draft crash $phase $nonce');
      await windowManager.setSize(const Size(1280, 900));
      await windowManager.show();
      final recovered = seed == null
          ? null
          : await _recoverOwner(tester, library, seed);
      final app = find.byType(MorrowApp);
      await waitForUi(
        tester,
        () => app.evaluate().length == 1,
        reason: 'managed workbench opened',
        timeout: const Duration(seconds: 45),
      );
      final workspace = tester.widget<MorrowApp>(app);
      expect(workspace.libraryDirectory, library.path);
      final host = workspace.workbench! as RustWorkbench;
      final channel = host.channel as SupervisedWorkbenchChannel;
      expect(host.writable, isTrue);
      final proof = committed
          ? await runEditorReplyCrash(tester, host, nonce, title, body, seed)
          : await _autosaveProof(tester, host, title, body, seed);
      expect(proof['body_sha256'], _hash(body));
      final visible = await windowManager.isVisible();
      expect(visible, isTrue);
      final status = channel.supervision.value!;
      expect(status.phase, 'Running');
      expect(status.ownerPhase, 'Active');
      final owner = status.record;
      expect(owner['supervisor_pid'], host.process.pid);
      expect(owner['generation'], first ? 1 : 2);
      if (seed != null) {
        expect(owner['profile'], seed['owner']['profile']);
        expect(owner['incarnation'], isNot(seed['owner']['incarnation']));
        expect(owner['recovery_history_head'], isNotEmpty);
        expect(
          owner['recovery_history_head'],
          recovered!.value['history_head'],
        );
      }
      final result = <String, Object?>{
        ...proof,
        'scenario': scenario,
        'phase': phase,
        'nonce': nonce,
        'pid': pid,
        'executable': Platform.resolvedExecutable,
        'library': library.path,
        'visible': visible,
        'verified': true,
        'owner': {for (final key in ownerIdentityFields) key: owner[key]},
        'supervisor_pid': owner['supervisor_pid'],
        'supervisor_creation_filetime': owner['supervisor_creation_filetime'],
        'host_pid': owner['child_pid'],
        'host_creation_filetime': owner['child_creation_filetime'],
        'input': 'framework_injection',
        'resource_recovery_confirmed': recovered != null,
        if (recovered != null) ...{
          'recovery_original_digest':
              recovered.value['recovery_original_digest'],
          'recovery_history_head': recovered.value['history_head'],
          'original_business_outcome': recovered.record['business_outcome'],
        },
      };
      if (first) {
        _publish(receipt, result);
        // Leave the live editor mounted. The controller must terminate this
        // client; there is no graceful flush or fallback completion path.
        await Future<void>.delayed(const Duration(minutes: 2));
        fail('The external controller did not interrupt this test UI');
      }
      // Recovery verifies the original record before an orderly shutdown.
      await tester.pumpWidget(const SizedBox.shrink());
      await host.close().timeout(const Duration(seconds: 30));
      expect(channel.supervision.value!.released, isTrue);
      expect(await host.process.exitCode, 0);
      _publish(receipt, {...result, 'normal_shutdown': true});
    },
    timeout: const Timeout(Duration(minutes: 5)),
  );
}
