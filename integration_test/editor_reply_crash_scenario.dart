// C3 exercises an existing V2 card, not a draft-only save. Suppress the
// business reply below the production adapter, leaving host state intact for
// inspection by another process. Only the controller terminates the first UI.
import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:morrow_i18n/morrow_i18n.dart';
import 'package:morrow_studio/appearance.dart' show StudioDialog;
import 'package:morrow_studio/attachments/attachment.dart';
import 'package:morrow_studio/content/idea_markdown.dart';
import 'package:morrow_studio/editor_recovery_dialog.dart';
import 'package:morrow_studio/main.dart' show Idea, NewIdeaDialog, Studio;
import 'package:morrow_studio/plugins/editor_draft.dart';
import 'package:morrow_studio/plugins/editor_draft_session.dart';
import 'package:morrow_studio/plugins/editor_draft_submission.dart';
import 'package:morrow_studio/plugins/editor_recovery.dart';
import 'package:morrow_studio/plugins/editor_session.dart';
import 'package:morrow_studio/plugins/studio_backend.dart';
import 'package:morrow_studio/plugins/versioned_content.dart';
import 'package:morrow_studio/plugins/versioned_editor.dart';
import 'package:morrow_studio/plugins/versioned_editor_adapter.dart';
import 'package:morrow_studio/plugins/workbench_backend.dart';
import 'package:morrow_studio/plugins/workbench_native.dart';

import 'live_ui_helpers.dart' show tapVisible, waitForUi;

Finder _key(String name) => find.byKey(ValueKey(name));
String _hash(String text) => sha256.convert(utf8.encode(text)).toString();

/// Preserve capabilities checked by the journal, editor and adapter. A real
/// preparation, write or refresh error must never satisfy the injected failure.
final class _WithholdReply
    implements
        VersionedEditorSession,
        VersionedEditorAcknowledgement,
        VersionedEditorCommitObservation,
        EditorDraftPredecessorSource,
        WorkbenchEditorOperationIdentity,
        WorkbenchEditorDraftCaptureIdentity,
        WorkbenchEditorDraftAssetBinding {
  _WithholdReply(this._native);
  final VersionedEditorSession _native;
  final loss = StateError('C3 withheld a completed native V2 save reply');
  int submissions = 0;
  VersionedMutationResult? completed;

  @override
  Future<VersionedMutationResult> save(
    CardEditFields fields,
    EditorFields editor,
  ) async {
    if (++submissions != 1) throw StateError('Duplicate V2 save');
    completed = await _native.save(fields, editor);
    throw loss;
  }

  @override
  String get targetId => _native.targetId;
  @override
  StudioBackend get studio => _native.studio;
  @override
  String get commitOperation =>
      (_native as WorkbenchEditorOperationIdentity).commitOperation;
  @override
  BigInt get sourceRevision =>
      (_native as WorkbenchEditorOperationIdentity).sourceRevision;
  @override
  ({String scope, int events, bool complete}) get draftCapture =>
      (_native as WorkbenchEditorDraftCaptureIdentity).draftCapture;
  @override
  EditorRecovery? get draftPredecessor =>
      (_native as EditorDraftPredecessorSource).draftPredecessor;
  @override
  Future<void> bindDraftAssets(
    EditorDraftRecord record,
    List<IdeaAttachment> selected,
  ) => (_native as WorkbenchEditorDraftAssetBinding).bindDraftAssets(
    record,
    selected,
  );
  @override
  Future<void> recordPaste(PasteInsertion insertion) =>
      _native.recordPaste(insertion);
  @override
  Future<VersionedAsset> stageAttachment(IdeaAttachment attachment) =>
      _native.stageAttachment(attachment);
  @override
  Future<EditorRecovery> observePresented(VersionedCommitReceipt receipt) =>
      (_native as VersionedEditorCommitObservation).observePresented(receipt);
  @override
  Future<void> acknowledgePresented(VersionedCommitReceipt receipt) =>
      (_native as VersionedEditorAcknowledgement).acknowledgePresented(receipt);
  @override
  Future<void> close() => _native.close();
}

EditorDraftSnapshot _initial(Idea card) {
  EditorDraftTextValue raw(String value) => EditorDraftTextValue(
    text: value,
    selectionBase: -1,
    selectionExtent: -1,
    affinity: 1,
    directional: false,
    composingStart: -1,
    composingEnd: -1,
  );
  return EditorDraftSnapshot(
    values: EditorDraftValues(
      title: raw(card.title),
      description: raw(card.description),
      hypothesis: raw(card.hypothesis),
      conclusion: raw(card.conclusion),
      todos: raw(card.todos.join('\n')),
      category: card.category,
      stage: card.stage,
    ),
    assets: const [],
  );
}

