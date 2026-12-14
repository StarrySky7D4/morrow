part of '../main.dart';

extension _EditorFieldsView on _NewIdeaDialogState {
  StudioBackend? get _plugin => _editor?.studio ?? widget.plugin;
  String _field(TextEditingController controller) => controller == title
      ? 'title'
      : controller == todos
      ? 'todos'
      : controller == hypothesis
      ? 'hypothesis'
      : controller == conclusion
      ? 'conclusion'
      : 'description';
  Future<void> _insert(
    TextEditingController target,
    String inserted,
    List<PastePart> parts, {
    int? atStart,
    int? atEnd,
  }) async {
    if (_readOnly) return;
    final before = target.text;
    final selection = target.selection;
    final start =
        atStart ?? (selection.isValid ? selection.start : before.length);
    final end = atEnd ?? (selection.isValid ? selection.end : before.length);
    final after = before.replaceRange(start, end, inserted);
    final insertion = PasteInsertion(
      id: 'paste-${DateTime.now().microsecondsSinceEpoch}-${_pasteSequence++}',
      field: _field(target),
      before: before,
      startUtf16: start,
      endUtf16: end,
      parts: List.unmodifiable(
        parts.isEmpty ? [PastePart.literal(inserted)] : parts,
      ),
      after: after,
    );
    if (_draftOwner case final owner?) {
      await owner.recordPaste(insertion);
      return;
    } else {
      await _editor?.recordPaste(insertion);
    }
    if (!mounted) return;
    if (target.text != before) throw StateError(l.mainPasteChanged);
    target.value = TextEditingValue(
      text: after,
      selection: TextSelection.collapsed(offset: start + inserted.length),
    );
  }

  Future<void> _save() async {
    if (_readOnly) return;
    if (importing || saving) return;
    if (!(widget.isCurrent?.call() ?? true)) {
      _refreshEditor(() => saveError = l.mainEditorUnavailable);
      return;
    }
    if (_draftOwner != null) return _saveOwned();
    if (_confirmedAwaitingContinuation != null) {
      _refreshEditor(() {
        saving = true;
        saveError = '';
      });
      try {
        await _continueDraft();
      } catch (_) {
        if (mounted) {
          _refreshEditor(() => saveError = l.mainEditorContinueFailed);
        }
      } finally {
        if (mounted) _refreshEditor(() => saving = false);
      }
      return;
    }
    if (_frozenDraft == null && title.text.trim().isEmpty) {
      _refreshEditor(() => invalid = true);
      return;
    }
    _submittedGeneration ??= _editGeneration;
    _frozenFields ??= EditorFields(
      title: title.text,
      description: description.text,
      hypothesis: hypothesis.text,
      conclusion: conclusion.text,
      todos: todos.text,
    );
    _frozenDraft ??= Idea(
      title.text.trim(),
      description.text.trim().isEmpty ? '从一个小小的念头开始。' : description.text.trim(),
      category,
      _baseline?.icon ?? Icons.auto_awesome_outlined,
      _baseline?.color ?? const Color(0xFF9D87D4),
      attachments: List.of(attachments),
      stage: stage,
      hypothesis: hypothesis.text.trim(),
      conclusion: conclusion.text.trim(),
      id: _targetId,
      versioned: _baseline?.versioned,
      contentOwner: _baseline?.contentOwner,
      contentRevision: _baseline?.contentRevision,
      favorite: _baseline?.favorite ?? widget.initialFavorite,
      time: _baseline?.time ?? '刚刚',
      todos: todos.text
          .split('\n')
          .map((line) => line.trim())
          .where((line) => line.isNotEmpty)
          .toSet()
          .toList(),
      completed: (_baseline?.completed ?? <String>{}).intersection(
        todos.text.split('\n').map((line) => line.trim()).toSet(),
      ),
    );
    _refreshEditor(() {
      saving = true;
      _submitFrozen = true;
      saveError = '';
    });
    try {
      final result = _editor == null
          ? _frozenDraft!
          : await pendingUiWrites.track(
              _editor!.save(_frozenDraft!, _frozenFields!),
            );
      if (!mounted) return;
      if (!(widget.isCurrent?.call() ?? true)) {
        throw WorkbenchCommittedRefreshFailure(
          StateError('Editor workspace changed'),
        );
      }
      if (_editGeneration != _submittedGeneration) {
        _confirmedAwaitingContinuation = result;
        await _continueDraft();
      } else {
        saved = true;
        Navigator.pop(context, result);
      }
    } catch (error) {
      if (mounted) {
        _refreshEditor(() {
          if (_confirmedAwaitingContinuation != null) {
            saveError = l.mainEditorContinueFailed;
          } else if (error is EditorPreparationException) {
            _submitFrozen = false;
            _frozenDraft = null;
            _frozenFields = null;
            _submittedGeneration = null;
            saveError = error.cause is FormatException
                ? (error.cause as FormatException).message
                : l.mainSaveNotSubmitted;
          } else if (error is WorkbenchCommittedRefreshFailure) {
            saveError = l.mainContentCommittedRefreshFailed;
          } else {
            saveError = l.mainSaveUnknown;
          }
        });
      }
    } finally {
      if (mounted) _refreshEditor(() => saving = false);
    }
  }

