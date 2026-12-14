part of '../main.dart';

extension _CardDetails on _StudioState {
  Future<void> _showIdea(
    Idea idea, {
    String? initialAction,
    DetachedIdeaDraft? initialDraft,
    CodexProposal? codexDraft,
  }) async {
    final expectedCodexRevision = idea.contentRevision;
    if (initialAction != null && !canChangeCard(idea)) return;
    final backend = widget.workbench;
    void rebindVersionedDialog(
      BuildContext dialogContext,
      StateSetter refresh,
    ) {
      if (!mounted ||
          !dialogContext.mounted ||
          !identical(widget.workbench, backend)) {
        return;
      }
      for (final current in ideas) {
        if (current.id != idea.id ||
            current.versioned?.id != idea.id ||
            (current.contentOwner != null &&
                !identical(current.contentOwner, backend)) ||
            (idea.contentRevision != null &&
                current.contentRevision != null &&
                current.contentRevision! < idea.contentRevision!)) {
          continue;
        }
        refresh(() => idea = current);
        return;
      }
    }

    final action =
        initialAction ??
        await showStudioDialog<String>(
          context: context,
          builder: (dialogContext) => StatefulBuilder(
            builder: (_, refresh) {
              final canDetachCard =
                  _detachedBridge.supportedPlatform && canChangeCard(idea);
              void detachCard([Offset? relPos]) {
                final draft = DetachedIdeaDraft(
                  id: idea.id,
                  isEdit: true,
                  previewMode: true,
                  initialIdea: idea,
                  initialFavorite: idea.favorite,
                  title: idea.title,
                  description: idea.description,
                  category: idea.category,
                  todos: idea.todos.join('\n'),
                  stage: idea.stage,
                  hypothesis: idea.hypothesis,
                  conclusion: idea.conclusion,
                );
                Navigator.pop(dialogContext);
                _openNativeDetachedEditor(draft, relPos: relPos);
              }

              return StudioDialog(
                icon: idea.icon,
                title: displayTitle(idea),
                subtitle: l.mainIdeaDetails,
                width: 520,
                draggable: true,
                resizable: true,
                minWidth: 360,
                maxWidth: 1000,
                minHeight: 300,
                maxHeight: 860,
                headerActions: [
                  if (canDetachCard)
                    IconButton.filledTonal(
                      key: const ValueKey('card-details-detach-window'),
                      tooltip: WorkbenchStrings.of(context).editorDetachTooltip,
                      onPressed: () => detachCard(),
                      icon: const Icon(Icons.open_in_new_rounded, size: 17),
                    ),
                ],
                onDragOutside: canDetachCard
                    ? (offset) => detachCard(offset)
                    : null,
                content: SizedBox(
                  width: double.infinity,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        categoryLabel(idea.category),
                        style: TextStyle(color: p.accent, fontSize: 12),
                      ),
                      const SizedBox(height: 18),
                      IdeaMarkdown(
                        data: displayDescription(idea),
                        attachments: idea.attachments,
                      ),
                      if (idea.attachments.isNotEmpty) ...[
                        const SizedBox(height: 18),
                        Text(
                          l.mainAttachmentCount(idea.attachments.length),
                          style: TextStyle(color: p.accent),
                        ),
                        ...idea.attachments.map(
                          (item) => AttachmentTile(attachment: item),
                        ),
                      ],
                      if (idea.category == '实验') ...[
                        const SizedBox(height: 18),
                        Text(
                          l.mainHypothesis,
                          style: TextStyle(color: p.accent),
                        ),
                        SelectableText(
                          idea.hypothesis.isEmpty
                              ? l.mainNoHypothesis
                              : idea.hypothesis,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          l.mainObservations,
                          style: TextStyle(color: p.accent),
                        ),
                        SelectableText(
                          idea.conclusion.isEmpty
                              ? l.mainAwaitDiscovery
                              : idea.conclusion,
                        ),
                      ],
                      if (idea.versioned != null) ...[
                        const SizedBox(height: 18),
                        DropdownButtonFormField<String>(
                          key: ValueKey(
                            'versioned-category-${idea.id}-${idea.contentRevision}',
                          ),
                          initialValue: idea.category,
                          decoration: InputDecoration(
                            labelText: l.mainCategoryPrompt,
                          ),
                          items: ['灵感', '进行中', '实验']
                              .map(
                                (value) => DropdownMenuItem(
                                  value: value,
                                  child: Text(
                                    value == '灵感'
                                        ? l.mainPageInbox
                                        : value == '进行中'
                                        ? l.mainPageProjects
                                        : l.mainPageLaboratory,
                                  ),
                                ),
                              )
                              .toList(),
                          onChanged: backend?.writable != true
                              ? null
                              : (value) async {
                                  if (!mounted ||
                                      !identical(widget.workbench, backend) ||
                                      value == null ||
                                      value == idea.category) {
                                    return;
                                  }
                                  try {
                                    final updated = await versionedChange(
                                      idea,
                                      CardEditCommand.setCategory(
                                        value,
                                        value == '进行中'
                                            ? '计划中'
                                            : value == '实验'
                                            ? '待验证'
                                            : '待整理',
                                      ),
                                    );
                                    if (mounted &&
                                        dialogContext.mounted &&
                                        identical(widget.workbench, backend)) {
                                      refresh(() => idea = updated);
                                    }
                                  } catch (error) {
                                    if (dialogContext.mounted &&
                                        (error is VersionedMutationNoCommit ||
                                            error
                                                is VersionedMutationNotSubmitted)) {
                                      rebindVersionedDialog(
                                        dialogContext,
                                        refresh,
                                      );
                                    }
                                  }
                                },
                        ),
                        VersionedTaskPanel(
                          key: ValueKey('versioned-tasks-${idea.id}'),
                          view: idea.versioned!,
                          writable: backend?.writable == true,
                          busy: _pluginBusyOwner != null,
                          onCommand: (command) async {
                            if (!mounted ||
                                !identical(widget.workbench, backend)) {
                              throw const VersionedMutationNotSubmitted();
                            }
                            try {
                              final updated = await versionedChange(
                                idea,
                                command,
                              );
                              if (mounted &&
                                  dialogContext.mounted &&
                                  identical(widget.workbench, backend)) {
                                refresh(() => idea = updated);
                              }
                            } catch (error) {
                              if (dialogContext.mounted &&
                                  (error is VersionedMutationNoCommit ||
                                      error is VersionedMutationNotSubmitted)) {
                                rebindVersionedDialog(dialogContext, refresh);
                              }
                              rethrow;
                            }
                          },
                        ),
                      ],
                      if (idea.todos.isNotEmpty) ...[
                        const SizedBox(height: 22),
                        Text(
                          l.mainProgress(
                            idea.legacyCompletedCount,
                            idea.todos.length,
                          ),
                          style: TextStyle(color: p.accent, fontSize: 11),
                        ),
                        const SizedBox(height: 8),
                        ...idea.todos.map(
                          (todo) => LittleTask(
                            canChange: () => canChangeCard(idea),
                            title: displayTodo(idea, todo),
                            done: idea.completed.contains(todo),
                            onChanged: (done) async {
                              if (idea.todos
                                          .where((value) => value == todo)
                                          .length >
                                      1 &&
                                  !await confirmLegacyTodoChange(
                                    l.mainLegacyTodoGroup(todo),
                                  )) {
                                return;
                              }
                              if (!mounted ||
                                  !dialogContext.mounted ||
                                  !identical(widget.workbench, backend)) {
                                return;
                              }
                              if (widget.workbench != null) {
                                final updated = await pluginChange(
                                  PluginAction.todo,
                                  idea,
                                  text: todo,
                                  flag: done,
                                );
                                if (updated != null && dialogContext.mounted) {
                                  refresh(() => idea = updated);
                                }
                                return;
                              }
                              refreshPage(() {
                                if (done) {
                                  idea.completed.add(todo);
                                } else {
                                  idea.completed.remove(todo);
                                }
                              });
                              refresh(() {});
                              persist();
                            },
                          ),
                        ),
                      ],
                      if (_canUpgradeChecklist(idea))
                        TextButton(
                          key: const ValueKey('upgrade-checklist'),
                          onPressed: () =>
                              Navigator.pop(dialogContext, 'upgrade'),
                          child: Text(
                            Localizations.localeOf(context).languageCode == 'zh'
                                ? '升级任务清单'
                                : 'Upgrade checklist',
                          ),
                        ),
                      _buildCardScheduleSection(idea),
                    ],
                  ),
                ),
                actions: [
                  if (canUseCodexCards && !idea.contentDeleted)
                    TextButton(
                      key: const ValueKey('card-codex'),
                      onPressed: () => Navigator.pop(dialogContext, 'codex'),
                      child: Text(
                        Localizations.localeOf(context).languageCode == 'zh'
                            ? '问 Codex'
                            : 'Ask Codex',
                      ),
                    ),
                  TextButton(
                    onPressed: () => Navigator.pop(dialogContext, 'delete'),
                    child: Text(
                      l.mainDelete,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(dialogContext, 'edit'),
                    child: Text(l.mainEdit),
                  ),
                  FilledButton.tonal(
                    onPressed: () => Navigator.pop(dialogContext),
                    child: Text(l.mainDone),
                  ),
                ],
              );
            },
          ),
        );
    if (!mounted || !identical(widget.workbench, backend)) return;
    if (action == 'codex') {
      await openCodexCard(idea);
      return;
    }
    if (action == 'upgrade') {
      await _upgradeChecklist(idea);
      return;
    }
    if (action == 'edit') {
      WorkbenchEditorSession? editor;
      EditorDraftOwner? draftOwner;
      late final bool autofocusTitle;
      try {
        final draftRuntime = _draftRuntimeFor(backend);
        draftOwner = draftRuntime?.retainedEditorDraft(idea.id);
        autofocusTitle = draftOwner == null;
        if (codexDraft != null && draftOwner != null) {
          throw StateError('An existing draft needs review');
        }
        if (draftOwner != null) {
          editor = draftOwner.editor;
          idea = draftOwner.baseline ?? idea;
        } else if (idea.versioned != null) {
          if (backend is! WorkbenchVersionedContent ||
              backend is! WorkbenchVersionedEditorSupport ||
              backend is! WorkbenchMixedContent ||
              !backend!.writable) {
            throw StateError('Versioned editor unavailable');
          }
          final record = await (backend as WorkbenchVersionedContent)
              .versionedContent
              .read(idea.id);
          idea = await (backend as WorkbenchMixedContent).workspaceRecord(
            record,
          );
          final session = await (backend as WorkbenchVersionedEditorSupport)
              .openVersionedEditor(
                idea.id,
                expectedRevision: idea.contentRevision,
              );
          editor = VersionedWorkbenchEditorAdapter(
            session,
            idea.versioned!,
            (backend as WorkbenchMixedContent).workspaceRecord,
            isCurrent: () => mounted && identical(widget.workbench, backend),
            reopen: (confirmed) =>
                _openConfirmedVersionedEditor(backend, confirmed),
            deferRecoveryAcknowledgement: draftRuntime != null,
          );
        } else {
          editor = await _openEditor(idea.id, false);
        }
        if (codexDraft != null &&
            (editor is! WorkbenchEditorOperationIdentity ||
                (editor as WorkbenchEditorOperationIdentity).sourceRevision !=
                    expectedCodexRevision)) {
          throw StateError('The reviewed card revision changed');
        }
        draftOwner ??= await _retainEditorDraft(
          backend,
          editor,
          idea: idea,
          category: idea.category,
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
      final edited = await showStudioDialog<Idea>(
        context: context,
        builder: (_) => NewIdeaDialog(
          initialIdea: idea,
          importAttachment: widget.cardAttachmentImport,
          initialDraft: initialDraft,
          editor: editor,
          draftOwner: draftOwner,
          autofocusTitle: autofocusTitle,
          codexDraft: codexDraft,
          draftRuntime: _draftRuntimeFor(backend),
          isCurrent: () => mounted && identical(widget.workbench, backend),
          plugin: widget.workbench?.studio,
          onDetachToNative: _detachedBridge.supportedPlatform
              ? (draft, relPos) =>
                    _openNativeDetachedEditor(draft, relPos: relPos)
              : null,
        ),
      );
      if (!mounted || !identical(widget.workbench, backend)) return;
      if (edited == null) {
        if (editor != null) await _refreshAfterEditorClose(backend);
        return;
      }
      if (editor != null) {
        _acceptEditorResult(edited, backend);
        return;
      }
      if (backend != null) {
        await pluginChange(PluginAction.edit, edited);
        return;
      }
      refreshPage(() {
        final index = ideas.indexWhere((item) => item.id == idea.id);
        if (index >= 0) ideas[index] = edited;
      });
      persist();
    } else if (action == 'delete') {
      if (idea.versioned != null) {
        await pluginChange(PluginAction.delete, idea);
        return; // Typed success, including original-operation retries, owns Undo.
      }
      final index = ideas.indexOf(idea);
      if (backend != null) {
        final deleted = await pluginChange(PluginAction.delete, idea);
        if (deleted == null ||
            !mounted ||
            !identical(widget.workbench, backend) ||
            (deleted.contentRevision != null && !deleted.contentDeleted)) {
          return;
        }
        idea = deleted;
      } else {
        refreshPage(() => ideas.remove(idea));
        persist();
      }
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l.mainDeleted(displayTitle(idea))),
          duration: const Duration(seconds: 8),
          action: SnackBarAction(
            label: l.mainUndo,
            onPressed: () {
              if (!mounted ||
                  !identical(widget.workbench, backend) ||
                  ideas.any((item) => item.id == idea.id)) {
                return;
              }
              if (backend != null) {
                pluginChange(PluginAction.restore, idea, position: index);
                return;
              }
              refreshPage(
                () => ideas.insert(index.clamp(0, ideas.length), idea),
              );
              persist();
            },
          ),
        ),
      );
    }
  }
}
