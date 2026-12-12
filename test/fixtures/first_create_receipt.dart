import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:morrow_studio/main.dart';
import 'package:morrow_studio/plugins/editor_draft.dart';
import 'package:morrow_studio/plugins/editor_draft_codec.dart';
import 'package:morrow_studio/plugins/editor_draft_owner.dart';
import 'package:morrow_studio/plugins/editor_commit_proof.dart';
import 'package:morrow_studio/plugins/studio_storage.dart';
import 'package:morrow_studio/plugins/workbench_native.dart';

import '../editor_draft_resume_process_test.dart' show assertRaw;
import '../editor_draft_review_process_test.dart' as fixture;
import 'editor_workbench.dart';

const _attachment = [31, 4, 255, 7];

Map<String, Object?> _identity(
  EditorDraftRecord record,
  EditorDraftCommitEvidence proof,
) {
  final request = record.request;
  expect(record.currentActive, isTrue);
  expect(request.sourceKind, EditorDraftSourceKind.newCard);
  expect(request.sourceRevision, BigInt.zero);
  expect(request.commitOperation, isNotEmpty);
  expect(proof.id, request.cardId);
  expect(proof.digest, hasLength(32));
  expect(proof.operation, request.commitOperation);
  expect(proof.sourceRevision, BigInt.zero);
  expect(proof.committedRevision, BigInt.one);
  expect(record.assets, hasLength(1));
  return {
    'card_id': request.cardId,
    'draft_id': request.draftId,
    'operation': proof.operation,
    'commit_digest': proof.digest,
    'source_revision': proof.sourceRevision.toString(),
    'business_revision': proof.committedRevision.toString(),
    'request_base64': base64Encode(EditorDraftCodec.encodeWrite(request)),
  };
}

Future<void> _save(
  Directory root,
  String phase,
  Map<String, Object?> fields,
) async {
  final f = File('${root.path}/$phase.json');
  await f.create(exclusive: true);
  await f.writeAsString(
    jsonEncode({'pid': pid, 'phase': phase, 'complete': true, ...fields}),
    flush: true,
  );
}

// The formal save has actually committed and returned, but its caller did
// not observe the reply. Both product close paths have already refused.
Future<void> loseFirstCreateClient(
  WidgetTester t,
  Directory root,
  RustWorkbench host,
  EditorDraftOwner owner,
  EditorDraftCommitEvidence proof,
  int saves,
) async {
  final record = (await fixture.native(
    t,
    host.editorDrafts.read(owner.session.cardId, owner.session.draftId),
  ))!;
  final identity = _identity(record, proof);
  expect(
    EditorDraftCodec.encodeWrite(record.request),
    orderedEquals(
      EditorDraftCodec.encodeWrite(owner.commit!.frozenParent!.request),
    ),
  );
  expect(owner.session.dirty, isTrue);
  expect(owner.commit!.finished, isFalse);
  expect(
    owner.session.current.values.description.text,
    startsWith('S2 during original S1'),
  );
  expect(record.request.values.description.text, startsWith('S1 body'));
  expect(saves, 1);
  await t.pumpWidget(const SizedBox());
  final fault = await fixture.native(t, disconnectEditorTransport(host));
  await t.runAsync(() async {
    expect(await File('${root.path}/selected.bin').exists(), isFalse);
    await _save(root, 'first-lost', {
      'identity': identity,
      'business_submissions': saves,
      'prepare_close_refused': true,
      'product_close_refused': true,
      'dirty_successor_claimed_durable': false,
      'fault': fault,
      'original_transport_exit': 0,
      'selected_path_deleted': true,
    });
  });
}

// Each restart enters through the real workbench menu. No card, operation,
// draft ID or diagnostic from the previous client is an input to discovery.
Future<void> discoverFirstCreate(
  WidgetTester t,
  Directory root,
  Directory store,
  String phase,
) async {
  late RustWorkbench host;
  late RustStudioStorage storage;
  await t.runAsync(() async {
    expect(await store.exists(), isTrue);
    host = await openEditorWorkbench(
      executable: fixture.hostPath!,
      package: fixture.packagePath!,
      directory: store,
    );
    storage = await RustStudioStorage.open(host);
  });
  await t.pumpWidget(
    MorrowApp(
      storage: storage,
      workbench: host,
      initialLocale: const Locale('en'),
      libraryDirectory: store.path,
    ),
  );
  await fixture.tapVisible(t, 'editor-recovery-open');
  await fixture.tapVisible(t, 'editor-recovery-menu-drafts');
  final rows = find.byWidgetPredicate(
    (w) =>
        w is ListTile &&
        w.key is ValueKey<String> &&
        (w.key as ValueKey<String>).value.startsWith('draft-journal-'),
  );
  await fixture.waitFor(t, () => rows.hitTestable().evaluate().isNotEmpty);
  expect(rows, findsOneWidget);
  await t.tap(rows);
  await t.pump();
  await fixture.waitFor(
    t,
    () => find.byType(NewIdeaDialog).evaluate().isNotEmpty,
  );
  await t.pump(const Duration(milliseconds: 300));
  final dialog = t.widget<NewIdeaDialog>(find.byType(NewIdeaDialog));
  final review = dialog.savedDraft!;
  final identity = _identity(review.record, review.commit!);
  expect(dialog.canResumeSavedDraft, isFalse);
  final saveControls = find
      .byKey(const ValueKey('idea-save'))
      .evaluate()
      .length;
  expect(saveControls, 0);
  expect(find.byKey(const ValueKey('idea-resume-live-draft')), findsNothing);
  assertRaw(t, review.record.request.values);
  for (final key in [
    'idea-title',
    'idea-description',
    'experiment-hypothesis',
    'experiment-conclusion',
  ]) {
    expect(t.widget<TextField>(find.byKey(ValueKey(key))).readOnly, isTrue);
  }
  final activeSessions = host.editorDraftWorkspace.sessions.length;
  expect(activeSessions, 0);
  final recoveries = await fixture.native(t, host.inspectEditorRecoveries());
  expect(recoveries, isEmpty);
  final current = await fixture.native(
    t,
    host.versionedContent.read(review.record.request.cardId),
  );
  expect(current.revision, BigInt.one);
  final location = review.views.single.attachment.source.location;
  late int originalPid;
  late String attachmentSha;
  await t.runAsync(() async {
    expect(await File('${root.path}/selected.bin').exists(), isFalse);
    final bytes = await File(location).readAsBytes();
    expect(bytes, orderedEquals(_attachment));
    attachmentSha = sha256.convert(bytes).toString();
    // Only now compare what the original client observed.
    final prior = jsonDecode(
      await File('${root.path}/first-lost.json').readAsString(),
    ) as Map;
    expect(prior['complete'], isTrue);
    originalPid = prior['pid'] as int;
    expect(originalPid, isNot(pid));
    expect(identity, equals(prior['identity']));
  });
  await t.pumpWidget(const SizedBox());
  await fixture.native(t, closeEditorWorkbench(host));
  await t.runAsync(
    () => _save(root, phase, {
      'identity': identity,
      'previous_pid': originalPid,
      // A stable revision alone cannot exclude a silent idempotent request.
      'save_controls': saveControls,
      'active_sessions': activeSessions,
      'observed_revision': current.revision.toString(),
      'discovery': 'workbench_menu_before_diagnostics',
      'resume_offered': dialog.canResumeSavedDraft,
      'v2_recovery_count': recoveries.length,
      'attachment_sha256': attachmentSha,
    }),
  );
}
