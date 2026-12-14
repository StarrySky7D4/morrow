part of '../main.dart';

extension _LegacyCards on _StudioState {
  String get _legacyImportLabel =>
      Localizations.localeOf(context).languageCode == 'zh'
      ? '复制旧卡片'
      : 'Copy legacy cards';

  Future<void> _importLegacyCards() async {
    final copy = widget.onImportLegacyCards;
    final backend = widget.workbench;
    if (copy == null || backend == null || !menuWritable) return;
    final zh = Localizations.localeOf(context).languageCode == 'zh';
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(_legacyImportLabel),
        content: Text(
          zh ? '将旧卡库中的卡片和附件复制到当前工作台。旧卡库会保留，可安全重试。' : 'Copy cards and their attachments into this workbench. The old library is kept so you can retry safely.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(
              MaterialLocalizations.of(dialogContext).cancelButtonLabel,
            ),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(zh ? '复制' : 'Copy'),
          ),
        ],
      ),
    );
    if (confirm != true ||
        !mounted ||
        !identical(widget.workbench, backend) ||
        !menuWritable) {
      return;
    }

    _pluginBusyOwner = backend;
    final route = DialogRoute<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => PopScope(
        canPop: false,
        child: AlertDialog(
          title: Text(zh ? '正在复制旧卡片' : 'Copying legacy cards'),
          content: const LinearProgressIndicator(),
        ),
      ),
    );
    unawaited(Navigator.of(context, rootNavigator: true).push(route));
    String message;
    try {
      final count = await copy();
      message = switch ((zh, count)) {
        (true, 0) => '没有新的旧卡片可复制。',
        (false, 0) => 'There are no new legacy cards to copy.',
        (true, _) => '已复制 $count 张旧卡片。',
        (false, 1) => 'Copied one legacy card.',
        (false, _) => 'Copied $count legacy cards.',
      };
    } catch (error) {
      message = zh ? '复制中断。旧卡库仍可用，已复制的卡片会在重试时跳过。' : 'Copy interrupted. The old library is available and a retry skips finished cards.';
      if (error is FormatException) message = '$message ${error.message}';
    } finally {
      if (mounted && identical(widget.workbench, backend)) {
        await _refreshAfterEditorClose(backend);
      }
      if (route.isActive) route.navigator?.removeRoute(route);
      if (identical(_pluginBusyOwner, backend)) _pluginBusyOwner = null;
    }
    if (mounted && identical(widget.workbench, backend)) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  bool _canUpgradeChecklist(Idea idea) {
    final backend = widget.workbench;
    return backend != null &&
        backend is WorkbenchVersionedContent &&
        backend is WorkbenchMixedContent &&
        idea.versioned == null &&
        idea.contentRevision != null &&
        !idea.contentDeleted &&
        idea.todos.isNotEmpty &&
        (idea.contentOwner == null || identical(idea.contentOwner, backend)) &&
        canChangeCard(idea);
  }

  Future<void> _upgradeChecklist(Idea idea) async {
    final backend = widget.workbench;
    if (backend == null || !_canUpgradeChecklist(idea)) return;
    final directory = widget.libraryDirectory;
    final revision = idea.contentRevision!;
    final zh = Localizations.localeOf(context).languageCode == 'zh';
    bool current() =>
        mounted &&
        identical(widget.workbench, backend) &&
        widget.libraryDirectory == directory;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(zh ? '升级任务清单' : 'Upgrade checklist'),
        content: Text(
          zh ? '升级后可独立编辑每个任务。同名任务的旧完成状态需要逐项确认。此升级无法撤销。' : 'After the upgrade, you can edit each task separately. Review completion for tasks that shared a name. This upgrade cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(
              MaterialLocalizations.of(dialogContext).cancelButtonLabel,
            ),
          ),
          FilledButton(
            key: const ValueKey('confirm-upgrade-checklist'),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(zh ? '升级' : 'Upgrade'),
          ),
        ],
      ),
    );
    if (confirm != true ||
        !current() ||
        !_canUpgradeChecklist(idea) ||
        idea.contentRevision != revision) {
      return;
    }

    final content = (backend as WorkbenchVersionedContent).versionedContent;
    final mixed = backend as WorkbenchMixedContent;
    final workspace = _draftRuntimeFor(backend)?.editorDraftWorkspace;
    void explainDraft() {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            zh ? '请先完成这张卡片的草稿，再升级任务清单。' : 'Finish the draft for this card before upgrading its checklist.',
          ),
        ),
      );
    }

    // A draft may still be in memory, or appear while the host plans the
    // upgrade. The host also checks the durable draft at commit time.
    bool ready() {
      if (!current() ||
          !identical(_pluginBusyOwner, backend) ||
          !backend.writable ||
          !ideas.any((card) => identical(card, idea)) ||
          idea.contentRevision != revision ||
          idea.contentDeleted ||
          idea.versioned != null) {
        return false;
      }
      if (backend case WorkbenchContentRevisionSource source) {
        final known = source.knownContentRevision(idea.id);
        if ((known != null && known > revision) ||
            source.knownContentDeleted(idea.id) == true) {
          return false;
        }
      }
      if (workspace == null) return true;
      if (!workspace.isCurrent() ||
          workspace.preparingClose ||
          workspace.disposed) {
        return false;
      }
      if (workspace.sessions.any((s) => !s.disposed && s.cardId == idea.id)) {
        explainDraft();
        return false;
      }
      return true;
    }

    var submitted = false;
    var committed = false;
    Future<Idea?> upgrade() async {
      if (!ready()) return null;
      if (backend case WorkbenchEditorDraftSupport support) {
        final drafts = await support.editorDrafts.list();
        if (!ready()) return null;
        if (drafts.any((draft) => draft.cardId == idea.id && draft.active)) {
          explainDraft();
          return null;
        }
      }
      final plan = await content.planMigration(idea.id);
      if (!ready()) return null;
      if (plan.id != idea.id ||
          plan.operation.isEmpty ||
          plan.sourceRevision != revision) {
        throw StateError('Card changed before the upgrade');
      }
      submitted = true;
      final result = await content.migrate(plan);
      committed = true;
      if (!current()) return null;
      final updated = await mixed.workspaceRecord(result.current);
      if (!current()) return null;
      if (updated.id != idea.id ||
          updated.versioned == null ||
          !_acceptContentResult(updated, remove: updated.contentDeleted)) {
        throw const WorkbenchCommittedRefreshFailure('Newer view required');
      }
      return updated.contentDeleted ? null : updated;
    }

    Idea? upgraded;
    _pluginBusyOwner = backend;
    try {
      upgraded = await pendingUiWrites.track(upgrade());
    } catch (error) {
      if (!current()) return;
      await _refreshAfterEditorClose(backend, showFailure: false);
      if (!mounted || !current()) return;
      final message = committed || error is WorkbenchCommittedRefreshFailure
          ? (zh
                ? '清单已升级，当前视图未刷新。请重新打开卡片。'
                : 'Checklist upgraded. Reopen the card to refresh it.')
          : submitted
          ? (zh
                ? '无法确认升级结果。请重新打开卡片核对，系统不会自动重试。'
                : 'Upgrade unconfirmed. Reopen the card to check. No automatic retry.')
          : (zh
                ? '未提交升级。请重新打开卡片，检查最新内容和草稿。'
                : 'Upgrade not submitted. Reopen the card to check its content and drafts.');
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    } finally {
      if (current() && identical(_pluginBusyOwner, backend)) {
        _pluginBusyOwner = null;
      }
    }
    if (upgraded != null && current()) await openIdea(upgraded);
  }
}
