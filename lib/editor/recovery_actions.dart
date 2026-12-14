part of '../main.dart';

extension _RecoveryActions on _StudioState {
  void _dismissDraftHandoffRoute() {
    final journal = _draftJournalRoute;
    _draftJournalRoute = null;
    if (journal != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (journal.isActive) journal.navigator?.removeRoute(journal);
      });
    }
    final route = _draftHandoffRoute;
    _draftHandoffRoute = null;
    if (route == null) return;
    // Navigation can be locked while Studio updates/disposes. Remove only our
    // owned route after this frame, never pop an unrelated new-workspace page.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (route.isActive) route.navigator?.removeRoute(route);
    });
  }

  Future<void> reviewDraftHandoffRecovery() async {
    final backend = widget.workbench;
    if (backend is! WorkbenchEditorDraftHandoffProposalSupport) return;
    bool current() => mounted && identical(widget.workbench, backend);
    bool canWrite() => current() && backend!.writable;
    final coordinator = _draftHandoffRecovery ??= EditorDraftHandoffCoordinator(
      (backend as WorkbenchEditorDraftHandoffProposalSupport)
          .editorDraftHandoffProposals,
      isCurrent: current,
      canWrite: canWrite,
      beforeAction: (record, action) async {
        if (backend is! WorkbenchPluginControl) {
          throw StateError('Current plugin state is unavailable');
        }
        final plugin = await (backend as WorkbenchPluginControl).pluginState();
        if (!canWrite() || !plugin.writable) {
          throw StateError('Draft recovery workspace permission changed');
        }
        // Cancellation/retirement release host-owned draft state; they do not
        // require executing an installed plugin or replaying business content.
        if (action == EditorDraftHandoffAction.complete) {
          if (!plugin.enabled ||
              !plugin.approved ||
              !plugin.available ||
              backend is! WorkbenchVersionedContent) {
            throw StateError('Draft recovery source plugin is unavailable');
          }
          final source = await (backend as WorkbenchVersionedContent)
              .versionedContent
              .read(record.summary.cardId);
          if (!canWrite() ||
              source.deleted ||
              source.revision !=
                  record.proposal.handoff.request.sourceRevision) {
            throw StateError('Draft recovery source changed');
          }
        }
      },
    );
    if (identical(_draftHandoffDialogOwner, coordinator)) return;
    _draftHandoffDialogOwner = coordinator;
    final route = DialogRoute<void>(
      context: context,
      builder: (_) => EditorDraftHandoffRecoveryDialog(
        coordinator: coordinator,
        isCurrent: current,
        canWrite: canWrite,
      ),
    );
    _draftHandoffRoute = route;
    try {
      await Navigator.of(context, rootNavigator: true).push(route);
    } finally {
      if (identical(_draftHandoffRoute, route)) _draftHandoffRoute = null;
      if (identical(_draftHandoffDialogOwner, coordinator)) {
        _draftHandoffDialogOwner = null;
      }
    }
  }

  Future<void> reviewDraftJournal() async {
    final backend = widget.workbench;
    if (backend is! WorkbenchEditorDraftRecovery ||
        _draftJournalRoute != null) {
      return;
    }
    final runtime = backend as WorkbenchEditorDraftRecovery;
    bool current() => mounted && identical(widget.workbench, backend);
    final route = DialogRoute<EditorDraftReview>(
      context: context,
      builder: (_) =>
          EditorDraftRecoveryDialog(runtime: runtime, isCurrent: current),
    );
    _draftJournalRoute = route;
    final review = await Navigator.of(context, rootNavigator: true).push(route);
    if (identical(_draftJournalRoute, route)) _draftJournalRoute = null;
    if (review == null || !mounted || !current()) return;
    EditorDraftOwner? retained;
    if (backend is WorkbenchEditorDraftRuntime) {
      try {
        final original = (backend as WorkbenchEditorDraftRuntime)
            .retainedEditorDraft(review.record.request.cardId);
        if (original?.session.draftId == review.record.request.draftId) {
          retained = original;
        }
      } catch (_) {
        // Inspection/export remain available when a live view cannot attach.
      }
    }
    final action =
        retained == null && backend is WorkbenchEditorDraftResumeSupport
        ? (backend as WorkbenchEditorDraftResumeSupport).draftResumeAction(
            review,
          )
        : null;
    final editor = DialogRoute<bool>(
      context: context,
      builder: (_) => NewIdeaDialog(
        savedDraft: review,
        recoveryRuntime: runtime,
        canResumeSavedDraft: retained != null || action != null,
        inspectSavedDraftResume: action?.inspectOnly == true,
        isCurrent: current,
      ),
    );
    _draftJournalRoute = editor;
    bool? resume;
    try {
      resume = await Navigator.of(context, rootNavigator: true).push(editor);
    } finally {
      if (identical(_draftJournalRoute, editor)) _draftJournalRoute = null;
    }
    if (resume != true || !mounted || !current()) return;
    if (retained == null && action == null) return;
    final drafts = backend as WorkbenchEditorDraftRuntime;
    try {
      final owner = retained ?? await action!.run();
      if (!mounted || !current()) return;
      if (!identical(drafts.retainedEditorDraft(owner.session.cardId), owner)) {
        throw StateError('Original live draft owner changed');
      }
      final live = DialogRoute<Idea>(
        context: context,
        builder: (_) => NewIdeaDialog(
          initialIdea: owner.baseline,
          editor: owner.editor,
          draftOwner: owner,
          draftRuntime: drafts,
          autofocusTitle: false,
          isCurrent: current,
        ),
      );
      _draftJournalRoute = live;
      final result = await Navigator.of(
        context,
        rootNavigator: true,
      ).push(live);
      if (identical(_draftJournalRoute, live)) _draftJournalRoute = null;
      if (!current()) return;
      if (result != null) _acceptEditorResult(result, backend);
      await _refreshAfterEditorClose(backend);
    } catch (error) {
      _editorOpenError(error);
    }
  }

  Future<void> reviewDraftImportRecovery() async {
    final backend = widget.workbench;
    if (backend is! WorkbenchEditorDraftImportSupport) return;
    bool current() => mounted && identical(widget.workbench, backend);
    final coordinator = EditorDraftImportDecisionCoordinator(
      (backend as WorkbenchEditorDraftImportSupport).editorDraftImports,
      isCurrent: current,
    );
    try {
      await showDialog<void>(
        context: context,
        builder: (_) => EditorDraftImportRecoveryDialog(
          coordinator: coordinator,
          writable: backend!.writable,
          isCurrent: current,
        ),
      );
    } finally {
      coordinator.dispose();
    }
  }

  Future<void> reviewEditorRecovery() async {
    final backend = widget.workbench;
    if (backend is! WorkbenchEditorRecovery ||
        backend is! WorkbenchVersionedContent ||
        backend is! WorkbenchMixedContent) {
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (_) => EditorRecoveryDialog(
        control: backend as WorkbenchEditorRecovery,
        isCurrent: () => mounted && identical(widget.workbench, backend),
        writable: backend!.writable,
        presentCurrent: (id) async {
          if (!mounted || !identical(widget.workbench, backend)) {
            throw StateError('Workspace changed');
          }
          final record = await (backend as WorkbenchVersionedContent)
              .versionedContent
              .read(id);
          final current = await (backend as WorkbenchMixedContent)
              .workspaceRecord(record);
          if (!mounted || !identical(widget.workbench, backend)) {
            throw StateError('Workspace changed');
          }
          if (!_acceptContentResult(current, remove: current.contentDeleted)) {
            throw StateError('Current view changed');
          }
        },
      ),
    );
  }
}