Idea _displayedCard(WidgetTester tester, String id) {
  final dynamic studio = tester.state(find.byType(Studio));
  return (studio.ideas as List<Idea>).singleWhere((card) => card.id == id);
}

Future<_WithholdReply> _editOnce(
  WidgetTester tester,
  RustWorkbench host,
  String id,
  String title,
  String body,
  AppLocalizations l,
) async {
  expect(await host.inspectEditorRecoveries(), isEmpty);
  final stage = tester.element(find.byType(Studio));
  final dynamic studio = tester.state(find.byType(Studio));
  // Use the workbench mutation path so the original card also belongs to the
  // active Studio. Upgrade via the actual dialog and keep its reopened view.
  final Idea legacy = await studio.pluginChange(
    PluginAction.create,
    Idea(
      'Before $title',
      'Original body',
      '实验',
      Idea.icons[0],
      const Color(0xff8866aa),
      id: id,
      todos: const ['Preserve this task'],
    ),
  );
  expect(legacy.id, id);
  expect(legacy.versioned, isNull);
  expect(legacy.contentRevision, BigInt.one);
  unawaited(studio.openIdea(legacy) as Future<void>);
  await tapVisible(tester, _key('upgrade-checklist'));
  await tapVisible(tester, _key('confirm-upgrade-checklist'));
  await waitForUi(
    tester,
    () =>
        _displayedCard(tester, id).versioned != null &&
        find.byType(StudioDialog).evaluate().length == 1 &&
        _key('upgrade-checklist').evaluate().isEmpty,
    reason: 'reopened upgraded card',
    timeout: const Duration(seconds: 45),
  );
  final card = _displayedCard(tester, id);
  expect(card.contentRevision, legacy.contentRevision! + BigInt.one);
  expect(card.versioned!.formatVersion, 2);
  expect(card.versioned!.tasks.single.text, 'Preserve this task');
  expect(card.contentOwner, same(host));

  // Retain the production draft owner before Edit acquires its view, so that
  // only the return from the one native session is intercepted.
  final session = _WithholdReply(
    await host.openVersionedEditor(id, expectedRevision: card.contentRevision),
  );
  final adapter = VersionedWorkbenchEditorAdapter(
    session,
    card.versioned!,
    host.workspaceRecord,
    isCurrent: () =>
        stage.mounted && identical((stage.widget as Studio).workbench, host),
    deferRecoveryAcknowledgement: true,
  );
  final owner = await host.createEditorDraftOwner(
    editor: adapter,
    create: false,
    initial: _initial(card),
    attachments: card.attachments,
  );
  expect(host.retainedEditorDraft(id), same(owner));
  await tapVisible(
    tester,
    find.descendant(
      of: find.byType(StudioDialog),
      matching: find.text(l.mainEdit),
    ),
  );
  await waitForUi(
    tester,
    () =>
        find.byType(NewIdeaDialog).evaluate().length == 1 &&
        owner.session.confirmed != null &&
        !owner.session.saving &&
        !owner.session.dirty,
    reason: 'retained V2 editor and durable initial journal',
    timeout: const Duration(seconds: 45),
  );
  final view = tester.widget<NewIdeaDialog>(find.byType(NewIdeaDialog));
  expect(view.draftOwner, same(owner));
  expect(view.draftRuntime, same(host));
  expect(view.editor, same(adapter));
  expect(view.initialIdea!.id, id);
  expect(view.initialIdea!.versioned!.revision, session.sourceRevision);
  expect(owner.commit, isNull);
  expect(session.submissions, 0);
  await tester.enterText(_key('idea-title'), title);
  await tester.enterText(_key('idea-description'), body);
  await tapVisible(tester, _key('idea-save'));
  final error = _key('idea-save-error');
  await waitForUi(
    tester,
    () => error.evaluate().length == 1,
    reason: 'business save outcome unknown',
    timeout: const Duration(seconds: 45),
  );
  await tester.ensureVisible(error);
  await waitForUi(
    tester,
    () => error.hitTestable().evaluate().length == 1,
    reason: 'save error visible on the original editor',
  );
  expect(tester.widget<Text>(error).data, l.mainSaveUnknown);
  final attempt = owner.commit!;
  expect(attempt.failure, same(session.loss));
  expect(attempt.stage, 'business');
  expect(attempt.confirmed, isNull);
  expect(attempt.finished, isFalse);
  expect(attempt.child, isNull);
  expect(
    attempt.frozenParent!.request.commitOperation,
    session.commitOperation,
  );
  expect(attempt.frozenParent!.request.values.description.text, body);
  final saved = session.completed!;
  expect(saved.receipt.id, id);
  expect(saved.receipt.operation, session.commitOperation);
  expect(saved.receipt.revision, session.sourceRevision + BigInt.one);
  expect(saved.receipt.repeated, isFalse);
  expect(saved.current.revision, saved.receipt.revision);
  expect(saved.current.id, id);
  expect(saved.current.title, title);
  expect(saved.current.description, body);
  expect(saved.current.tasks.single.id, card.versioned!.source.tasks.single.id);
  return session;
}

