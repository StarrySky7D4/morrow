import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:morrow_studio/plugins/editor_draft.dart';
import 'package:morrow_studio/plugins/editor_draft_binding.dart';
import 'package:morrow_studio/plugins/editor_draft_session.dart';
import 'package:morrow_studio/plugins/editor_draft_workspace.dart';

EditorDraftTextValue _text(String value) => EditorDraftTextValue(
  text: value,
  selectionBase: -1,
  selectionExtent: -1,
  affinity: 1,
  directional: false,
  composingStart: -1,
  composingEnd: -1,
);

EditorDraftSnapshot _snapshot(String title) => EditorDraftSnapshot(
  values: EditorDraftValues(
    title: _text(title),
    description: _text(''),
    hypothesis: _text(''),
    conclusion: _text(''),
    todos: _text(''),
    category: '',
    stage: '',
  ),
  assets: const [],
);

EditorDraftRecord _receipt(EditorDraftWriteRequest request) {
  final generation = request.expectedGeneration + BigInt.one;
  return EditorDraftRecord(
    request: request,
    requestSha256: List<int>.filled(32, 8),
    generation: generation,
    active: true,
    currentGeneration: generation,
    currentActive: true,
    repeated: false,
    sourceFormat: 2,
    sourceRevision: request.sourceRevision,
    sourceSha256: List<int>.filled(32, 7),
    predecessorRevision: BigInt.zero,
    predecessorSha256: const [],
    assets: const [],
  );
}

final class _Save {
  _Save(this.request);
  final EditorDraftWriteRequest request;
  final completion = Completer<EditorDraftRecord>();
}

final class _Control implements EditorDraftControl {
  final saves = <_Save>[];

  @override
  Future<EditorDraftRecord> save(EditorDraftWriteRequest request) {
    final item = _Save(request);
    saves.add(item);
    return item.completion.future;
  }

  @override
  Future<EditorDraftRecord?> read(String cardId, String draftId) async => null;
  @override
  Future<List<EditorDraftSummary>> list() async => const [];
  @override
  Future<EditorDraftRecord> discard(
    String cardId,
    String draftId,
    BigInt expectedGeneration,
    String operation,
  ) => throw UnimplementedError();
  @override
  Future<EditorDraftImportedAsset> importAsset(
    String cardId,
    String draftId,
    BigInt generation,
    String path,
    String name,
    String kind,
    BigInt bytes,
  ) => throw UnimplementedError();
  @override
  Future<void> exportAsset(
    String cardId,
    String draftId,
    BigInt generation,
    String assetId,
    String path,
  ) => throw UnimplementedError();
}

EditorDraftSession _session(
  _Control control,
  String id, {
  required bool Function() isCurrent,
  Duration debounce = const Duration(days: 1),
}) {
  var operation = 0;
  return EditorDraftSession.newSession(
    control: control,
    cardId: id,
    draftId: 'draft-$id',
    sourceRevision: BigInt.one,
    initialSnapshot: _snapshot('baseline-$id'),
    operationFactory: () => '$id-op-${++operation}',
    isCurrent: isCurrent,
    debounce: debounce,
  );
}

Future<void> _tick() => Future<void>.delayed(Duration.zero);

Future<EditorDraftRecord> _confirmInitial(
  EditorDraftSession session,
  _Control control,
) async {
  final first = session.ensureJournal();
  await _tick();
  final saved = control.saves.last;
  saved.completion.complete(_receipt(saved.request));
  return first;
}

