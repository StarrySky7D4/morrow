part of '../main.dart';

extension _CardSessions on _StudioState {
  bool _acceptEditorResult(Idea result, WorkbenchBackend? backend) {
    if (!mounted || !identical(widget.workbench, backend)) return false;
    final accepted = _acceptContentResult(
      result,
      remove: result.contentDeleted,
    );
    if (!accepted && backend is WorkbenchEditorSupport) {
      unawaited(_refreshAfterEditorClose(backend));
    }
    return accepted;
  }

  Future<WorkbenchEditorSession?> _openEditor(String id, bool create) async {
    final backend = widget.workbench;
    if (backend case WorkbenchEditorSupport editor) {
      return editor.openEditor(id, create: create);
    }
    return null;
  }

  WorkbenchEditorDraftRuntime? _draftRuntimeFor(WorkbenchBackend? backend) {
    return backend is WorkbenchEditorDraftRuntime
        ? backend as WorkbenchEditorDraftRuntime
        : null;
  }

  Future<EditorDraftOwner?> _retainEditorDraft(
    WorkbenchBackend? backend,
    WorkbenchEditorSession? editor, {
    Idea? idea,
    required String category,
  }) async {
    final runtime = _draftRuntimeFor(backend);
    if (runtime == null || editor == null) return null;
    EditorDraftTextValue raw(String value) => EditorDraftTextValue(
      text: value,
      selectionBase: -1,
      selectionExtent: -1,
      affinity: 1,
      directional: false,
      composingStart: -1,
      composingEnd: -1,
    );
    return runtime.createEditorDraftOwner(
      editor: editor,
      create: idea == null,
      attachments: idea?.attachments ?? const [],
      initial: EditorDraftSnapshot(
        values: EditorDraftValues(
          title: raw(idea?.title ?? ''),
          description: raw(idea?.description ?? ''),
          hypothesis: raw(idea?.hypothesis ?? ''),
          conclusion: raw(idea?.conclusion ?? ''),
          todos: raw(idea?.todos.join('\n') ?? ''),
          category: idea?.category ?? category,
          stage:
              idea?.stage ??
              (category == '进行中'
                  ? '推进中'
                  : category == '实验'
                  ? '待验证'
                  : '待整理'),
        ),
        assets: const [],
      ),
    );
  }

  Future<WorkbenchEditorSession> _openConfirmedVersionedEditor(
    WorkbenchBackend backend,
    Idea confirmed,
  ) async {
    bool current() => mounted && identical(widget.workbench, backend);
    if (!current() ||
        !backend.writable ||
        backend is! WorkbenchVersionedContent ||
        backend is! WorkbenchVersionedEditorSupport ||
        backend is! WorkbenchMixedContent ||
        confirmed.contentRevision == null ||
        confirmed.contentDeleted) {
      throw StateError('Confirmed editor is no longer available');
    }
    final record = await (backend as WorkbenchVersionedContent).versionedContent
        .read(confirmed.id);
    if (!current() ||
        record.revision != confirmed.contentRevision ||
        record.formatVersion != 2 ||
        record.deleted) {
      throw StateError('Confirmed editor baseline changed');
    }
    final view = await (backend as WorkbenchMixedContent).workspaceRecord(
      record,
    );
    if (!current() || view.contentRevision != confirmed.contentRevision) {
      throw StateError('Confirmed editor presentation changed');
    }
    final session = await (backend as WorkbenchVersionedEditorSupport)
        .openVersionedEditor(
          confirmed.id,
          expectedRevision: confirmed.contentRevision,
        );
    if (!current()) {
      await session.close();
      throw StateError('Editor workspace changed');
    }
    return VersionedWorkbenchEditorAdapter(
      session,
      view.versioned!,
      (backend as WorkbenchMixedContent).workspaceRecord,
      isCurrent: current,
      reopen: (next) => _openConfirmedVersionedEditor(backend, next),
    );
  }