// Verify the immutable captured edit independently of the dismissible slot.
// This must still work after the UI acknowledges and removes that slot.
Future<Map<String, Object?>> _inspect(
  RustWorkbench host,
  EditorRecovery row,
  String title,
  String body,
) async {
  final proof = await host.inspectEditorCommit(
    id: row.id,
    operation: row.operation,
  );
  expect(proof.id, row.id);
  expect(proof.operation, row.operation);
  expect(proof.digest, orderedEquals(row.digest));
  expect(proof.sourceRevision, row.sourceRevision);
  expect(proof.committedRevision, row.sourceRevision + BigInt.one);
  expect(proof.committedRevision, row.currentRevision);
  final current = await host.versionedContent.read(row.id);
  expect(current.id, row.id);
  expect(current.formatVersion, 2);
  expect(current.deleted, isFalse);
  expect(current.revision, proof.committedRevision);
  expect(current.title, title);
  expect(current.description, body);
  expect(current.tasks.single.text, 'Preserve this task');
  return {
    'card_id': proof.id,
    'operation': proof.operation,
    // The evidence digest is already a SHA-256. Encode the bytes directly.
    'digest_sha256': proof.digest
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join(),
    'source_revision': proof.sourceRevision.toString(),
    'committed_revision': proof.committedRevision.toString(),
    'body_sha256': _hash(current.description),
    'task_id': current.tasks.single.id,
  };
}

Future<void> _confirmInWorkbench(
  WidgetTester tester,
  RustWorkbench host,
  EditorRecovery row,
  AppLocalizations l,
) async {
  final id = row.id;
  final dialog = find.byType(EditorRecoveryDialog);
  Finder message(String text) =>
      find.descendant(of: dialog, matching: find.text(text));
  await tapVisible(tester, _key('editor-recovery-open'));
  await tapVisible(tester, _key('editor-recovery-menu-edits'));
  final resolve = _key('editor-recovery-resolve-$id');
  await waitForUi(
    tester,
    () =>
        resolve.evaluate().length == 1 &&
        tester.widget<OutlinedButton>(resolve).onPressed != null,
    reason: 'individual editor recovery ready',
  );
  expect(tester.widget<EditorRecoveryDialog>(dialog).control, same(host));
  expect(message(row.title), findsOneWidget);
  expect(message(l.mainEditorRecoveryCommitted), findsOneWidget);
  expect(message(l.mainEditorRecoveryConfirm), findsOneWidget);
  expect(message(l.mainEditorRecoveryResume), findsNothing);
  expect(_key('editor-recovery-abandon-$id'), findsNothing);
  expect(message(l.mainEditorRecoveryFailed), findsNothing);
  final waiting = (await host.inspectEditorRecoveries()).single;
  expect(waiting.status, EditorRecoveryStatus.committed);
  expect(waiting.id, id);
  expect(waiting.operation, row.operation);
  expect(waiting.digest, orderedEquals(row.digest));
  expect(waiting.sourceRevision, row.sourceRevision);
  expect(waiting.currentRevision, row.currentRevision);

  // Never resume or acknowledge directly. Exercise the committed branch in
  // the real dialog and require a successful reload, not just disappearance.
  await tapVisible(tester, resolve);
  await waitForUi(
    tester,
    () => message(l.mainEditorRecoveryEmpty).evaluate().length == 1,
    reason: 'acknowledged editor recovery reloaded',
    timeout: const Duration(seconds: 45),
  );
  expect(resolve, findsNothing);
  expect(message(l.mainEditorRecoveryFailed), findsNothing);
  await tapVisible(tester, message(l.commonCancel));
  await waitForUi(
    tester,
    () => dialog.evaluate().isEmpty,
    reason: 'editor recovery dismissed',
  );
}