void main() {
  for (final latest in ['S2', 'baseline-a']) {
    test('suspend waits for S1 and checkpoints $latest exactly once', () async {
      final control = _Control();
      final workspace = EditorDraftWorkspace(isCurrent: () => true);
      final session = _session(control, 'a', isCurrent: () => true);
      addTearDown(session.dispose);
      workspace.attach(
        session,
        capture: () {
          session.observe(_snapshot(latest));
          return true;
        },
      );
      session.observe(_snapshot('S1'));
      final first = session.flush();
      final s1 = control.saves.single;
      final checkpoint = workspace.checkpointBeforeSuspend();
      final duplicate = workspace.checkpointBeforeSuspend();
      expect(session.autoSavePaused, isFalse);
      expect(session.dirty, latest != 'baseline-a');
      expect(control.saves, hasLength(1));
      s1.completion.complete(_receipt(s1.request));
      await first;
      await _tick();
      expect(control.saves, hasLength(2));
      final s2 = control.saves.last;
      expect(s2.request.values.title.text, latest);
      expect(s2.request.expectedGeneration, BigInt.one);
      expect(s2.request.operation, isNot(s1.request.operation));
      s2.completion.complete(_receipt(s2.request));
      await Future.wait([checkpoint, duplicate]);
      expect(session.journalGeneration, BigInt.two);
      expect(session.dirty, isFalse);
      expect(session.autoSavePaused, isFalse);
      expect(control.saves, hasLength(2));
    });
  }

  test(
    'suspend isolates failed captures and writes only complete views',
    () async {
      final control = _Control();
      final workspace = EditorDraftWorkspace(isCurrent: () => true);
      for (final id in ['throws', 'incomplete', 'healthy']) {
        final session = _session(control, id, isCurrent: () => true);
        addTearDown(session.dispose);
        session.observe(_snapshot('stale'));
        workspace.attach(
          session,
          capture: () {
            if (id == 'throws') throw StateError('capture failed');
            if (id == 'incomplete') return false;
            session.observe(_snapshot('captured'));
            return true;
          },
        );
      }
      final checkpoint = workspace.checkpointBeforeSuspend();
      final save = control.saves.single;
      expect(save.request.cardId, 'healthy');
      expect(save.request.values.title.text, 'captured');
      save.completion.complete(_receipt(save.request));
      await checkpoint;
      for (final session in workspace.sessions.take(2)) {
        expect(session.captureBlocked, isTrue);
        expect(session.dirty, isTrue);
      }
      expect(workspace.sessions.last.dirty, isFalse);
    },
  );

  test(
    'suspend never replays unknown S1 or follows its manual retry',
    () async {
      final control = _Control();
      final workspace = EditorDraftWorkspace(isCurrent: () => true);
      final session = _session(control, 'a', isCurrent: () => true);
      addTearDown(session.dispose);
      workspace.retain(session);
      session.observe(_snapshot('S1'));
      final first = session.flush();
      final s1 = control.saves.single;
      session.observe(_snapshot('S2'));
      final checkpoint = workspace.checkpointBeforeSuspend();
      final failure = EditorDraftSaveFailure(
        request: s1.request,
        outcomeUnknown: true,
        cause: StateError('lost reply'),
      );
      s1.completion.completeError(failure);
      await expectLater(first, throwsA(same(failure)));
      await checkpoint;
      await workspace.checkpointBeforeSuspend();
      expect(session.pendingRequest, same(s1.request));
      expect(session.unknown, isTrue);
      expect(control.saves, hasLength(1));
      final retry = session.retryPending();
      final duringRetry = workspace.checkpointBeforeSuspend();
      expect(control.saves.last.request, same(s1.request));
      control.saves.last.completion.complete(_receipt(s1.request));
      await retry;
      await duringRetry;
      expect(control.saves, hasLength(2));
      expect(session.current.values.title.text, 'S2');
      expect(session.dirty, isTrue);
    },
  );

  for (final event in ['pause', 'pause and resume', 'switch', 'incomplete']) {
    test('suspend yields to $event while waiting for S1', () async {
      var current = true;
      final control = _Control();
      final workspace = EditorDraftWorkspace(isCurrent: () => current);
      final session = _session(control, 'a', isCurrent: () => true);
      addTearDown(session.dispose);
      workspace.retain(session);
      session.observe(_snapshot('S1'));
      final first = session.flush();
      final s1 = control.saves.single;
      session.observe(_snapshot('S2'));
      final checkpoint = workspace.checkpointBeforeSuspend();
      switch (event) {
        case 'pause':
          session.pauseAutoSave();
        case 'pause and resume':
          session.pauseAutoSave();
          session.resumeAutoSave();
        case 'switch':
          current = false;
        case 'incomplete':
          session.markCaptureIncomplete(StateError('metadata lost'));
      }
      s1.completion.complete(_receipt(s1.request));
      await first;
      await checkpoint;
      expect(control.saves, hasLength(1));
      expect(session.current.values.title.text, 'S2');
      expect(session.dirty, isTrue);
      expect(session.autoSavePaused, event == 'pause');
    });
  }

  test('suspend leaves paused and retiring sessions alone', () async {
    final control = _Control();
    final workspace = EditorDraftWorkspace(isCurrent: () => true);
    final paused = _session(control, 'a', isCurrent: () => true);
    final retiring = _session(control, 'b', isCurrent: () => true);
    addTearDown(paused.dispose);
    addTearDown(retiring.dispose);
    workspace.retain(paused);
    workspace.retain(retiring);
    paused.pauseAutoSave();
    paused.observe(_snapshot('paused'));
    final record = await _confirmInitial(retiring, control);
    final reservation = retiring.reserveRetirement(record, 'retire-b');
    await workspace.checkpointBeforeSuspend();
    expect(control.saves, hasLength(1));
    expect(paused.autoSavePaused, isTrue);
    expect(paused.dirty, isTrue);
    expect(retiring.ownsRetirement(reservation), isTrue);
    expect(retiring.autoSavePaused, isTrue);
  });

  test('close takes over a waiting checkpoint and owns the pause', () async {
    final control = _Control();
    final workspace = EditorDraftWorkspace(isCurrent: () => true);
    final session = _session(control, 'a', isCurrent: () => true);
    addTearDown(session.dispose);
    workspace.retain(session);
    session.observe(_snapshot('S1'));
    final first = session.flush();
    final s1 = control.saves.single;
    session.observe(_snapshot('S2'));
    final checkpoint = workspace.checkpointBeforeSuspend();
    final close = workspace.prepareClose(timeout: const Duration(seconds: 2));
    s1.completion.complete(_receipt(s1.request));
    await first;
    await checkpoint;
    await workspace.checkpointBeforeSuspend();
    expect(session.autoSavePaused, isTrue);
    expect(control.saves, hasLength(2));
    final s2 = control.saves.last;
    s2.completion.complete(_receipt(s2.request));
    final prepared = await close;
    expect(prepared.records.single.request, same(s2.request));
    workspace.cancelClose(prepared);
    expect(session.autoSavePaused, isFalse);
  });

  testWidgets('suspend timeout leaves S1 live without a late follow-up', (
    tester,
  ) async {
    final control = _Control();
    final workspace = EditorDraftWorkspace(isCurrent: () => true);
    final session = _session(control, 'a', isCurrent: () => true);
    workspace.retain(session);
    session.observe(_snapshot('S1'));
    final first = session.flush();
    final s1 = control.saves.single;
    session.observe(_snapshot('S2'));
    final checkpoint = workspace.checkpointBeforeSuspend(
      timeout: const Duration(seconds: 1),
    );
    await tester.pump(const Duration(seconds: 1));
    await checkpoint;
    expect(session.pendingRequest, same(s1.request));
    expect(session.saving, isTrue);
    s1.completion.complete(_receipt(s1.request));
    await first;
    await tester.pump();
    expect(control.saves, hasLength(1));
    expect(session.dirty, isTrue);
    expect(session.autoSavePaused, isFalse);
    session.dispose();
  });

  for (final scenario in [
    'unchanged',
    'late text',
    'late metadata',
    'metadata failure',
    'cancelled',
    'workspace changed',
    'foreign lease',
  ]) {
    test('prepared view detach preserves close authority: $scenario', () async {
      var current = true, viewCurrent = true, metadataFailure = false;
      var category = '';
      final control = _Control();
      final workspace = EditorDraftWorkspace(isCurrent: () => current);
      final session = _session(control, 'detach', isCurrent: () => current);
      addTearDown(session.dispose);
      await _confirmInitial(session, control);
      final fields = [
        TextEditingController(text: 'baseline-detach'),
        for (var i = 0; i < 4; i++) TextEditingController(),
      ];
      final binding = EditorDraftBinding(
        session: session,
        title: fields[0],
        description: fields[1],
        hypothesis: fields[2],
        conclusion: fields[3],
        todos: fields[4],
        isCurrent: () => viewCurrent,
        readMetadata: () {
          if (metadataFailure) throw StateError('Unresolved selected asset');
          return EditorDraftMetadata(category: category, stage: '', assets: []);
        },
      );
      addTearDown(() {
        binding.dispose();
        for (final field in fields) {
          field.dispose();
        }
      });
      binding.attach();
      final lease = workspace.attach(session, capture: binding.capture);
      final prepared = await workspace.prepareClose(
        timeout: const Duration(seconds: 1),
      );
      EditorDraftViewLease detachLease = lease;
      if (scenario == 'late text') fields[0].text = 'newer unsaved input';
      if (scenario == 'late metadata') category = 'unnotified category change';
      if (scenario == 'metadata failure') metadataFailure = true;
      if (scenario == 'cancelled') workspace.cancelClose(prepared);
      if (scenario == 'workspace changed') current = false;
      if (scenario == 'foreign lease') {
        final foreign = _session(_Control(), 'foreign', isCurrent: () => true);
        addTearDown(foreign.dispose);
        detachLease = EditorDraftWorkspace(
          isCurrent: () => true,
        ).attach(foreign);
        addTearDown(detachLease.release);
      }
      viewCurrent = false; // Parent is unmounted before its child disposes.
      expect(binding.captureBeforeDetach(detachLease), scenario == 'unchanged');
      binding.detach();
      lease.release();
      if (scenario == 'unchanged') {
        expect(session.captureBlocked, false);
        workspace.finishClose(prepared);
        expect(workspace.disposed, true);
      } else {
        expect(() => workspace.finishClose(prepared), throwsStateError);
        expect(workspace.disposed, false);
        expect(session.captureBlocked, true);
      }
      expect(control.saves, hasLength(1));
    });
  }

  test(
    'close captures real view metadata before flush and rechecks it',
    () async {
      final control = _Control();
      final workspace = EditorDraftWorkspace(isCurrent: () => true);
      final session = _session(control, 'capture', isCurrent: () => true);
      addTearDown(session.dispose);
      var title = 'complete visible snapshot';
      var captures = 0;
      final lease = workspace.attach(
        session,
        capture: () {
          captures++;
          session.observe(_snapshot(title));
          return true;
        },
      );
      final closing = workspace.prepareClose(
        timeout: const Duration(seconds: 1),
      );
      await _tick();
      expect(control.saves.single.request.values.title.text, title);
      // Metadata changed without a text-controller notification while awaiting IO.
      title = 'newer visible snapshot';
      control.saves.single.completion.complete(
        _receipt(control.saves.single.request),
      );
      await expectLater(closing, throwsStateError);
      expect(captures, 2);
      expect(session.dirty, isTrue);
      expect(workspace.preparingClose, isFalse);
      expect(workspace.disposed, isFalse);
      lease.release();
    },
  );

  test(
    'failed attached capture blocks close without saving an old subset',
    () async {
      final control = _Control();
      final workspace = EditorDraftWorkspace(isCurrent: () => true);
      final session = _session(control, 'capture', isCurrent: () => true);
      addTearDown(session.dispose);
      final lease = workspace.attach(session, capture: () => false);
      await expectLater(
        workspace.prepareClose(timeout: const Duration(seconds: 1)),
        throwsStateError,
      );
      expect(control.saves, isEmpty);
      expect(session.captureBlocked, isTrue);
      expect(workspace.disposed, isFalse);
      expect(workspace.attachedViews, 1);
      lease.release();
    },
  );

  test('releasing a view retains newer S2 and an unknown original', () async {
    final control = _Control();
    final workspace = EditorDraftWorkspace(isCurrent: () => true);
    final session = _session(control, 'card-a', isCurrent: () => true);
    addTearDown(session.dispose);
    final lease = workspace.attach(session);
    session.observe(_snapshot('S1'));
    final first = session.flush();
    await _tick();
    final original = control.saves.single.request;
    session.observe(_snapshot('S2'));
    lease.release();
    lease.release();
    expect(workspace.attachedViews, 0);
    expect(workspace.find('card-a', 'draft-card-a'), same(session));
    final unknown = EditorDraftSaveFailure(
      request: original,
      outcomeUnknown: true,
      cause: StateError('lost reply'),
    );
    control.saves.single.completion.completeError(unknown);
    await expectLater(first, throwsA(same(unknown)));
    expect(session.current.values.title.text, 'S2');
    expect(session.pendingRequest, same(original));
    expect(workspace.evictDurable('card-a', 'draft-card-a'), isFalse);
    expect(workspace.find('card-a', 'draft-card-a'), same(session));
  });

  test('one scope owns one session and one active view under capacity', () {
    final workspace = EditorDraftWorkspace(isCurrent: () => true, capacity: 1);
    final control = _Control();
    final first = _session(control, 'card-a', isCurrent: () => true);
    final foreign = _session(control, 'card-a', isCurrent: () => true);
    final other = _session(control, 'card-b', isCurrent: () => true);
    addTearDown(first.dispose);
    addTearDown(foreign.dispose);
    addTearDown(other.dispose);
    final lease = workspace.attach(first);
    expect(() => workspace.attach(first), throwsStateError);
    expect(() => workspace.attach(foreign), throwsStateError);
    expect(() => workspace.attach(other), throwsStateError);
    expect(workspace.sessions, [same(first)]);
    lease.release();
    final reopened = workspace.attach(first);
    expect(workspace.attachedViews, 1);
    reopened.release();
    expect(workspace.sessions, [same(first)]);
    expect(
      () => EditorDraftWorkspace(isCurrent: () => true, capacity: 0),
      throwsArgumentError,
    );
    expect(
      () => EditorDraftWorkspace(isCurrent: () => true, capacity: 17),
      throwsArgumentError,
    );
  });

  test(
    'attach publishes its scope before synchronous listener notification',
    () {
      final workspace = EditorDraftWorkspace(isCurrent: () => true);
      final session = _session(_Control(), 'card-a', isCurrent: () => true);
      addTearDown(session.dispose);
      EditorDraftSession? seen;
      Object? reentry;
      session.addListener(() {
        seen = workspace.find('card-a', 'draft-card-a');
        try {
          workspace.attach(session);
        } catch (error) {
          reentry = error;
        }
      });
      final lease = workspace.attach(session);
      expect(seen, same(session));
      expect(reentry, isA<StateError>());
      expect(workspace.attachedViews, 1);
      lease.release();
    },
  );

  test('only an unattached, current, clean journal may be evicted', () async {
    final control = _Control();
    final workspace = EditorDraftWorkspace(isCurrent: () => true);
    final session = _session(control, 'card-a', isCurrent: () => true);
    addTearDown(session.dispose);
    final lease = workspace.attach(session);
    expect(workspace.evictDurable('card-a', 'draft-card-a'), isFalse);
    final initial = session.ensureJournal();
    await _tick();
    expect(workspace.evictDurable('card-a', 'draft-card-a'), isFalse);
    control.saves.single.completion.complete(
      _receipt(control.saves.single.request),
    );
    await initial;
    expect(workspace.evictDurable('card-a', 'draft-card-a'), isFalse);
    lease.release();
    session.observe(_snapshot('newer'));
    expect(workspace.evictDurable('card-a', 'draft-card-a'), isFalse);
    final second = session.flush();
    await _tick();
    expect(workspace.evictDurable('card-a', 'draft-card-a'), isFalse);
    control.saves.last.completion.complete(
      _receipt(control.saves.last.request),
    );
    await second;
    expect(workspace.evictDurable('card-a', 'draft-card-a'), isTrue);
    expect(workspace.find('card-a', 'draft-card-a'), isNull);
    expect(session.disposed, isTrue);
  });

  test(
    'prepare waits S1, saves S2 once, and finish requires lease release',
    () async {
      final control = _Control();
      final workspace = EditorDraftWorkspace(isCurrent: () => true);
      final session = _session(control, 'card-a', isCurrent: () => true);
      final lease = workspace.attach(session);
      session.observe(_snapshot('S1'));
      final first = session.flush();
      await _tick();
      session.observe(_snapshot('S2'));
      final prepared = workspace.prepareClose(
        timeout: const Duration(seconds: 2),
      );
      expect(workspace.preparingClose, isTrue);
      expect(workspace.evictDurable('card-a', 'draft-card-a'), isFalse);
      control.saves.single.completion.complete(
        _receipt(control.saves.single.request),
      );
      await first;
      await _tick();
      expect(control.saves, hasLength(2));
      expect(control.saves.last.request.values.title.text, 'S2');
      control.saves.last.completion.complete(
        _receipt(control.saves.last.request),
      );
      final token = await prepared;
      expect(token.records.single.generation, BigInt.two);
      expect(control.saves, hasLength(2));
      expect(() => workspace.finishClose(token), throwsStateError);
      expect(workspace.preparingClose, isTrue);
      lease.release();
      workspace.finishClose(token);
      expect(workspace.disposed, isTrue);
      expect(session.disposed, isTrue);
    },
  );

  test(
    'failed finish keeps token live until explicit cancel restores policy',
    () async {
      final workspace = EditorDraftWorkspace(isCurrent: () => true);
      final session = _session(_Control(), 'card-a', isCurrent: () => true);
      addTearDown(session.dispose);
      final lease = workspace.attach(session);
      final token = await workspace.prepareClose(
        timeout: const Duration(seconds: 1),
      );
      expect(() => workspace.finishClose(token), throwsStateError);
      expect(workspace.preparingClose, isTrue);
      workspace.cancelClose(token);
      expect(workspace.preparingClose, isFalse);
      expect(session.autoSavePaused, isFalse);
      expect(session.disposed, isFalse);
      lease.release();
      final next = await workspace.prepareClose(
        timeout: const Duration(seconds: 1),
      );
      workspace.finishClose(next);
      expect(workspace.disposed, isTrue);
    },
  );

  test(
    'input after prepare invalidates finish without deleting that input',
    () async {
      final control = _Control();
      final workspace = EditorDraftWorkspace(isCurrent: () => true);
      final session = _session(control, 'card-a', isCurrent: () => true);
      addTearDown(session.dispose);
      final lease = workspace.attach(session);
      await _confirmInitial(session, control);
      final token = await workspace.prepareClose(
        timeout: const Duration(seconds: 1),
      );
      session.observe(_snapshot('late S2'));
      lease.release();
      expect(() => workspace.finishClose(token), throwsStateError);
      expect(workspace.preparingClose, isTrue);
      workspace.cancelClose(token);
      expect(session.current.values.title.text, 'late S2');
      expect(session.dirty, isTrue);
      expect(session.autoSavePaused, isFalse);
      expect(session.disposed, isFalse);
    },
  );

  test(
    'earlier draft change during later save fails the whole preparation',
    () async {
      final controlA = _Control(), controlB = _Control();
      final workspace = EditorDraftWorkspace(isCurrent: () => true);
      final first = _session(controlA, 'card-a', isCurrent: () => true);
      final second = _session(controlB, 'card-b', isCurrent: () => true);
      addTearDown(first.dispose);
      addTearDown(second.dispose);
      workspace.attach(first);
      workspace.attach(second);
      await _confirmInitial(first, controlA);
      second.observe(_snapshot('B1'));
      final prepared = workspace.prepareClose(
        timeout: const Duration(seconds: 2),
      );
      await _tick();
      expect(controlB.saves, hasLength(1));
      first.observe(_snapshot('A2'));
      controlB.saves.single.completion.complete(
        _receipt(controlB.saves.single.request),
      );
      await expectLater(prepared, throwsStateError);
      expect(workspace.preparingClose, isFalse);
      expect(first.current.values.title.text, 'A2');
      expect(first.dirty, isTrue);
      expect(second.confirmed!.request.values.title.text, 'B1');
      expect(second.dirty, isFalse);
    },
  );

  test(
    'timeout and unknown preserve original operation without resending',
    () async {
      final control = _Control();
      final workspace = EditorDraftWorkspace(isCurrent: () => true);
      final session = _session(control, 'card-a', isCurrent: () => true);
      addTearDown(session.dispose);
      workspace.attach(session);
      session.observe(_snapshot('S1'));
      final first = session.flush();
      await _tick();
      final original = control.saves.single.request;
      session.observe(_snapshot('S2'));
      await expectLater(
        workspace.prepareClose(timeout: const Duration(milliseconds: 10)),
        throwsA(isA<TimeoutException>()),
      );
      expect(workspace.preparingClose, isFalse);
      expect(session.pendingRequest, same(original));
      expect(control.saves, hasLength(1));
      final unknown = EditorDraftSaveFailure(
        request: original,
        outcomeUnknown: true,
        cause: StateError('lost finish reply'),
      );
      control.saves.single.completion.completeError(unknown);
      await expectLater(first, throwsA(same(unknown)));
      await expectLater(
        workspace.prepareClose(timeout: const Duration(seconds: 1)),
        throwsA(same(unknown)),
      );
      expect(session.current.values.title.text, 'S2');
      expect(control.saves, hasLength(1));
    },
  );

  test(
    'switch failure preserves original error and old timers stay paused',
    () async {
      final control = _Control();
      var current = true;
      final workspace = EditorDraftWorkspace(isCurrent: () => current);
      final session = _session(control, 'card-a', isCurrent: () => current);
      addTearDown(session.dispose);
      workspace.attach(session);
      session.observe(_snapshot('S1'));
      final first = session.flush();
      await _tick();
      final prepared = workspace.prepareClose(
        timeout: const Duration(seconds: 1),
      );
      Object? original;
      Object? preparationFailure;
      final firstObserved = first.then<void>(
        (_) => throw StateError('Unexpected successful save'),
        onError: (Object error) {
          original = error;
        },
      );
      final preparationObserved = prepared.then<void>(
        (_) => throw StateError('Unexpected successful preparation'),
        onError: (Object error) {
          preparationFailure = error;
        },
      );
      current = false;
      control.saves.single.completion.complete(
        _receipt(control.saves.single.request),
      );
      await firstObserved;
      await preparationObserved;
      expect(original, isA<EditorDraftSaveFailure>());
      expect(preparationFailure, same(original));
      expect(workspace.preparingClose, isFalse);
      expect(session.autoSavePaused, isTrue);
      expect(control.saves, hasLength(1));
    },
  );

  test(
    'pause failure restores prior policy and clears closing state',
    () async {
      final workspace = EditorDraftWorkspace(isCurrent: () => true);
      final first = _session(_Control(), 'card-a', isCurrent: () => true);
      final second = _session(_Control(), 'card-b', isCurrent: () => true);
      addTearDown(first.dispose);
      workspace.attach(first);
      workspace.attach(second);
      second.dispose();
      await expectLater(
        workspace.prepareClose(timeout: const Duration(seconds: 1)),
        throwsStateError,
      );
      expect(workspace.preparingClose, isFalse);
      expect(first.autoSavePaused, isFalse);
      expect(first.disposed, isFalse);
    },
  );

  test(
    'timer restoration blocks reentrant prepare until all sessions resume',
    () async {
      final workspace = EditorDraftWorkspace(isCurrent: () => true);
      final first = _session(_Control(), 'card-a', isCurrent: () => true);
      final second = _session(_Control(), 'card-b', isCurrent: () => true);
      addTearDown(first.dispose);
      addTearDown(second.dispose);
      workspace.attach(first);
      workspace.attach(second);
      Object? reentryFailure;
      var reentrySucceeded = false;
      first.addListener(() {
        if (!first.autoSavePaused &&
            workspace.preparingClose &&
            reentryFailure == null &&
            !reentrySucceeded) {
          workspace
              .prepareClose(timeout: const Duration(seconds: 1))
              .then<void>(
                (_) => reentrySucceeded = true,
                onError: (Object error) {
                  reentryFailure = error;
                },
              );
        }
      });
      final token = await workspace.prepareClose(
        timeout: const Duration(seconds: 1),
      );
      workspace.cancelClose(token);
      await _tick();
      expect(reentryFailure, isA<StateError>());
      expect(reentrySucceeded, isFalse);
      expect(first.autoSavePaused, isFalse);
      expect(second.autoSavePaused, isFalse);
      expect(workspace.preparingClose, isFalse);
    },
  );
  test(
    'workspace switch during resume leaves remaining old timers paused',
    () async {
      var current = true;
      final workspace = EditorDraftWorkspace(isCurrent: () => current);
      final first = _session(_Control(), 'card-a', isCurrent: () => true);
      final second = _session(_Control(), 'card-b', isCurrent: () => true);
      addTearDown(first.dispose);
      addTearDown(second.dispose);
      workspace.attach(first);
      workspace.attach(second);
      final token = await workspace.prepareClose(
        timeout: const Duration(seconds: 1),
      );
      first.addListener(() {
        if (!first.autoSavePaused) current = false;
      });
      workspace.cancelClose(token);
      expect(first.autoSavePaused, isFalse);
      expect(second.autoSavePaused, isTrue);
      expect(workspace.preparingClose, isFalse);
    },
  );
}
