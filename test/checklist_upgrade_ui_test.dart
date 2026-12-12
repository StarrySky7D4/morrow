import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:morrow_studio/main.dart';
import 'package:morrow_studio/plugins/editor_draft.dart';
import 'package:morrow_studio/plugins/editor_draft_owner.dart';
import 'package:morrow_studio/plugins/editor_draft_session.dart';
import 'package:morrow_studio/plugins/editor_draft_workspace.dart';
import 'package:morrow_studio/plugins/versioned_content.dart';
import 'package:morrow_studio/plugins/workbench_native.dart'
    show VersionedCommittedRefreshFailure;
import 'package:morrow_studio/versioned_task_panel.dart';

import 'mixed_workspace_ui_test.dart'
    show MixedBackend, TransientStorage, present, record;

final _entry = find.byKey(const ValueKey('upgrade-checklist'));
final _confirm = find.byKey(const ValueKey('confirm-upgrade-checklist'));
final _panel = find.byType(VersionedTaskPanel);
final _windows = TargetPlatformVariant.only(TargetPlatform.windows);

final class _Drafts extends Fake implements EditorDraftControl {
  final summaries = <EditorDraftSummary>[];

  @override
  Future<List<EditorDraftSummary>> list() async => summaries;
}

enum _Outcome { success, committedRefreshFailure, unknown }

final class _Migration extends Fake implements VersionedContentControl {
  _Migration(this.backend);
  final _Backend backend;
  final plannedIds = <String>[];
  final submissions = <TasksMigrationPlan>[];
  Completer<void>? delayPlan;
  _Outcome outcome = _Outcome.success;
  var plan = TasksMigrationPlan(
    id: 'v2-card',
    operation: 'upgrade-original',
    sourceRevision: BigInt.two,
  );

  @override
  Future<TasksMigrationPlan> planMigration(String id) async {
    plannedIds.add(id);
    if (delayPlan case final delay?) await delay.future;
    return plan;
  }

  @override
  Future<VersionedMutationResult> migrate(TasksMigrationPlan plan) async {
    submissions.add(plan);
    if (outcome == _Outcome.unknown) throw StateError('Lost commit reply');
    final receipt = VersionedCommitReceipt(
      id: plan.id,
      operation: plan.operation,
      revision: plan.sourceRevision + BigInt.one,
      repeated: false,
    );
    // The current view can already be newer than the migration receipt.
    final current = record(revision: 4);
    backend.current = present(current);
    if (outcome == _Outcome.committedRefreshFailure) {
      throw VersionedCommittedRefreshFailure(
        receipt,
        StateError('Read failed'),
      );
    }
    return VersionedMutationResult(receipt: receipt, current: current);
  }
}

final class _Backend extends MixedBackend
    implements WorkbenchVersionedContent, WorkbenchEditorDraftSupport {
  _Backend({bool empty = false})
    : super(
        Idea(
          'Mixed format card',
          'body',
          '进行中',
          Idea.icons.first,
          const Color(0xff778899),
          id: 'v2-card',
          stage: '计划中',
          todos: empty ? const [] : const ['same', 'same'],
          completed: empty ? <String>{} : {'same'},
          contentRevision: BigInt.two,
        ),
      );

  @override
  late final _Migration versionedContent = _Migration(this);
  @override
  final _Drafts editorDrafts = _Drafts();
  int refreshes = 0;
  bool failWorkspaceRefresh = false;

  @override
  Future<List<Idea>> refreshEditorContent() {
    ++refreshes;
    if (failWorkspaceRefresh) throw StateError('Workspace unavailable');
    return super.refreshEditorContent();
  }
}

final class _RuntimeBackend extends _Backend
    implements WorkbenchEditorDraftRuntime {
  @override
  final editorDraftWorkspace = EditorDraftWorkspace(isCurrent: () => true);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  void hold(String id) {
    final empty = EditorDraftTextValue(
      text: '',
      selectionBase: -1,
      selectionExtent: -1,
      affinity: 1,
      directional: false,
      composingStart: -1,
      composingEnd: -1,
    );
    final local = EditorDraftSession.newSession(
      control: editorDrafts,
      cardId: id,
      draftId: 'held-$id',
      sourceRevision: BigInt.two,
      initialSnapshot: EditorDraftSnapshot(
        values: EditorDraftValues(
          title: empty,
          description: empty,
          hypothesis: empty,
          conclusion: empty,
          todos: empty,
          category: '',
          stage: '',
        ),
        assets: const [],
      ),
      operationFactory: () => 'unused',
      isCurrent: () => true,
    );
    editorDraftWorkspace.retain(local);
    addTearDown(local.dispose);
  }
}