Future<void> _checkCommittedDraft(
  WidgetTester tester,
  RustWorkbench host,
  EditorRecovery row,
  EditorDraftRecord original,
  String body,
  AppLocalizations l,
) async {
  // Acknowledging the business edit must leave the exact parent journal
  // available for review/export. It grants no authority to save it again.
  final draftId = original.request.draftId;
  void checkOriginal(EditorDraftRecord record) {
    expect(record.active && record.currentActive, isTrue);
    expect(record.generation, original.generation);
    expect(record.currentGeneration, original.generation);
    expect(record.requestSha256, orderedEquals(original.requestSha256));
    expect(record.request.cardId, row.id);
    expect(record.request.draftId, draftId);
    expect(record.request.operation, original.request.operation);
    expect(record.request.commitOperation, row.operation);
    expect(record.request.sourceRevision, row.sourceRevision);
    expect(record.request.values.title.text, row.title);
    expect(record.request.values.description.text, body);
    // V2 tasks must not be flattened into the draft's legacy checklist.
    expect(record.request.values.todos.text, isEmpty);
  }

  expect(await host.inspectEditorRecoveries(), isEmpty);
  await tapVisible(tester, _key('editor-recovery-open'));
  await tapVisible(tester, _key('editor-recovery-menu-drafts'));
  await tapVisible(tester, _key('draft-journal-$draftId'));
  final dialog = find.byType(NewIdeaDialog);
  await waitForUi(
    tester,
    () => dialog.evaluate().length == 1,
    reason: 'read-only original journal after business acknowledgement',
  );
  final view = tester.widget<NewIdeaDialog>(dialog);
  expect(view.recoveryRuntime, same(host));
  expect(view.editor, isNull);
  expect(view.draftOwner, isNull);
  final review = view.savedDraft!;
  checkOriginal(review.record);
  final commit = review.commit!;
  expect(commit.id, row.id);
  expect(commit.operation, row.operation);
  expect(commit.digest, orderedEquals(row.digest));
  expect(commit.sourceRevision, row.sourceRevision);
  expect(commit.committedRevision, row.currentRevision);
  final title = tester.widget<TextField>(_key('idea-title'));
  final description = tester.widget<TextField>(_key('idea-description'));
  expect(title.readOnly && description.readOnly, isTrue);
  expect(title.controller!.text, row.title);
  expect(description.controller!.text, body);
  expect(_key('idea-save'), findsNothing);
  expect(_key('idea-resume-live-draft'), findsNothing);
  expect(
    tester.widget<OutlinedButton>(_key('idea-export-draft')).onPressed,
    isNotNull,
  );
  expect(
    tester.widget<TextButton>(_key('idea-retire-saved-draft')).onPressed,
    isNotNull,
  );

  // The host must also refuse direct callers before opening a capture or
  // adopting a successor. The outer test subsequently requires orderly EOF.
  expect(host.editorDraftWorkspace.sessions, isEmpty);
  await expectLater(
    () => host.resumeEditorDraft(review),
    throwsA(
      isA<StateError>().having(
        (error) => error.message,
        'reason',
        'Saved draft business operation is already committed',
      ),
    ),
  );
  expect(host.retainedEditorDraft(row.id), isNull);
  expect(host.editorDraftWorkspace.sessions, isEmpty);
  await tapVisible(
    tester,
    find.descendant(of: dialog, matching: find.text(l.mainNotNow)),
  );
  await waitForUi(
    tester,
    () => dialog.evaluate().isEmpty,
    reason: 'original journal dismissed',
  );
  final remaining = (await host.editorDrafts.list()).single;
  expect(remaining.cardId, row.id);
  expect(remaining.draftId, draftId);
  expect(remaining.generation, original.generation);
  checkOriginal((await host.editorDrafts.read(row.id, draftId))!);
}

