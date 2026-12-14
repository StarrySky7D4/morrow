part of '../main.dart';

extension _DetachedEditor on _StudioState {
  void _openNativeDetachedEditor(DetachedIdeaDraft draft, {Offset? relPos}) {
    if (!_detachedBridge.supportedPlatform) return;
    _detachedEditors[draft.id] = draft;
    _detachedEditorPinned[draft.id] = _detachedEditorPinned[draft.id] ?? true;
    final theme = _detachedTheme();
    unawaited(
      _detachedBridge.openEditor(
        id: draft.id,
        windowTitle: draft.isEdit ? l.mainEditIdeaTitle : l.mainNewIdeaTitle,
        title: draft.title,
        description: draft.description,
        category: draft.category,
        todos: draft.todos,
        pinned: _detachedEditorPinned[draft.id] ?? true,
        dark: theme.dark,
        accentArgb: theme.accentArgb,
        bgArgb: theme.bgArgb,
        theme: theme,
        previewMode: draft.previewMode,
        relX: relPos?.dx.round(),
        relY: relPos?.dy.round(),
      ),
    );
  }

  void _handleDetachedEditorAction(
    String id,
    String action,
    DetachedEditorPayload payload,
  ) {
    if (!mounted) return;
    final draft = _detachedEditors[id];
    if (action == 'close') {
      _detachedEditors.remove(id);
      _detachedEditorPinned.remove(id);
      unawaited(_detachedBridge.close(id));
      return;
    }
    if (draft == null) return;
    final updated = draft.copyWith(
      title: payload.title,
      description: payload.description,
      category: payload.category,
      todos: payload.todos,
    );
    if (action == 'togglePin') {
      final nextPin = !(_detachedEditorPinned[id] ?? true);
      _detachedEditorPinned[id] = nextPin;
      _detachedEditors[id] = updated;
      final theme = _detachedTheme();
      unawaited(
        _detachedBridge.openEditor(
          id: id,
          windowTitle: updated.isEdit
              ? l.mainEditIdeaTitle
              : l.mainNewIdeaTitle,
          title: updated.title,
          description: updated.description,
          category: updated.category,
          todos: updated.todos,
          pinned: nextPin,
          dark: theme.dark,
          accentArgb: theme.accentArgb,
          bgArgb: theme.bgArgb,
          theme: theme,
          previewMode: updated.previewMode,
        ),
      );
      return;
    }
    if (action == 'dock') {
      _detachedEditors.remove(id);
      _detachedEditorPinned.remove(id);
      unawaited(_detachedBridge.close(id));
      if (updated.isEdit && updated.initialIdea != null) {
        unawaited(
          openIdea(
            updated.initialIdea!,
            initialAction: 'edit',
            initialDraft: updated,
          ),
        );
      } else {
        unawaited(createIdea(initialDraft: updated));
      }
      return;
    }
    if (action == 'save') {
      _detachedEditors.remove(id);
      _detachedEditorPinned.remove(id);
      unawaited(_detachedBridge.close(id));
      unawaited(_saveDetachedDraft(updated));
    }
  }