Future<({Future<void> opening, dynamic studio})> _open(
  WidgetTester t,
  _Backend backend,
) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = const Size(1440, 1000);
  addTearDown(t.view.reset);
  await t.pumpWidget(
    MorrowApp(
      storage: TransientStorage(backend.current),
      workbench: backend,
      initialLocale: const Locale('en'),
    ),
  );
  await t.pumpAndSettle();
  final dynamic studio = t.state(find.byType(Studio));
  final opening = studio.openIdea(backend.current) as Future<void>;
  await t.pumpAndSettle();
  return (opening: opening, studio: studio);
}

Future<void> _choose(
  WidgetTester t,
  _Backend backend, {
  bool cancel = false,
}) async {
  expect(_entry, findsOneWidget);
  await t.ensureVisible(_entry);
  await t.tap(_entry);
  await t.pumpAndSettle();
  expect(_confirm, findsOneWidget);
  expect(find.textContaining('cannot be undone'), findsOneWidget);
  expect(backend.versionedContent.plannedIds, isEmpty);
  expect(backend.versionedContent.submissions, isEmpty);
  final cancelLabel = MaterialLocalizations.of(t.element(_confirm))
      .cancelButtonLabel;
  await t.tap(cancel ? find.text(cancelLabel) : _confirm);
  await t.pumpAndSettle();
}