  Widget _bodyEditor(BuildContext context) {
    final p = AppearanceScope.of(context);
    final editor = TextField(
      key: const ValueKey('idea-description'),
      controller: description,
      readOnly: importing || _readOnly,
      focusNode: descriptionFocus,
      minLines: 4,
      maxLines: 8,
      style: TextStyle(fontSize: 13, height: 1.7, color: p.ink),
      maxLength: 20000,
      decoration: InputDecoration(
        hintText: l.mainBodyHint,
        border: InputBorder.none,
        alignLabelWithHint: true,
      ),
    );
    final rendered = ValueListenableBuilder<TextEditingValue>(
      valueListenable: description,
      builder: (context, value, _) => ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 160, maxHeight: 350),
        child: SingleChildScrollView(
          key: const ValueKey('idea-markdown-preview'),
          child: Align(
            alignment: Alignment.topLeft,
            child: value.text.trim().isEmpty
                ? Text(l.mainPreviewEmpty, style: TextStyle(color: p.muted))
                : IdeaMarkdown(data: value.text, attachments: attachments),
          ),
        ),
      ),
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: p.ink.withValues(alpha: .025),
        border: Border.all(color: p.line),
        borderRadius: p.borderRadius(16),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Row(
              children: [
                Icon(Icons.notes_rounded, size: 18, color: p.accent),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    l.mainMarkdownBody,
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                IconButton(
                  key: const ValueKey('idea-preview-toggle'),
                  tooltip: preview ? l.mainHidePreview : l.mainLivePreview,
                  isSelected: preview,
                  onPressed: () => _refreshEditor(() => preview = !preview),
                  icon: const Icon(Icons.visibility_outlined, size: 19),
                ),
              ],
            ),
            const Divider(height: 12),
            LayoutBuilder(
              builder: (context, constraints) {
                if (!preview) return editor;
                if (constraints.maxWidth < 590) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Offstage(offstage: true, child: editor),
                      rendered,
                    ],
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: editor),
                    const SizedBox(width: 24),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: rendered,
                      ),
                    ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> insertPaste(ClipboardReader? reader) async {
    if (_readOnly) return;
    final target = titleFocus.hasFocus
        ? title
        : todosFocus.hasFocus
        ? todos
        : hypothesisFocus.hasFocus
        ? hypothesis
        : conclusionFocus.hasFocus
        ? conclusion
        : description;
    final content = reader == null && widget.readClipboard != null
        ? await widget.readClipboard!()
        : await readPaste(reader, _plugin, l);
    if (!mounted) return;
    final inserted = target == description && content.markdown.isNotEmpty
        ? content.markdown
        : content.text;
    if (inserted.isNotEmpty) {
      final selection = target.selection;
      final start = selection.isValid ? selection.start : target.text.length;
      final end = selection.isValid ? selection.end : target.text.length;
      final value = target.text.replaceRange(start, end, inserted);
      final limit = target == title
          ? 60
          : target == todos
          ? 1000
          : target == hypothesis
          ? 5000
          : target == conclusion
          ? 10000
          : 20000;
      if (value.characters.length > limit) {
        throw FormatException(l.mainFieldLimit(limit));
      }
      final parts = target == description && content.markdown.isNotEmpty
          ? content.markdownParts
          : content.textParts;
      await _insert(target, inserted, parts, atStart: start, atEnd: end);
      if (!mounted) return;
    }
    await importFiles(content.files);
    if (!mounted) return;
    // Images remain portable: Markdown refers to persisted attachments by name.
    if (target == description && inserted.isEmpty) {
      final images = attachments.where(
        (a) =>
            a.source.kind == TextureKind.image &&
            content.files.any((f) => f.name == a.source.name),
      );
      for (final item in images) {
        final uri = 'attachment:${Uri.encodeComponent(item.source.location)}';
        if (!description.text.contains(uri)) {
          final link = '\n\n![图片]($uri)';
          if ((description.text + link).characters.length <= 20000) {
            await _insert(
              description,
              link,
              [PastePart.literal(link)],
              atStart: description.text.length,
              atEnd: description.text.length,
            );
            if (!mounted) return;
          }
        }
      }
    }
    _refreshEditor(() {
      preview = target == description && description.text.isNotEmpty;
      pasteNotice = content.warnings.isEmpty
          ? (content.files.isEmpty
                ? l.mainContentRead
                : l.mainContentReadFiles(content.files.length))
          : content.warnings.join('\n');
    });
    if (inserted.isEmpty && content.files.isEmpty && mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(l.mainClipboardEmpty)));
    }
  }
}
