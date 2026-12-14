part of '../main.dart';

class _VersionedUiIntent {
  _VersionedUiIntent(this.source, this.command, this.position)
    : operation = 'workspace-${newQueryOperationId()}';
  final Idea source;
  final Object command;
  final int position;
  final String operation;
  final Stopwatch elapsed = Stopwatch()..start();
}

extension _StudioMutations on _StudioState {
  bool _acceptContentResult(
    Idea result, {
    required bool remove,
    int? position,
  }) {
    final version = result.contentRevision;
    final known = _knownContentRevisions[result.id];
    if (version != null && known != null && version < known) return false;
    if (version != null) {
      if (widget.workbench case WorkbenchContentRevisionSource source) {
        final latest = source.knownContentRevision(result.id);
        if (latest != null && version < latest) return false;
      }
    }
    if (version != null) _knownContentRevisions[result.id] = version;
    refreshPage(() {
      final index = ideas.indexWhere((item) => item.id == result.id);
      if (remove) {
        if (index >= 0) ideas.removeAt(index);
      } else if (index >= 0) {
        ideas[index] = result;
      } else {
        ideas.insert((position ?? 0).clamp(0, ideas.length), result);
      }
      _contentGeneration++;
    });
    _publishCardProjection();
    return true;
  }

  Future<Idea> _applyVersionedChange(
    Idea idea,
    Object command, {
    int? position,
  }) async {
    final backend = widget.workbench;
    if (idea.contentOwner != null && !identical(idea.contentOwner, backend)) {
      throw const VersionedMutationNotSubmitted();
    }
    if (backend is! WorkbenchMixedContent ||
        !backend!.writable ||
        idea.versioned == null ||
        _pluginBusyOwner != null) {
      throw StateError('Versioned mutation is unavailable');
    }
    final mixed = backend as WorkbenchMixedContent;
    final pending = _pendingVersioned[idea.id];
    if (pending == null) {
      // Only this pre-send branch can safely release an invalid draft.
      if (backend case WorkbenchContentRevisionSource revisions) {
        final known = revisions.knownContentRevision(idea.id);
        if (known != null && known > idea.versioned!.revision) {
          await _refreshAfterEditorClose(backend);
          throw const VersionedMutationNotSubmitted();
        }
      }
      if (command is TaskEditCommand) {
        validateVersionedTaskDraft(idea.versioned!.source, command);
      }
    }
    if (pending != null && !identical(pending.command, command)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l.mainSaveUnknown),
          action: SnackBarAction(
            label: l.mainRetry,
            onPressed: () {
              if (mounted && identical(widget.workbench, backend)) {
                unawaited(
                  versionedChange(
                    pending.source,
                    pending.command,
                    position: position,
                  ).catchError((Object _) => pending.source),
                );
              }
            },
          ),
        ),
      );
      throw StateError('Resolve the original versioned operation first');
    }
    final intent =
        pending ??
        _VersionedUiIntent(
          idea,
          command,
          position ?? ideas.indexWhere((item) => item.id == idea.id),
        );
    _pendingVersioned[idea.id] = intent;
    _pluginBusyOwner = backend;
    try {
      final current = await pendingUiWrites.track(switch (intent.command) {
        final TaskEditCommand task => mixed.applyWorkspaceTask(
          intent.operation,
          intent.source,
          task,
        ),
        final CardEditCommand card => mixed.applyWorkspaceCard(
          intent.operation,
          intent.source,
          card,
        ),
        _ => throw StateError('Unsupported versioned UI operation'),
      });
      if (!mounted || !identical(widget.workbench, backend)) return current;
      _pendingVersioned.remove(idea.id);
      if (!_acceptContentResult(
        current,
        remove: current.contentDeleted,
        position: position,
      )) {
        unawaited(_refreshAfterEditorClose(backend));
        throw const WorkbenchCommittedRefreshFailure('Newer view required');
      }
      if (intent.command case CardEditCommand(kind: CardEditKind.delete)) {
        if (current.contentDeleted) {
          _showVersionedDeleteUndo(
            current,
            backend,
            intent.position,
            intent.elapsed,
          );
        }
      }
      return current;
    } catch (error) {
      final noCommit =
          error is VersionedMutationNoCommit &&
          error.id == intent.source.id &&
          error.operation == intent.operation &&
          error.sourceRevision == intent.source.versioned?.revision;
      if (error is VersionedMutationNoCommit && !noCommit) {
        throw StateError('Uncorrelated versioned no-commit result');
      }
      final locallyUnsent =
          error is VersionedMutationNotSubmitted && pending == null;
      if (mounted &&
          identical(widget.workbench, backend) &&
          (noCommit || locallyUnsent)) {
        _pendingVersioned.remove(idea.id);
        if (noCommit) await _refreshAfterEditorClose(backend);
      }
      if (mounted &&
          identical(widget.workbench, backend) &&
          (!(noCommit || locallyUnsent) || intent.command is CardEditCommand)) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              noCommit || locallyUnsent
                  ? l.mainSaveNotSubmitted
                  : error is WorkbenchCommittedRefreshFailure
                  ? l.mainContentCommittedRefreshFailed
                  : l.mainSaveUnknown,
            ),
            action: noCommit || locallyUnsent
                ? null
                : SnackBarAction(
                    label: l.mainRetry,
                    onPressed: () {
                      if (!mounted || !identical(widget.workbench, backend)) {
                        return;
                      }
                      if (_pendingVersioned[idea.id] == intent) {
                        unawaited(
                          versionedChange(
                            intent.source,
                            intent.command,
                            position: position,
                          ).catchError((Object _) => intent.source),
                        );
                      } else {
                        unawaited(_refreshAfterEditorClose(backend));
                      }
                    },
                  ),
          ),
        );
      }
      rethrow;
    } finally {
      if (identical(_pluginBusyOwner, backend)) _pluginBusyOwner = null;
    }
  }

  void _showVersionedDeleteUndo(
    Idea deleted,
    WorkbenchBackend backend,
    int position,
    Stopwatch elapsed,
  ) {
    // Host uses its own monotonic clock. Starting before dispatch gives a
    // conservative remaining window without comparing unrelated clock epochs.
    final remaining = 8000 - elapsed.elapsedMilliseconds;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(l.mainDeleted(displayTitle(deleted))),
        duration: Duration(milliseconds: remaining > 0 ? remaining : 3000),
        action: remaining <= 0
            ? null
            : SnackBarAction(
                label: l.mainUndo,
                onPressed: () {
                  if (!mounted ||
                      !identical(widget.workbench, backend) ||
                      elapsed.elapsedMilliseconds >= 8000 ||
                      ideas.any((item) => item.id == deleted.id)) {
                    return;
                  }
                  unawaited(
                    pluginChange(
                      PluginAction.restore,
                      deleted,
                      position: position,
                    ),
                  );
                },
              ),
      ),
    );
  }

  Future<Idea?> _applyPluginChange(
    PluginAction action,
    Idea idea, {
    String text = '',
    bool flag = false,
    int? position,
  }) async {
    final backend = widget.workbench;
    if (backend == null ||
        _pluginBusyOwner != null ||
        (idea.contentOwner != null && !identical(idea.contentOwner, backend))) {
      return null;
    }
    if (idea.versioned != null) {
      final Object command = switch (action) {
        PluginAction.favorite => CardEditCommand.setFavorite(flag),
        PluginAction.stage => TaskEditCommand.setStage(text),
        PluginAction.toProject => const CardEditCommand.setCategory(
          '进行中',
          '计划中',
        ),
        PluginAction.delete => const CardEditCommand.delete(),
        PluginAction.restore => const CardEditCommand.restore(),
        _ => throw StateError('Use the typed editor or TaskId action'),
      };
      try {
        return await versionedChange(idea, command, position: position);
      } catch (_) {
        return null;
      }
    }
    _pluginBusyOwner = backend;
    try {
      final result = await pendingUiWrites.track(
        backend.apply(action, idea, text: text, flag: flag),
      );
      if (!mounted || !identical(widget.workbench, backend)) return null;
      final remove = result.contentRevision == null
          ? action == PluginAction.delete
          : result.contentDeleted;
      if (_acceptContentResult(result, remove: remove, position: position)) {
        if (widget.cardAttachmentImport != null) {
          for (final attachment in idea.attachments.where(
            (item) => item.pluginId == null,
          )) {
            unawaited(
              TextureRepository.remove(attachment.source).catchError((_) {}),
            );
          }
        }
        return result;
      }
      if (backend is WorkbenchEditorSupport) {
        unawaited(_refreshAfterEditorClose(backend));
      }
      return null;
    } catch (error) {
      if (mounted && identical(widget.workbench, backend)) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              error is WorkbenchCommittedRefreshFailure
                  ? l.mainContentCommittedRefreshFailed
                  : storageFailureNotice(l, error) ?? l.mainChangeFailed,
            ),
            duration: const Duration(seconds: 30),
            action:
                error is WorkbenchCommittedRefreshFailure ||
                    backend is WorkbenchMutationFailureNeedsRefresh
                ? SnackBarAction(
                    label: l.mainRetry,
                    onPressed: () => _refreshAfterEditorClose(backend),
                  )
                : SnackBarAction(
                    label: l.mainRetry,
                    onPressed: () => pluginChange(
                      action,
                      idea,
                      text: text,
                      flag: flag,
                      position: position,
                    ),
                  ),
          ),
        );
      }
      return null;
    } finally {
      if (identical(_pluginBusyOwner, backend)) _pluginBusyOwner = null;
    }
  }
}