void main() {
  testWidgets(
    'cancelling the desktop confirmation leaves the legacy card untouched',
    (t) async {
      final backend = _Backend();
      final dialog = await _open(t, backend);
      await _choose(t, backend, cancel: true);
      await dialog.opening;
      expect(backend.versionedContent.plannedIds, isEmpty);
      expect(backend.versionedContent.submissions, isEmpty);
      expect(backend.current.todos, ['same', 'same']);
      expect(backend.current.completed, {'same'});
      expect(_panel, findsNothing);
      await t.pumpWidget(const SizedBox());
    },
    variant: _windows,
  );

  testWidgets(
    'confirmation submits the original plan once and reopens the current V2 card',
    (t) async {
      final backend = _Backend();
      final dialog = await _open(t, backend);
      await _choose(t, backend);
      final content = backend.versionedContent;
      expect(content.plannedIds, ['v2-card']);
      expect(content.submissions.single, same(content.plan));
      expect(_entry, findsNothing);
      expect(_panel, findsOneWidget);
      final panel = t.widget<VersionedTaskPanel>(_panel);
      expect(panel.view.revision, BigInt.from(4));
      expect(panel.view.ambiguousCount, 2);
      expect(panel.view.source.tasks.map((task) => task.id), ['a', 'b']);
      expect(
        (dialog.studio.ideas as List<Idea>).single.versioned,
        same(panel.view),
      );
      expect(backend.taskCalls, isEmpty);
      expect(backend.cardCalls, isEmpty);
      Navigator.of(t.element(_panel)).pop();
      await t.pumpAndSettle();
      await dialog.opening;
      await t.pumpWidget(const SizedBox());
    },
    variant: _windows,
  );

  for (final reason in ['read only', 'no tasks']) {
    testWidgets(
      'desktop hides the upgrade action for a legacy card with $reason',
      (t) async {
        final backend = _Backend(empty: reason == 'no tasks')
          ..writable = reason != 'read only';
        final dialog = await _open(t, backend);
        expect(_entry, findsNothing);
        expect(_panel, findsNothing);
        Navigator.of(t.element(find.text('Done').last)).pop();
        await t.pumpAndSettle();
        await dialog.opening;
        expect(backend.versionedContent.submissions, isEmpty);
        await t.pumpWidget(const SizedBox());
      },
      variant: _windows,
    );
  }

  testWidgets('an active saved draft blocks planning for the same card', (
    t,
  ) async {
    final backend = _Backend();
    backend.editorDrafts.summaries.add(
      EditorDraftSummary(
        cardId: backend.current.id,
        draftId: 'draft',
        generation: BigInt.one,
        active: true,
      ),
    );
    final dialog = await _open(t, backend);
    await _choose(t, backend);
    await dialog.opening;
    expect(find.textContaining('Finish the draft'), findsOneWidget);
    expect(backend.versionedContent.plannedIds, isEmpty);
    expect(backend.versionedContent.submissions, isEmpty);
    await t.pumpWidget(const SizedBox());
  }, variant: _windows);

  for (final mismatch in ['revision', 'card', 'missing operation']) {
    testWidgets(
      'desktop rejects a migration plan with a mismatched $mismatch',
      (t) async {
        final backend = _Backend();
        backend.versionedContent.plan = TasksMigrationPlan(
          id: mismatch == 'card' ? 'another-card' : backend.current.id,
          operation: mismatch == 'missing operation' ? '' : 'upgrade-original',
          sourceRevision: mismatch == 'revision' ? BigInt.one : BigInt.two,
        );
        final dialog = await _open(t, backend);
        await _choose(t, backend);
        await dialog.opening;
        expect(backend.versionedContent.plannedIds, ['v2-card']);
        expect(backend.versionedContent.submissions, isEmpty);
        expect(backend.current.versioned, isNull);
        expect(find.textContaining('Upgrade not submitted'), findsOneWidget);
        await t.pumpWidget(const SizedBox());
      },
      variant: _windows,
    );
  }

  for (final sameCard in [true, false]) {
    testWidgets(
      'a draft opened while planning blocks only its own card (same: $sameCard)',
      (t) async {
        final backend = _RuntimeBackend();
        final delay = Completer<void>();
        backend.versionedContent.delayPlan = delay;
        final dialog = await _open(t, backend);
        await _choose(t, backend);
        expect(backend.versionedContent.plannedIds, ['v2-card']);
        backend.hold(sameCard ? 'v2-card' : 'other-card');
        delay.complete();
        await t.pumpAndSettle();
        if (sameCard) {
          expect(backend.versionedContent.submissions, isEmpty);
          expect(find.textContaining('Finish the draft'), findsOneWidget);
          expect(_panel, findsNothing);
        } else {
          expect(backend.versionedContent.submissions, hasLength(1));
          expect(_panel, findsOneWidget);
          Navigator.of(t.element(_panel)).pop();
          await t.pumpAndSettle();
        }
        await dialog.opening;
        await t.pumpWidget(const SizedBox());
      },
      variant: _windows,
    );
  }

  testWidgets(
    'a plan returned after a workspace switch cannot upgrade either workspace',
    (t) async {
      final old = _Backend();
      final delay = Completer<void>();
      old.versionedContent.delayPlan = delay;
      final dialog = await _open(t, old);
      await _choose(t, old);
      expect(old.versionedContent.plannedIds, ['v2-card']);
      final next = _Backend();
      await t.pumpWidget(
        MorrowApp(storage: TransientStorage(next.current), workbench: next),
      );
      await t.pumpAndSettle();
      delay.complete();
      await t.pumpAndSettle();
      await dialog.opening;
      expect(old.versionedContent.submissions, isEmpty);
      expect(next.versionedContent.submissions, isEmpty);
      expect(_panel, findsNothing);
      await t.pumpWidget(const SizedBox());
    },
    variant: _windows,
  );

  testWidgets('a failed fallback refresh cannot replay a committed migration', (
    t,
  ) async {
    final backend = _Backend()..failWorkspaceRefresh = true;
    final content = backend.versionedContent;
    content.outcome = _Outcome.committedRefreshFailure;
    final dialog = await _open(t, backend);
    await _choose(t, backend);
    await dialog.opening;
    await t.pump(const Duration(seconds: 5));
    await t.pumpAndSettle();
    expect(backend.refreshes, 1);
    expect(backend.current.versioned?.revision, BigInt.from(4));
    expect((dialog.studio.ideas as List<Idea>).single.versioned, isNull);
    expect(content.plannedIds, ['v2-card']);
    expect(content.submissions.single, same(content.plan));
    expect(_panel, findsNothing);
    await t.pumpWidget(const SizedBox());
  }, variant: _windows);

  for (final outcome in [_Outcome.committedRefreshFailure, _Outcome.unknown]) {
    testWidgets(
      'desktop refreshes without resubmitting after ${outcome.name}',
      (t) async {
        final backend = _Backend();
        final content = backend.versionedContent..outcome = outcome;
        final dialog = await _open(t, backend);
        await _choose(t, backend);
        await dialog.opening;
        expect(backend.refreshes, 1);
        final visible = (dialog.studio.ideas as List<Idea>).single;
        if (outcome == _Outcome.committedRefreshFailure) {
          expect(find.textContaining('Checklist upgraded.'), findsOneWidget);
          expect(visible.versioned?.revision, BigInt.from(4));
        } else {
          expect(find.textContaining('No automatic retry.'), findsOneWidget);
          expect(visible.versioned, isNull);
        }
        await t.pump(const Duration(seconds: 5));
        await t.pumpAndSettle();
        expect(content.plannedIds, ['v2-card']);
        expect(content.submissions.single, same(content.plan));
        expect(_panel, findsNothing);
        await t.pumpWidget(const SizedBox());
      },
      variant: _windows,
    );
  }
}
