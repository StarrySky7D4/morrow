part of '../main.dart';

extension _StudioCodexCards on _StudioState {
  bool get canUseCodexCards =>
      widget.workbench?.writable == true &&
      widget.workbench is ExternalPluginControl &&
      widget.workbench is WorkbenchEndpointControl &&
      widget.workbench is WorkbenchIoTaskControl &&
      widget.workbench is WorkbenchEditorSupport &&
      widget.workbench is WorkbenchCodexBundle &&
      (widget.workbench as WorkbenchCodexBundle).bundledCodexPackage(
            'codex-assist',
          ) !=
          null;

  Future<void> openCodexCard([Idea? initial]) async {
    final backend = widget.workbench;
    if (!canUseCodexCards || backend == null) return;
    bool current() =>
        mounted && identical(widget.workbench, backend) && backend.writable;
    Idea findCard(String id) {
      if (!current()) throw StateError('Card workspace closed');
      return ideas.singleWhere(
        (i) =>
            i.id == id &&
            !i.contentDeleted &&
            (i.contentOwner == null || identical(i.contentOwner, backend)),
      );
    }

    CodexCardSource source(String id) {
      final i = findCard(id);
      final rows = i.versioned?.tasks;
      final tasks = rows == null
          ? [for (final s in i.todos) (s, i.completed.contains(s))]
          : [
              for (final t in rows)
                (
                  t.text,
                  switch (t) {
                    IdentifiedIdeaTaskView v => switch (v.completion) {
                      VersionedTaskCompletion.complete => true,
                      VersionedTaskCompletion.incomplete => false,
                      VersionedTaskCompletion.legacyAmbiguous => null,
                    },
                    LegacyIdeaTaskView v => v.completedByName,
                  },
                ),
            ];
      return CodexCardSource(
        i.id,
        i.title,
        i.description,
        i.category,
        i.stage,
        i.contentRevision,
        tasks,
        versioned: i.versioned != null,
      );
    }

    final service = CodexAssist(
      backend as ExternalPluginControl,
      backend as WorkbenchEndpointControl,
      backend as WorkbenchIoTaskControl,
      isCurrent: current,
      bundlePath: (backend as WorkbenchCodexBundle).bundledCodexPackage,
    );
    final choice = await showDialog<CodexDraftChoice>(
      context: context,
      builder: (_) => CodexAssistCard(
        assist: service,
        titles: {
          for (final i in ideas)
            if (!i.contentDeleted) i.id: i.title,
        },
        initialCard: initial?.id,
        libraryDirectory: widget.libraryDirectory,
        readSelection: source,
        credentials: backend is WorkbenchCredentialControl
            ? backend as WorkbenchCredentialControl
            : null,
      ),
    );
    if (!mounted || choice == null || !current()) return;
    if (choice.create) {
      await createIdea(
        codexDraft: choice.proposal,
        codexTitle: choice.source.title,
      );
      return;
    }
    try {
      final i = findCard(choice.source.id);
      if (i.contentRevision != choice.source.revision ||
          i.description != choice.source.body ||
          (backend is WorkbenchEditorDraftRuntime &&
              (backend as WorkbenchEditorDraftRuntime).retainedEditorDraft(
                    i.id,
                  ) !=
                  null)) {
        throw StateError(
          Localizations.localeOf(context).languageCode == 'zh'
              ? '原卡或已有草稿已变更，请重新审阅。'
              : 'The original card or draft changed. Review it again.',
        );
      }
      await openIdea(i, initialAction: 'edit', codexDraft: choice.proposal);
    } catch (e) {
      if (current()) _editorOpenError(e);
    }
  }
}
