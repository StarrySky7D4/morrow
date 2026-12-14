part of '../main.dart';

class NewIdeaDialog extends StatefulWidget {
  const NewIdeaDialog({
    super.key,
    this.initialIdea,
    this.codexDraft,
    this.codexTitle,
    this.initialDraft,
    this.initialCategory = '灵感',
    this.readClipboard,
    this.importAttachment,
    this.plugin,
    this.editor,
    this.draftOwner,
    this.draftRuntime,
    this.savedDraft,
    this.recoveryRuntime,
    this.canResumeSavedDraft = false,
    this.inspectSavedDraftResume = false,
    this.autofocusTitle = true,
    this.targetId,
    this.initialFavorite = false,
    this.isCurrent,
    this.onDetachToNative,
  });
  final Idea? initialIdea;
  final CodexProposal? codexDraft;
  final String? codexTitle;
  final DetachedIdeaDraft? initialDraft;
  final String? targetId;
  final bool initialFavorite;
  final bool Function()? isCurrent;
  final void Function(DetachedIdeaDraft draft, Offset? relPos)?
  onDetachToNative;
  final WorkbenchEditorSession? editor;
  final EditorDraftOwner? draftOwner;
  final WorkbenchEditorDraftRuntime? draftRuntime;
  final EditorDraftReview? savedDraft;
  final WorkbenchEditorDraftRecovery? recoveryRuntime;
  final bool canResumeSavedDraft;
  final bool inspectSavedDraftResume;
  final bool autofocusTitle;
  final String initialCategory;
  final Future<PastedContent> Function()? readClipboard;
  final Future<IdeaAttachment> Function(XFile)? importAttachment;
  final StudioBackend? plugin;
  @override
  State<NewIdeaDialog> createState() => _NewIdeaDialogState();
}

class _NewIdeaDialogState extends State<NewIdeaDialog> {
  AppLocalizations get l => L10n.of(context);
  final title = TextEditingController();
  final description = TextEditingController();
  String category = '灵感';
  bool invalid = false;
  final todos = TextEditingController();
  final hypothesis = TextEditingController(),
      conclusion = TextEditingController();
  final titleFocus = FocusNode(),
      descriptionFocus = FocusNode(),
      todosFocus = FocusNode(),
      hypothesisFocus = FocusNode(),
      conclusionFocus = FocusNode();
  final attachments = <IdeaAttachment>[];
  final created = <IdeaAttachment>[];
  bool importing = false, saved = false, preview = false;
  String pasteNotice = '';
  String stage = '待整理';
  late final String _targetId;
  bool saving = false, _submitFrozen = false;
  Idea? _frozenDraft;
  EditorFields? _frozenFields;
  String saveError = '';
  WorkbenchEditorSession? _editor, _preparedSuccessor;
  Idea? _baseline, _confirmedAwaitingContinuation;
  int _editGeneration = 0;
  int? _submittedGeneration;
  bool _hasUnsavedSuccessor = false;
  final _lastFieldValues = <TextEditingController, TextEditingValue>{};
  EditorDraftBinding? _draftBinding;
  EditorDraftViewLease? _draftLease;
  EditorDraftOwner? _draftOwner;
  EditorDraftCommitAttempt? _ownedCommit;
  EditorDraftRetirementAttempt? _journalRetirement;
  bool get _readOnly => widget.savedDraft != null;

  int _pasteSequence = 0;

  void _refreshEditor(VoidCallback update) => setState(update);

  void webPaste(ClipboardReadEvent event) {
    if (_readOnly) return;
    if (ModalRoute.of(context)?.isCurrent != true) return;
    unawaited(
      safely(() async => insertPaste(await event.getClipboardReader())),
    );
  }

