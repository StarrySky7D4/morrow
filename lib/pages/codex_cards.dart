part of '../main.dart';

extension _StudioCodexCards on _StudioState {
  bool get canUseCodexCards =>
      widget.workbench?.writable == true &&
      widget.workbench is ExternalPluginControl &&
      widget.workbench is WorkbenchEndpointControl &&
      widget.workbench is WorkbenchIoTaskControl &&
      widget.workbench is WorkbenchEditorSupport &&
      (widget.androidCodexDirectory != null ||
          widget.workbench is WorkbenchCodexBundle &&
              (widget.workbench as WorkbenchCodexBundle).bundledCodexPackage(
                    'codex-assist',
                  ) !=
                  null);

  double codexWidth(double viewport) =>
      (viewport * .31).clamp(330.0, 480.0).toDouble();

  String get facePreference =>
      'morrow.codex-face.v1:${Uri.encodeComponent(widget.libraryDirectory ?? 'default')}';
  Future<void> restoreCodexFace() async {
    final epoch = ++_codexFaceRevision;
    if (!canUseCodexCards) return;
    final key = facePreference;
    try {
      final stored = widget.androidCodexDirectory == null
          ? (await SharedPreferences.getInstance()).getBool(key)
          : (await codexBook.files.read('face'))?['visible'] == true;
      if (mounted && epoch == _codexFaceRevision && stored == true) {
        refreshPage(() => codexFace = true);
      }
    } on Exception {
      // The appearance face is usable while optional preferences are unavailable.
    }
  }

  void saveFace(bool value) {
    ++_codexFaceRevision;
    if (widget.androidCodexDirectory != null) {
      unawaited(codexBook.saveFace(value).catchError((Object _) {}));
      return;
    }
    final key = facePreference;
    unawaited(
      pendingUiWrites
          .track(
            SharedPreferences.getInstance().then((s) => s.setBool(key, value)),
          )
          .catchError((Object _) => false),
    );
  }

  Future<void> openCodexCard([Idea? initial]) async {
    if (!canUseCodexCards) return;
    final b = codexBook;
    final narrow = !_hasDesktopRail;
    refreshPage(() {
      codexFace = true;
      showAppearance = true;
      focusMode = false;
      compactSettingsOpen = narrow;
    });
    saveFace(true);
    try {
      await b.ready();
      if (mounted &&
          identical(b, _codexSessions) &&
          initial != null &&
          !initial.contentDeleted) {
        b.attach(b.current!, initial.id, displayTitle(initial));
      }
    } catch (e) {
      if (mounted) _editorOpenError(e);
    }
  }

  void flipToAppearance() {
    refreshPage(() => codexFace = false);
    saveFace(false);
  }

  Widget sideFaces(bool expandedSettings, Widget appearanceSide) {
    if (!canUseCodexCards || expandedSettings) return appearanceSide;
    return DragTarget<WorkbenchDragItem>(
      key: const ValueKey('codex-drop-target'),
      onWillAcceptWithDetails: (details) =>
          identical(details.data.scope, this) &&
          details.data.revision == cardOrderRevision &&
          ideas.any((i) => i.id == details.data.id && !i.contentDeleted),
      onAcceptWithDetails: (details) {
        if (!identical(details.data.scope, this) ||
            details.data.revision != cardOrderRevision) {
          return;
        }
        final card = ideas
            .where((i) => i.id == details.data.id && !i.contentDeleted)
            .firstOrNull;
        if (card != null) unawaited(openCodexCard(card));
      },
      builder: (_, incoming, _) => Stack(
        fit: StackFit.expand,
        children: [
          TweenAnimationBuilder<double>(
            tween: Tween<double>(end: codexFace ? 1 : 0),
            duration: motionDuration(context, 230),
            curve: Curves.easeOutCubic,
            builder: (_, value, _) {
              final back = value >= .5;
              final angle = back ? (value - 1) * math.pi : value * math.pi;
              return Transform(
                alignment: Alignment.center,
                transform: Matrix4.identity()
                  ..setEntry(3, 2, .0012)
                  ..rotateY(angle),
                child: back ? codexPanel() : appearanceSide,
              );
            },
          ),
          if (incoming.isNotEmpty)
            IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: p.accent, width: 2),
                ),
                child: Align(
                  alignment: Alignment.center,
                  child: Chip(
                    avatar: const Icon(Icons.link),
                    label: Text(
                      Localizations.localeOf(context).languageCode == 'zh'
                          ? '松开以引用卡片'
                          : 'Drop to link card',
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget codexPanel() {
    final backend = widget.workbench!;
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
        attachments: i.attachments,
      );
    }

    final service = CodexAssist(
      backend as ExternalPluginControl,
      backend as WorkbenchEndpointControl,
      backend as WorkbenchIoTaskControl,
      isCurrent: current,
      bundlePath: backend is WorkbenchCodexBundle
          ? (backend as WorkbenchCodexBundle).bundledCodexPackage
          : (_) => null,
      androidBundled: widget.androidCodexDirectory != null,
    );
    return CodexAssistCard(
      key: ObjectKey(codexBook),
      assist: service,
      book: codexBook,
      titles: {
        for (final i in ideas)
          if (!i.contentDeleted) i.id: displayTitle(i),
      },
      readSelection: source,
      openReference: (id) {
        if (current()) openIdea(findCard(id));
      },
      libraryDirectory: widget.androidCodexDirectory ?? widget.libraryDirectory,
      credentials: backend is WorkbenchCredentialControl
          ? backend as WorkbenchCredentialControl
          : null,
      flip: flipToAppearance,
      review: (proposal, turn, create) async {
        if (!current()) return;
        if (create) {
          await createIdea(
            codexDraft: proposal,
            codexTitle: turn.references.values.firstOrNull ?? turn.question,
          );
          return;
        }
        final id = turn.references.keys.single;
        final card = findCard(id);
        if (turn.sourceStamp.isEmpty ||
            codexSourceStamp(source(id)) != turn.sourceStamp ||
            (backend is WorkbenchEditorDraftRuntime &&
                (backend as WorkbenchEditorDraftRuntime).retainedEditorDraft(
                      id,
                    ) !=
                    null)) {
          throw StateError('Original card or draft changed');
        }
        await openIdea(card, initialAction: 'edit', codexDraft: proposal);
      },
    );
  }
}