Future<void> _checkPresented(
  WidgetTester tester,
  EditorRecovery row,
  String body,
  String taskId,
  AppLocalizations l,
) async {
  final card = _displayedCard(tester, row.id);
  expect(card.contentRevision, row.currentRevision);
  expect(card.versioned!.revision, row.currentRevision);
  expect(card.versioned!.source.tasks.single.id, taskId);
  expect(card.versioned!.tasks.single.text, 'Preserve this task');
  expect(card.title, row.title);
  expect(card.description, body);
  final dynamic studio = tester.state(find.byType(Studio));
  final details = studio.openIdea(card) as Future<void>;
  final dialog = find.byType(StudioDialog);
  final rendered = find.descendant(
    of: dialog,
    matching: find.byType(IdeaMarkdown),
  );
  await waitForUi(
    tester,
    () => rendered.evaluate().length == 1,
    reason: 'acknowledged card presented in the workbench',
  );
  expect(tester.widget<StudioDialog>(dialog).title, row.title);
  expect(tester.widget<IdeaMarkdown>(rendered).data, body);
  await tapVisible(
    tester,
    find.descendant(of: dialog, matching: find.text(l.mainDone)),
  );
  await details.timeout(const Duration(seconds: 15));
  await waitForUi(
    tester,
    () => dialog.evaluate().isEmpty,
    reason: 'details dismissed',
  );
}

Future<Map<String, Object?>> runEditorReplyCrash(
  WidgetTester tester,
  RustWorkbench host,
  String nonce,
  String title,
  String body,
  Map<String, dynamic>? seed,
) async {
  final studio = find.byType(Studio);
  await waitForUi(
    tester,
    () => studio.evaluate().length == 1,
    reason: 'managed Studio ready',
    timeout: const Duration(seconds: 45),
  );
  expect(tester.widget<Studio>(studio).workbench, same(host));
  final l = L10n.of(tester.element(studio));
  final id = 'c3-editor-$nonce';
  final session = seed == null
      ? await _editOnce(tester, host, id, title, body, l)
      : null;
  final row = (await host.inspectEditorRecoveries()).single;
  expect(row.id, id);
  expect(row.title, title);
  expect(row.status, EditorRecoveryStatus.committed);
  expect(row.digest, hasLength(32));
  final proof = await _inspect(host, row, title, body);

  // The parent journal must identify this exact operation before the crash
  // and on restart. Its own save operation is not a business receipt.
  final summary = (await host.editorDrafts.list()).single;
  expect(summary.cardId, id);
  final draft = (await host.editorDrafts.read(id, summary.draftId))!;
  expect(draft.active && draft.currentActive, isTrue);
  expect(draft.generation, draft.currentGeneration);
  expect(draft.request.sourceKind, EditorDraftSourceKind.existingCard);
  expect(draft.request.sourceRevision, row.sourceRevision);
  expect(draft.request.commitOperation, row.operation);
  expect(draft.request.values.title.text, title);
  expect(draft.request.values.description.text, body);
  final identities = {
    ...proof,
    'draft_id': draft.request.draftId,
    'draft_generation': draft.generation.toString(),
    'draft_operation': draft.request.operation,
  };

  if (seed == null) {
    expect(row.operation, session!.commitOperation);
    expect(row.sourceRevision, session.sourceRevision);
    expect(row.currentRevision, session.completed!.receipt.revision);
    final view = tester.widget<NewIdeaDialog>(find.byType(NewIdeaDialog));
    expect(
      view.draftOwner!.commit!.frozenParent!.request.operation,
      draft.request.operation,
    );
    expect(
      tester.widget<TextField>(_key('idea-description')).controller!.text,
      body,
    );
    expect(_key('idea-save-error').hitTestable(), findsOneWidget);
    expect(session.submissions, 1);
    // Leave the live owner, capture and Unknown dialog untouched.
    return {
      ...identities,
      'business_submissions': session.submissions,
      'reply_withheld': true,
      'save_error_visible': true,
    };
  }

  expect(seed['business_submissions'], 1);
  expect(seed['reply_withheld'], true);
  expect(seed['save_error_visible'], true);
  for (final entry in identities.entries) {
    expect(seed[entry.key], entry.value, reason: entry.key);
  }
  expect(find.byType(NewIdeaDialog), findsNothing);
  await _confirmInWorkbench(tester, host, row, l);
  await _checkCommittedDraft(tester, host, row, draft, body, l);
  await _checkPresented(tester, row, body, proof['task_id'] as String, l);
  expect(await _inspect(host, row, title, body), proof);
  final remaining = await host.inspectEditorRecoveries();
  expect(remaining, isEmpty);
  return {
    ...identities,
    'acknowledged': true,
    'committed_draft_read_only': true,
    'resume_rejected': true,
    'remaining_recoveries': remaining.length,
  };
}