  Future<void> importFiles(List<XFile> files) async {
    if (_readOnly) return;
    for (final file in files) {
      if (attachments.length >= 20) {
        throw FormatException(l.mainAttachmentLimit);
      }
      await _plugin?.validateImport(
        IdeaAttachment.kindFor(file.name).name,
        await file.length(),
        attachment: true,
      );
      final draftOwner = _draftOwner;
      final item = draftOwner == null
          ? await (widget.importAttachment ?? IdeaAttachment.import)(file)
          : await widget.draftRuntime!.importEditorDraftSource(
              draftOwner,
              source: file,
              kind: IdeaAttachment.kindFor(file.name).name,
            );
      if (draftOwner == null) created.add(item);
      if (!mounted) {
        if (draftOwner == null) await TextureRepository.remove(item.source);
        return;
      }
      setState(() {
        attachments.add(item);
        _editGeneration++;
      });
      _captureDraftMetadata();
      if (title.text.trim().isEmpty) {
        final name = item.source.name.length > 60
            ? item.source.name.substring(0, 60)
            : item.source.name;
        await _insert(
          title,
          name,
          [PastePart.literal(name)],
          atStart: 0,
          atEnd: title.text.length,
        );
      }
    }
  }

  Future<void> safely(Future<void> Function() work) async {
    if (importing || saving || _submitFrozen || _readOnly) return;
    setState(() => importing = true);
    try {
      await work();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              error is FormatException
                  ? error.message
                  : l.mainClipboardReadFailed,
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => importing = false);
    }
  }

  Future<void> paste([ClipboardReader? reader]) =>
      safely(() => insertPaste(reader));

  @override
  void initState() {
    super.initState();
    _editor = widget.editor;
    _baseline = widget.initialIdea;
    _targetId =
        _editor?.targetId ??
        _baseline?.id ??
        widget.savedDraft?.record.request.cardId ??
        widget.targetId ??
        Idea.nextId();
    if (kIsWeb) ClipboardEvents.instance?.registerPasteEventListener(webPaste);
    attachments.addAll(_baseline?.attachments ?? []);
    stage =
        _baseline?.stage ??
        (widget.initialCategory == '进行中'
            ? '推进中'
            : widget.initialCategory == '实验'
            ? '待验证'
            : '待整理');
    hypothesis.text = _baseline?.hypothesis ?? '';
    conclusion.text = _baseline?.conclusion ?? '';
    final idea = _baseline;
    title.text = idea?.title ?? '';
    description.text = idea?.description ?? '';
    category = idea?.category ?? widget.initialCategory;
    todos.text = idea?.todos.join('\n') ?? '';
    final retained = widget.draftOwner;
    if (retained != null) {
      // A replacement view starts from its root's latest complete raw values,
      // including detached S2 and Ready imports, before listeners are attached.
      _applyRawDraft(retained.session.current.values);
      attachments
        ..clear()
        ..addAll(
          retained.catalog
              .viewsForSelections(retained.session.current.assets)
              .map((view) => view.attachment),
        );
    }
    final review = widget.savedDraft;
    if (review != null) {
      if (_editor != null || widget.draftOwner != null) {
        throw StateError('Read-only recovery cannot share a live editor');
      }
      _applyRawDraft(review.record.request.values);
      attachments
        ..clear()
        ..addAll(review.views.map((view) => view.attachment));
    }
    if (widget.initialDraft case final detached?) {
      title.text = detached.title;
      description.text = detached.description;
      category = detached.category;
      todos.text = detached.todos;
      stage = detached.stage;
      hypothesis.text = detached.hypothesis;
      conclusion.text = detached.conclusion;
    }
    for (final controller in [
      title,
      description,
      hypothesis,
      conclusion,
      todos,
    ]) {
      _lastFieldValues[controller] = controller.value;
      controller.addListener(() => _observeDraft(controller));
    }
    final owner = widget.draftOwner;
    if (owner != null) {
      if (!identical(owner.editor, _editor) || widget.draftRuntime == null) {
        throw StateError('Draft view does not belong to its original editor');
      }
      _attachDraftOwner(owner);
      // Includes empty-title new cards. Failures remain in the original owner.
      unawaited(
        owner.session.ensureJournal().then<void>(
          (_) {},
          onError: (Object _) {},
        ),
      );
    }
    final proposal = widget.codexDraft;
    if (proposal != null) {
      if (widget.codexTitle != null) title.text = widget.codexTitle!;
      if (proposal.body != null) description.text = proposal.body!;
      if (proposal.todos.isNotEmpty) {
        if (idea?.versioned != null) {
          final checklist = proposal.todos.map((s) => '- [ ] $s').join('\n');
          description.text = [
            if (description.text.isNotEmpty) description.text,
            checklist,
          ].join('\n\n');
        } else {
          todos.text = [
            if (todos.text.isNotEmpty) todos.text,
            ...proposal.todos,
          ].join('\n');
        }
      }
    }
  }

  @override
  void dispose() {
    final owner = _draftOwner;
    if (owner == null) {
      unawaited(_editor?.close().catchError((_) {}));
      if (!identical(_preparedSuccessor, _editor)) {
        unawaited(_preparedSuccessor?.close().catchError((_) {}));
      }
    } else {
      _detachDraftOwner();
    }
    if (kIsWeb) {
      ClipboardEvents.instance?.unregisterPasteEventListener(webPaste);
    }
    for (final item in created) {
      if (!saved || !attachments.contains(item)) {
        unawaited(TextureRepository.remove(item.source).catchError((_) {}));
      }
    }
    titleFocus.dispose();
    descriptionFocus.dispose();
    todosFocus.dispose();
    hypothesisFocus.dispose();
    conclusionFocus.dispose();
    hypothesis.dispose();
    conclusion.dispose();
    title.dispose();
    description.dispose();
    todos.dispose();
    super.dispose();
  }

  void _detachToNative({Offset? relPos}) {
    final onDetach = widget.onDetachToNative;
    if (_readOnly || onDetach == null || saving || importing) {
      return;
    }
    final draft = DetachedIdeaDraft(
      id: _targetId,
      isEdit: _baseline != null,
      initialIdea: _baseline,
      initialFavorite: _baseline?.favorite ?? widget.initialFavorite,
      title: title.text,
      description: description.text,
      category: category,
      todos: todos.text,
      stage: stage,
      hypothesis: hypothesis.text,
      conclusion: conclusion.text,
    );
    Navigator.pop(context);
    onDetach(draft, relPos);
  }

  @override
  Widget build(BuildContext context) {
    final s = WorkbenchStrings.of(context);
    final canDetach = !_readOnly && widget.onDetachToNative != null;
    return WindowsEditorShortcuts(
      child: PopScope(
        canPop: !saving && !importing,
        child: Actions(
          actions: <Type, Action<Intent>>{
            PasteTextIntent: CallbackAction<PasteTextIntent>(
              onInvoke: (_) {
                unawaited(paste());
                return null;
              },
            ),
          },
          child: StudioDialog(
            canClose: !saving && !importing,
            width: 820,
            draggable: true,
            resizable: true,
            minWidth: 420,
            maxWidth: 1200,
            minHeight: 380,
            maxHeight: 920,
            headerActions: [
              if (canDetach)
                IconButton.filledTonal(
                  key: const ValueKey('idea-detach-window'),
                  tooltip: s.editorDetachTooltip,
                  onPressed: saving || importing
                      ? null
                      : () => _detachToNative(),
                  icon: const Icon(Icons.open_in_new_rounded, size: 17),
                ),
            ],
            onDragOutside: canDetach
                ? (offset) => _detachToNative(relPos: offset)
                : null,
            title: _readOnly
                ? l.mainDraftJournalTitle
                : _baseline == null
                ? l.mainNewIdeaTitle
                : l.mainEditIdeaTitle,
            subtitle: _readOnly
                ? l.mainDraftJournalReview
                : l.mainEditorSubtitle,
            content: AbsorbPointer(
              absorbing: importing,
              child: SizedBox(
                width: double.infinity,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      key: const ValueKey('idea-title'),
                      controller: title,
                      readOnly: importing || _readOnly,
                      focusNode: titleFocus,
                      // Focusing a restored field can replace its saved selection.
                      autofocus: !_readOnly && widget.autofocusTitle,
                      maxLength: 60,
                      style: const TextStyle(
                        fontSize: 23,
                        fontWeight: FontWeight.w600,
                      ),
                      decoration: InputDecoration(
                        hintText: l.mainIdeaNameHint,
                        errorText: invalid ? l.mainIdeaNameRequired : null,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        FilledButton.tonalIcon(
                          key: const ValueKey('idea-paste'),
                          onPressed:
                              importing || saving || _submitFrozen || _readOnly
                              ? null
                              : () => paste(),
                          icon: const Icon(Icons.content_paste, size: 16),
                          label: Text(l.mainPasteContent),
                        ),
                        OutlinedButton.icon(
                          key: const ValueKey('idea-add-files'),
                          onPressed:
                              importing || saving || _submitFrozen || _readOnly
                              ? null
                              : () => safely(
                                  () async => importFiles(await openFiles()),
                                ),
                          icon: const Icon(Icons.attach_file, size: 16),
                          label: Text(l.mainImportFile),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      l.mainClipboardSupport,
                      style: TextStyle(fontSize: 11),
                    ),
                    if (pasteNotice.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            pasteNotice,
                            style: TextStyle(
                              fontSize: 12,
                              color: Theme.of(context).colorScheme.primary,
                            ),
                          ),
                        ),
                      ),
                    if (importing) const LinearProgressIndicator(),
                    const SizedBox(height: 12),
                    _bodyEditor(context),
                    const SizedBox(height: 14),
                    if (_readOnly)
                      SelectableText(
                        '${l.mainCategoryPrompt}: $category\n${l.mainTaskStagePrompt}: $stage',
                      ),
                    if (_baseline?.versioned == null && !_readOnly)
                      DropdownButtonFormField<String>(
                        isExpanded: true,
                        initialValue: category,
                        decoration: InputDecoration(
                          labelText: l.mainCategoryPrompt,
                        ),
                        items: ['灵感', '进行中', '实验']
                            .map(
                              (s) => DropdownMenuItem(
                                value: s,
                                child: Text(
                                  s == '灵感'
                                      ? l.mainPageInbox
                                      : s == '进行中'
                                      ? l.mainPageProjects
                                      : l.mainPageLaboratory,
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: _readOnly
                            ? null
                            : (v) => setState(() {
                                _editGeneration++;
                                category = v!;
                                stage = category == '进行中'
                                    ? '推进中'
                                    : category == '实验'
                                    ? '待验证'
                                    : '待整理';
                                _captureDraftMetadata();
                              }),
                      ),
                    const SizedBox(height: 12),
                    ...attachments.map(
                      (item) => AttachmentTile(
                        attachment: item,
                        onRemove: importing || _readOnly
                            ? null
                            : () => setState(() {
                                attachments.remove(item);
                                _editGeneration++;
                                _captureDraftMetadata();
                              }),
                      ),
                    ),
                    if (category == '实验' || _readOnly) ...[
                      const SizedBox(height: 16),
                      TextField(
                        key: const ValueKey('experiment-hypothesis'),
                        controller: hypothesis,
                        readOnly: importing || _readOnly,
                        focusNode: hypothesisFocus,
                        minLines: 2,
                        maxLines: 4,
                        maxLength: 5000,
                        decoration: InputDecoration(
                          labelText: l.mainHypothesisPrompt,
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        key: const ValueKey('experiment-conclusion'),
                        controller: conclusion,
                        readOnly: importing || _readOnly,
                        focusNode: conclusionFocus,
                        minLines: 2,
                        maxLines: 5,
                        maxLength: 10000,
                        decoration: InputDecoration(
                          labelText: l.mainObservationsPrompt,
                        ),
                      ),
                    ],
                    const SizedBox(height: 18),
                    if (_baseline?.versioned == null)
                      CardTipsEditor(
                        key: const ValueKey('idea-todos'),
                        controller: todos,
                        enabled: !importing && !_readOnly,
                        focusNode: todosFocus,
                        title: l.mainTodosPrompt,
                      ),
                  ],
                ),
              ),
            ),
            actions: [
              if (_readOnly && widget.recoveryRuntime != null)
                OutlinedButton(
                  key: const ValueKey('idea-export-draft'),
                  onPressed: importing ? null : _exportSavedDraft,
                  child: Text(l.mainDraftJournalExport),
                ),
              if (_draftOwner?.hasUnresolvedImports == true)
                TextButton(
                  key: const ValueKey('idea-inspect-draft-import'),
                  onPressed: importing || saving ? null : _inspectDraftImport,
                  child: Text(l.mainDraftHandoffRecoveryInspect),
                ),
              if (_canRecoverDraftWrite) ...[
                TextButton(
                  key: const ValueKey('idea-inspect-draft-write'),
                  onPressed: saving || importing || _draftOwner!.session.saving
                      ? null
                      : () => _recoverDraftWrite(retry: false),
                  child: Text(l.mainDraftWriteInspect),
                ),
                OutlinedButton(
                  key: const ValueKey('idea-retry-draft-write'),
                  onPressed: saving || importing || _draftOwner!.session.saving
                      ? null
                      : () => _recoverDraftWrite(retry: true),
                  child: Text(l.mainDraftWriteRetry),
                ),
              ],
              if (_submitFrozen ||
                  _hasUnsavedSuccessor ||
                  saveError.isNotEmpty ||
                  _draftOwner?.session.dirty == true ||
                  _draftOwner?.session.unknown == true)
                SizedBox(
                  width: double.infinity,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 96),
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (_submitFrozen || _hasUnsavedSuccessor)
                            Text(
                              _submitFrozen
                                  ? l.mainEditorPendingDraft
                                  : l.mainEditorNewerDraft,
                              key: const ValueKey('idea-draft-status'),
                            ),
                          if (saveError.isNotEmpty)
                            Text(
                              saveError,
                              key: const ValueKey('idea-save-error'),
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.error,
                              ),
                            ),
                          if (_draftOwner case final owner?)
                            if (owner.session.dirty || owner.session.unknown)
                              Text(
                                owner.session.unknown
                                    ? l.mainSaveUnknown
                                    : owner.session.captureBlocked
                                    ? l.mainSaveNotSubmitted
                                    : owner.session.saving
                                    ? l.mainSaving
                                    : l.mainEditorNewerDraft,
                                key: const ValueKey(
                                  'idea-durable-draft-status',
                                ),
                              ),
                        ],
                      ),
                    ),
                  ),
                ),
              TextButton(
                onPressed: importing || saving
                    ? null
                    : () => Navigator.pop(context),
                child: Text(l.mainNotNow),
              ),
              if (_readOnly &&
                  widget.recoveryRuntime is WorkbenchEditorDraftMaintenance)
                TextButton(
                  key: const ValueKey('idea-retire-saved-draft'),
                  onPressed: importing || saving ? null : _retireSavedDraft,
                  child: Text(
                    _journalRetirement?.unknown == true
                        ? l.mainDraftHandoffRecoveryInspect
                        : l.mainDraftJournalRetire,
                  ),
                ),
              if (_readOnly && widget.canResumeSavedDraft)
                FilledButton(
                  key: const ValueKey('idea-resume-live-draft'),
                  onPressed:
                      importing || saving || _journalRetirement?.started == true
                      ? null
                      : () => Navigator.pop(context, true),
                  child: Text(
                    widget.inspectSavedDraftResume
                        ? l.mainDraftHandoffRecoveryInspect
                        : l.mainEditorContinueDraft,
                  ),
                ),
              if (!_readOnly)
                FilledButton(
                  key: const ValueKey('idea-save'),
                  // Keep focus while a save is pending. Disabling the focused Web
                  // button returns focus to the autofocus title field and changes
                  // its selection, falsely creating a successor draft. _save guards
                  // repeated activation while saving; actual edits remain tracked.
                  onPressed: importing ? null : _save,
                  child: Text(
                    saving
                        ? l.mainSaving
                        : _confirmedAwaitingContinuation != null
                        ? l.mainEditorContinueDraft
                        : _submitFrozen
                        ? (_draftOwner == null
                              ? l.mainRetrySave
                              : l.mainEditorContinueDraft)
                        : l.mainSaveIdea,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
