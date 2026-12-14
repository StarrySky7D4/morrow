part of '../main.dart';

extension _DraftActions on _NewIdeaDialogState {
  Future<void> _retireSavedDraft() async {
    final review = widget.savedDraft;
    final runtime = widget.recoveryRuntime;
    if (review == null ||
        runtime is! WorkbenchEditorDraftMaintenance ||
        importing ||
        saving ||
        !(widget.isCurrent?.call() ?? true)) {
      return;
    }
    final maintenance = runtime as WorkbenchEditorDraftMaintenance;
    try {
      final attempt = _journalRetirement ??= maintenance.retirementFor(review);
      if (!attempt.dispatched) {
        final approved = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(l.mainDraftJournalRetire),
            content: Text(l.mainDraftJournalRetireConfirm),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: Text(l.mainNotNow),
              ),
              FilledButton(
                key: const ValueKey('idea-confirm-retire-draft'),
                onPressed: () => Navigator.pop(context, true),
                child: Text(l.mainDraftJournalRetire),
              ),
            ],
          ),
        );
        if (approved != true ||
            !mounted ||
            !(widget.isCurrent?.call() ?? true)) {
          return;
        }
      }
      _refreshEditor(() => saving = true);
      await pendingUiWrites.track(
        attempt.dispatched ? attempt.inspect() : attempt.start(),
      );
      if (mounted && (widget.isCurrent?.call() ?? true)) {
        Navigator.pop(context, false);
      }
    } catch (_) {
      if (mounted) {
        _refreshEditor(() => saveError = l.mainDraftJournalRetireUnknown);
      }
    } finally {
      if (mounted) _refreshEditor(() => saving = false);
    }
  }

  void _applyRawDraft(EditorDraftValues raw) {
    title.value = EditorDraftBinding.editingValue(raw.title);
    description.value = EditorDraftBinding.editingValue(raw.description);
    hypothesis.value = EditorDraftBinding.editingValue(raw.hypothesis);
    conclusion.value = EditorDraftBinding.editingValue(raw.conclusion);
    todos.value = EditorDraftBinding.editingValue(raw.todos);
    category = raw.category;
    stage = raw.stage;
  }

  void _attachDraftOwner(EditorDraftOwner owner) {
    final binding = EditorDraftBinding(
      session: owner.session,
      title: title,
      description: description,
      hypothesis: hypothesis,
      conclusion: conclusion,
      todos: todos,
      isCurrent: widget.isCurrent,
      readMetadata: () => owner.metadata(
        category: category,
        stage: stage,
        selected: attachments,
      ),
    );
    _draftOwner = owner;
    _draftBinding = binding;
    _draftLease = owner.attach(binding);
    owner.session.addListener(_draftChanged);
  }

  void _detachDraftOwner() {
    _draftOwner?.session.removeListener(_draftChanged);
    _draftBinding?.captureBeforeDetach(_draftLease);
    _draftBinding?.dispose();
    _draftLease?.release();
    _draftBinding = null;
    _draftLease = null;
  }

  Future<void> _saveOwned() async {
    final owner = _draftOwner!;
    if (owner.pendingCommit == null && title.text.trim().isEmpty) {
      _refreshEditor(() => invalid = true);
      return;
    }
    _refreshEditor(() {
      saving = true;
      _submitFrozen = true;
      saveError = '';
    });
    try {
      final template = Idea(
        title.text,
        description.text,
        category,
        _baseline?.icon ?? Icons.auto_awesome_outlined,
        _baseline?.color ?? const Color(0xFF9D87D4),
        id: _targetId,
        favorite: _baseline?.favorite ?? widget.initialFavorite,
        time: _baseline?.time ?? '刚刚',
        completed: Set.of(_baseline?.completed ?? <String>{}),
        contentOwner: _baseline?.contentOwner,
        contentRevision: _baseline?.contentRevision,
        versioned: _baseline?.versioned,
      );
      final attempt = _ownedCommit ??=
          owner.pendingCommit ??
          widget.draftRuntime!.beginEditorDraftCommit(owner, template);
      await pendingUiWrites.track(
        attempt.failure == null
            ? attempt.start()
            : attempt.inspectAndContinue(),
      );
      // A disposed route releases its lease. Its original root can still finish
      // the durable handoff; no widget state is needed by the business future.
      if (!attempt.viewTransferred) {
        attempt.transferView((child) {
          if (!mounted) return;
          _detachDraftOwner();
          _editor = child.editor;
          _attachDraftOwner(child);
        });
      }
      await pendingUiWrites.track(attempt.finish());
      if (!mounted || !(widget.isCurrent?.call() ?? true)) return;
      _baseline = attempt.confirmed;
      _ownedCommit = null;
      if (attempt.hasSuccessorChanges || _draftOwner!.session.dirty) {
        _refreshEditor(() {
          _submitFrozen = false;
          _hasUnsavedSuccessor = true;
          saveError = '';
        });
      } else {
        saved = true;
        Navigator.pop(context, attempt.confirmed);
      }
    } catch (_) {
      if (mounted) _refreshEditor(() => saveError = l.mainSaveUnknown);
    } finally {
      if (mounted) _refreshEditor(() => saving = false);
    }
  }

  bool get _canRecoverDraftWrite {
    final owner = _draftOwner;
    final lease = _draftLease;
    final commit = _ownedCommit ?? owner?.pendingCommit;
    return !_readOnly &&
        owner != null &&
        lease != null &&
        !lease.released &&
        identical(lease.session, owner.session) &&
        owner.isCurrent() &&
        (widget.isCurrent?.call() ?? true) &&
        !owner.workspace.disposed &&
        !owner.workspace.preparingClose &&
        !owner.session.disposed &&
        owner.session.unknown &&
        owner.session.pendingRequest != null &&
        !owner.session.conflicted &&
        (commit == null ||
            (commit.stage == 'parent' &&
                identical(commit.parent, owner) &&
                commit.failure != null));
  }

  Future<void> _recoverDraftWrite({required bool retry}) async {
    if (!_canRecoverDraftWrite ||
        saving ||
        importing ||
        _draftOwner!.session.saving) {
      return;
    }
    final owner = _draftOwner!;
    final lease = _draftLease!;
    _refreshEditor(() => saving = true);
    bool sameView() =>
        mounted &&
        identical(owner, _draftOwner) &&
        identical(lease, _draftLease) &&
        !lease.released &&
        owner.isCurrent() &&
        (widget.isCurrent?.call() ?? true);
    try {
      // Only this frozen draft write is inspected/retried. Business Save and
      // commit continuation require their separate existing user action.
      await pendingUiWrites.track(
        retry ? owner.session.retryPending() : owner.session.inspectPending(),
      );
      if (sameView()) {
        _refreshEditor(
          () => saveError = owner.session.unknown ? l.mainSaveUnknown : '',
        );
      }
    } catch (_) {
      if (sameView()) _refreshEditor(() => saveError = l.mainSaveUnknown);
    } finally {
      if (sameView()) _refreshEditor(() => saving = false);
    }
  }

  void _draftChanged() {
    if (mounted) _refreshEditor(() {});
  }

  void _captureDraftMetadata() {
    _draftBinding?.capture();
  }

  Future<void> _exportSavedDraft() async {
    final review = widget.savedDraft;
    final runtime = widget.recoveryRuntime;
    if (review == null ||
        runtime == null ||
        importing ||
        saving ||
        !(widget.isCurrent?.call() ?? true)) {
      return;
    }
    _refreshEditor(() => importing = true);
    bool current() => mounted && (widget.isCurrent?.call() ?? true);
    try {
      String? destination;
      final documents = runtime is WorkbenchEditorDraftDocumentExport
          ? runtime as WorkbenchEditorDraftDocumentExport
          : null;
      if (documents?.supportsDraftDocumentExport == true) {
        if (!await documents!.exportDraftDocument(review, isCurrent: current)) {
          return;
        }
      } else {
        final selected = await getDirectoryPath();
        if (selected == null || !current()) return;
        destination = await runtime.exportEditorDraft(review, selected);
      }
      if (current()) {
        _refreshEditor(() {
          pasteNotice = destination == null
              ? l.mainDraftJournalExported
              : '${l.mainDraftJournalExported}\n$destination';
          saveError = '';
        });
      }
    } catch (_) {
      if (mounted) {
        _refreshEditor(() => saveError = l.mainDraftJournalExportFailed);
      }
    } finally {
      if (mounted) _refreshEditor(() => importing = false);
    }
  }

  Future<void> _inspectDraftImport() async {
    final owner = _draftOwner;
    if (owner == null || importing || saving) return;
    _refreshEditor(() => importing = true);
    try {
      final view = await pendingUiWrites.track(owner.inspectOriginalImport());
      if (!mounted ||
          !(widget.isCurrent?.call() ?? true) ||
          !identical(owner, _draftOwner)) {
        return;
      }
      _refreshEditor(() {
        attachments.add(view.attachment);
        _editGeneration++;
        saveError = '';
      });
      _captureDraftMetadata();
    } catch (_) {
      if (mounted) _refreshEditor(() => saveError = l.mainSaveUnknown);
    } finally {
      if (mounted) _refreshEditor(() => importing = false);
    }
  }

  void _observeDraft(TextEditingController controller) {
    final previous = _lastFieldValues[controller];
    final next = controller.value;
    _lastFieldValues[controller] = next;
    // Selection, affinity and direction are part of the user's live draft too.
    // A late S1 receipt must not close a view whose raw editing state changed.
    if (previous != next) {
      _refreshEditor(() {
        _editGeneration++;
        if (controller == title && next.text.trim().isNotEmpty) invalid = false;
      });
    }
  }

  Future<void> _continueDraft() async {
    if (!(widget.isCurrent?.call() ?? true)) {
      final stale = _preparedSuccessor;
      _preparedSuccessor = null;
      await stale?.close();
      throw StateError('Editor workspace changed');
    }
    final confirmed = _confirmedAwaitingContinuation!;
    final previous = _editor;
    var next = _preparedSuccessor;
    if (next == null) {
      if (previous is WorkbenchEditorContinuation) {
        next = await (previous as WorkbenchEditorContinuation)
            .continueAfterCommit(confirmed);
      } else if (previous != null) {
        throw StateError('Editor cannot continue a confirmed draft');
      }
    }
    if (!mounted || !(widget.isCurrent?.call() ?? true)) {
      _preparedSuccessor = null;
      await next?.close();
      throw StateError('Editor workspace changed');
    }
    if (next != null && next.targetId != _targetId) {
      _preparedSuccessor = null;
      await next.close();
      throw StateError('Successor editor changed target');
    }
    // Opening a successor retires the old editor. Keep the new session even
    // if a live attachment alias needs correction before applying the rebase.
    _preparedSuccessor = next;
    final rebased = rebaseEditorAttachments(
      submitted: _frozenDraft!.attachments,
      confirmed: confirmed.attachments,
      selected: attachments,
      description: description.value,
    );
    _lastFieldValues[description] = rebased.description;
    description.value = rebased.description;
    _refreshEditor(() {
      attachments
        ..clear()
        ..addAll(rebased.attachments);
      _editor = next;
      _preparedSuccessor = null;
      _baseline = confirmed;
      _confirmedAwaitingContinuation = null;
      _frozenDraft = null;
      _frozenFields = null;
      _submittedGeneration = null;
      _submitFrozen = false;
      _hasUnsavedSuccessor = true;
      saveError = '';
    });
  }
}