  void _editorOpenError(Object error) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(l.mainEditorUnavailable)));
    }
  }

  Future<void> _refreshAfterEditorClose(
    WorkbenchBackend? backend, {
    bool showFailure = true,
  }) async {
    if (backend case WorkbenchEditorSupport editor) {
      try {
        for (var attempt = 0; attempt < 3; attempt++) {
          final generation = _contentGeneration;
          final current = await editor.refreshEditorContent();
          if (!mounted || !identical(widget.workbench, backend)) return;
          final currentIds = current.map((item) => item.id).toSet();
          final WorkbenchContentRevisionSource? source =
              backend is WorkbenchContentRevisionSource
              ? backend as WorkbenchContentRevisionSource
              : null;
          if (generation != _contentGeneration ||
              (source != null &&
                  source.knownContentIds().any((id) {
                    final deleted = source.knownContentDeleted(id);
                    return deleted == true
                        ? currentIds.contains(id)
                        : !currentIds.contains(id);
                  })) ||
              current.any((item) {
                final known = _knownContentRevisions[item.id];
                final latest = source?.knownContentRevision(item.id);
                final minimum =
                    latest != null && (known == null || latest > known)
                    ? latest
                    : known;
                return minimum != null &&
                    item.contentRevision != null &&
                    item.contentRevision! < minimum;
              })) {
            continue;
          }
          if (_sameContent(current)) return;
          refreshPage(() {
            ideas
              ..clear()
              ..addAll(current);
            for (final item in current) {
              if (item.contentRevision case final version?) {
                _knownContentRevisions[item.id] = version;
              }
            }
            _contentGeneration++;
          });
          _publishCardProjection();
          return;
        }
        throw StateError('Current content changed during refresh');
      } catch (_) {
        if (showFailure && mounted && identical(widget.workbench, backend)) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(l.mainEditorClosedUnknown)));
        }
      }
    }
  }

  bool _sameContent(List<Idea> current) {
    if (current.length != ideas.length) return false;
    for (var i = 0; i < current.length; i++) {
      final a = ideas[i], b = current[i];
      // Native content revisions cover tasks/assets too. Legacy backends without
      // revisions deliberately take the existing full refresh path.
      if (a.contentRevision == null ||
          a.contentRevision != b.contentRevision ||
          a.id != b.id ||
          a.contentDeleted != b.contentDeleted ||
          a.title != b.title ||
          a.description != b.description ||
          a.category != b.category ||
          a.stage != b.stage ||
          a.favorite != b.favorite ||
          a.versioned?.projectedStage != b.versioned?.projectedStage) {
        return false;
      }
    }
    return true;
  }

  Future<void> createIdea({
    DetachedIdeaDraft? initialDraft,
    CodexProposal? codexDraft,
    String? codexTitle,
  }) async {
    final backend = widget.workbench;
    final target = initialDraft?.id ?? Idea.nextId();
    WorkbenchEditorSession? editor;
    EditorDraftOwner? draftOwner;
    final category =
        initialDraft?.category ??
        switch (section) {
          WorkbenchPage.projects => '进行中',
          WorkbenchPage.laboratory => '实验',
          _ => '灵感',
        };
    try {
      editor = await _openEditor(target, true);
      draftOwner = await _retainEditorDraft(
        backend,
        editor,
        category: category,
      );
    } catch (error) {
      if (draftOwner == null) await editor?.close();
      _editorOpenError(error);
      return;
    }
    if (!mounted || !identical(widget.workbench, backend)) {
      if (draftOwner == null) await editor?.close();
      return;
    }
    final result = await showStudioDialog<Idea>(
      context: context,
      builder: (_) => NewIdeaDialog(
        targetId: target,
        importAttachment: widget.cardAttachmentImport,
        codexDraft: codexDraft,
        codexTitle: codexTitle,
        initialDraft: initialDraft,
        editor: editor,
        draftOwner: draftOwner,
        draftRuntime: _draftRuntimeFor(backend),
        isCurrent: () => mounted && identical(widget.workbench, backend),
        initialFavorite:
            initialDraft?.initialFavorite ?? section == WorkbenchPage.favorites,
        plugin: widget.workbench?.studio,
        initialCategory: category,
        onDetachToNative: _detachedBridge.supportedPlatform
            ? (draft, relPos) =>
                  _openNativeDetachedEditor(draft, relPos: relPos)
            : null,
      ),
    );
    if (!mounted || !identical(widget.workbench, backend)) return;
    if (result == null) {
      if (editor != null) await _refreshAfterEditorClose(backend);
      return;
    }
    if (editor != null) {
      if (!_acceptEditorResult(result, backend)) return;
      refreshPage(() {
        filter = GeneralFilter.all;
        query = '';
        search.clear();
      });
      return;
    }
    if (backend != null) {
      if (section == WorkbenchPage.favorites) result.favorite = true;
      final saved = await pluginChange(PluginAction.create, result);
      if (saved != null && mounted && identical(widget.workbench, backend)) {
        refreshPage(() {
          filter = GeneralFilter.all;
          query = '';
          search.clear();
        });
      }
      return;
    }
    refreshPage(() {
      ideas.insert(0, result);
      if (section == WorkbenchPage.favorites) result.favorite = true;
      filter = GeneralFilter.all;
      query = '';
      search.clear();
    });
    persist();
  }
}