  Future<void> _saveDetachedDraft(DetachedIdeaDraft draft) async {
    final backend = widget.workbench;
    final baseline = draft.initialIdea;
    final cleanTitle = draft.title.trim().isEmpty
        ? l.mainNewIdeaTitle
        : draft.title.trim();
    final cleanDesc = draft.description.trim().isEmpty
        ? '从一个小小的念头开始。'
        : draft.description.trim();
    final todoList = draft.todos
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toSet()
        .toList();
    final idea = Idea(
      cleanTitle,
      cleanDesc,
      draft.category,
      baseline?.icon ?? Icons.auto_awesome_outlined,
      baseline?.color ?? const Color(0xFF9D87D4),
      attachments: List.of(baseline?.attachments ?? const []),
      stage: draft.stage,
      hypothesis: draft.hypothesis,
      conclusion: draft.conclusion,
      id: draft.id,
      versioned: baseline?.versioned,
      contentOwner: baseline?.contentOwner,
      contentRevision: baseline?.contentRevision,
      favorite: baseline?.favorite ?? draft.initialFavorite,
      time: baseline?.time ?? '刚刚',
      todos: todoList,
      completed: (baseline?.completed ?? <String>{}).intersection(
        todoList.toSet(),
      ),
    );
    if (backend == null) {
      refreshPage(() {
        final idx = ideas.indexWhere((item) => item.id == idea.id);
        if (idx >= 0) {
          ideas[idx] = idea;
        } else {
          ideas.insert(0, idea);
        }
        filter = GeneralFilter.all;
        query = '';
        search.clear();
      });
      persist();
    } else {
      try {
        final retained = backend is WorkbenchEditorDraftRuntime
            ? (backend as WorkbenchEditorDraftRuntime).retainedEditorDraft(
                idea.id,
              )
            : null;
        if (retained != null) {
          final saved = await pendingUiWrites.track(
            retained.editor.save(
              idea,
              EditorFields(
                title: cleanTitle,
                description: cleanDesc,
                hypothesis: draft.hypothesis,
                conclusion: draft.conclusion,
                todos: draft.todos,
              ),
            ),
          );
          if (mounted && identical(widget.workbench, backend)) {
            _acceptEditorResult(saved, backend);
          }
        } else if (baseline?.versioned != null &&
            backend is WorkbenchVersionedEditorSupport &&
            backend is WorkbenchMixedContent) {
          WorkbenchEditorSession? editor;
          try {
            final session = await (backend as WorkbenchVersionedEditorSupport)
                .openVersionedEditor(
                  idea.id,
                  expectedRevision: idea.contentRevision,
                );
            editor = VersionedWorkbenchEditorAdapter(
              session,
              baseline!.versioned!,
              (backend as WorkbenchMixedContent).workspaceRecord,
              isCurrent: () => mounted && identical(widget.workbench, backend),
              reopen: (confirmed) =>
                  _openConfirmedVersionedEditor(backend, confirmed),
            );
            final saved = await pendingUiWrites.track(
              editor.save(
                idea,
                EditorFields(
                  title: cleanTitle,
                  description: cleanDesc,
                  hypothesis: draft.hypothesis,
                  conclusion: draft.conclusion,
                  todos: draft.todos,
                ),
              ),
            );
            if (mounted && identical(widget.workbench, backend)) {
              _acceptEditorResult(saved, backend);
            }
          } finally {
            await editor?.close().catchError((_) {});
          }
        } else {
          WorkbenchEditorSession? editor;
          try {
            editor = await _openEditor(idea.id, !draft.isEdit);
            if (editor != null) {
              final saved = await pendingUiWrites.track(
                editor.save(
                  idea,
                  EditorFields(
                    title: cleanTitle,
                    description: cleanDesc,
                    hypothesis: draft.hypothesis,
                    conclusion: draft.conclusion,
                    todos: draft.todos,
                  ),
                ),
              );
              if (mounted && identical(widget.workbench, backend)) {
                _acceptEditorResult(saved, backend);
              }
            } else {
              await pluginChange(
                draft.isEdit ? PluginAction.edit : PluginAction.create,
                idea,
              );
            }
          } finally {
            await editor?.close().catchError((_) {});
          }
        }
      } catch (_) {
        if (!mounted) return;
        _footerReminders.post(
          FooterAlert(
            id: 'detached-save-err-${DateTime.now().microsecondsSinceEpoch}',
            badge: l.mainSaveNotSubmitted,
            message: cleanTitle,
            linkedCardId: idea.id,
            createdAt: DateTime.now(),
          ),
        );
        return;
      }
    }
    if (!mounted) return;
    _footerReminders.post(
      FooterAlert(
        id: 'detached-save-${DateTime.now().microsecondsSinceEpoch}',
        badge: l.mainSaveIdea,
        message: cleanTitle,
        linkedCardId: idea.id,
        createdAt: DateTime.now(),
      ),
    );
  }
}
