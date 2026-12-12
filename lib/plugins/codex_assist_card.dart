import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:morrow_core_client/ui.dart' show UiDocumentModel, Kind;

import '../content/idea_markdown.dart';
import 'codex_assist.dart';
import 'codex_connection.dart';
import 'codex_connection_dialog.dart';
import 'codex_conversation_run.dart';
import 'codex_reference.dart';
import 'codex_session_controls.dart';
import 'codex_model_picker.dart';
import 'codex_read_tool.dart';
import 'codex_sessions.dart';
import 'credential_manager.dart';
import 'endpoint_control.dart';

class CodexAssistCard extends StatefulWidget {
  const CodexAssistCard({
    super.key,
    required this.assist,
    required this.book,
    required this.titles,
    required this.readSelection,
    required this.openReference,
    required this.flip,
    required this.review,
    this.credentials,
    this.libraryDirectory,
  });
  final CodexAssist assist;
  final CodexSessions book;
  final Map<String, String> titles;
  final CodexCardSource Function(String) readSelection;
  final void Function(String) openReference;
  final Future<void> Function(
    CodexProposal proposal,
    CodexTurn turn,
    bool create,
  )
  review;
  final VoidCallback flip;
  final WorkbenchCredentialControl? credentials;
  final String? libraryDirectory;
  @override
  State<CodexAssistCard> createState() => _CodexAssistCardState();
}

class _CodexAssistCardState extends State<CodexAssistCard> {
  final prompt = TextEditingController(),
      focus = FocusNode(),
      scroll = ScrollController();
  CodexCatalog? catalog;
  CodexRequest? _modelLookup;
  Future<void>? _lookupFinished;
  UiDocumentModel? form;
  List<StoredEndpoint> endpoints = [];
  CodexConnection connection = const CodexConnection();
  String notice = '';
  bool loading = true, following = true, scrollQueued = false;
  String? displayed, language;
  CodexSessions get book => widget.book;
  String t(String zh, String en) =>
      Localizations.localeOf(context).languageCode == 'zh' ? zh : en;
  String get selectedModel =>
      book.current?.models[connection.modelKey] ??
      (connection.subscription ? '' : connection.model);
  String get destination => selectedModel.isNotEmpty
      ? selectedModel
      : connection.subscription
      ? t('本机 Codex · 默认', 'Local Codex · default')
      : connection.model;

  Future<List<CodexModelOption>> Function()? _remoteModels(
    CodexConnection config,
  ) {
    if (config.subscription) return null;
    final e = endpoints
        .where((v) => CodexConnection.ref(v) == config.reference)
        .firstOrNull;
    if (e == null || !e.policy.methods.contains('GET')) return null;
    final address = CodexAddress.parse(config.url, config.api);
    final base = address.target.substring(
      0,
      address.target.length - address.api.suffix.length,
    );
    final service = widget.assist, state = catalog!;
    return () async {
      final request = _modelLookup = CodexRequest(service.io);
      final lookup = request.modelList(state, e, '${base}models');
      _lookupFinished = lookup.then<void>((_) {}, onError: (Object _) {});
      final ids = await lookup;
      return [for (final id in ids) (id: id, label: id, isDefault: false)];
    };
  }

  Future<void> pickModel(CodexSession s) async {
    final config = connection, b = book;
    if (!config.subscription && config.url.isEmpty) {
      await settings();
      return;
    }
    final model = await showDialog<String>(
      context: context,
      builder: (_) => CodexModelPicker(
        t: t,
        local: config.subscription,
        current: selectedModel,
        saved: [
          if (!config.subscription) config.model,
          for (final entry in b.items)
            if (entry.models[config.modelKey] case final String id) id,
        ],
        remote: catalog == null ? null : _remoteModels(config),
      ),
    );
    final cleanup = _lookupFinished;
    if (cleanup != null) {
      await _modelLookup?.cancel();
      await cleanup;
      _modelLookup = null;
      _lookupFinished = null;
    }
    if (model == null || !mounted || b.current != s) return;
    s.models[config.modelKey] = model;
    await b.meta(s);
    b.changed();
  }

  Future<void> manage(CodexSession s, String action) async {
    switch (action) {
      case 'rename':
        await renameCodexSession(context, book, s, t);
      case 'archive':
        await book.archive(s, true);
      case 'archived':
        await showCodexArchive(context, book, t);
      case 'delete':
        await deleteCodexSession(context, book, s, t);
    }
  }

  Future<void> longText(String text, {CodexSession? edit}) async {
    final b = book;
    await showDialog<void>(
      context: context,
      builder: (c) => Dialog(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 860, maxHeight: 650),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        edit != null
                            ? t('编辑长文', 'Edit long message')
                            : t('完整问题', 'Full question'),
                        style: Theme.of(c).textTheme.titleMedium,
                      ),
                    ),
                    IconButton(
                      key: const ValueKey('codex-long-close'),
                      tooltip: t('完成', 'Done'),
                      icon: const Icon(Icons.check),
                      onPressed: () => Navigator.pop(c),
                    ),
                  ],
                ),
                Expanded(
                  child: edit == null
                      ? SingleChildScrollView(child: SelectableText(text))
                      : TextFormField(
                          key: const ValueKey('codex-long-field'),
                          initialValue: text,
                          autofocus: true,
                          expands: true,
                          minLines: null,
                          maxLines: null,
                          textAlignVertical: TextAlignVertical.top,
                          decoration: const InputDecoration(
                            border: OutlineInputBorder(),
                          ),
                          onChanged: (v) {
                            edit.draft = v;
                            b.modify(edit, notify: false);
                          },
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (mounted) update();
  }

  @override
  void initState() {
    super.initState();
    if (widget.assist.androidBundled) {
      connection = const CodexConnection(subscription: false);
    }
    book.addListener(update);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final lang = Localizations.localeOf(context).languageCode;
    if (lang != language) {
      language = lang;
      unawaited(load());
    }
  }

  @override
  void dispose() {
    book.removeListener(update);
    unawaited(_modelLookup?.cancel().catchError((Object _) {}));
    prompt.dispose();
    focus.dispose();
    scroll.dispose();
    super.dispose();
  }

  void update() {
    if (!mounted) return;
    final s = book.current;
    if (s != null && (displayed != s.id || s.draft != prompt.text)) {
      if (displayed != s.id) {
        following = true;
        notice = '';
      }
      displayed = s.id;
      prompt.value = TextEditingValue(
        text: s.draft,
        selection: TextSelection.collapsed(offset: s.draft.length),
      );
    }
    setState(() {});
    if (following && !scrollQueued) {
      scrollQueued = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        scrollQueued = false;
        if (mounted && following && scroll.hasClients) {
          scroll.jumpTo(scroll.position.minScrollExtent);
        }
      });
    }
  }

  Future<void> load({bool enable = false}) async {
    final b = book,
        service = widget.assist,
        lib = widget.libraryDirectory,
        zh = language == 'zh';
    if (mounted) {
      setState(() {
        loading = true;
        notice = '';
      });
    }
    try {
      await b.ready();
      final config = await CodexConnection.load(
        lib,
        androidFiles: service.androidBundled ? b.files : null,
      );
      var state = enable
          ? await service.enableBundled(withTransport: !config.subscription)
          : await service.catalog();
      final installed = state.find(codexPluginId);
      if (installed?.enabled == true &&
          CodexAssist.canUpgrade(installed!.version)) {
        state = await service.enableBundled(withTransport: false);
      }
      UiDocumentModel? doc;
      if (state.cardReady) {
        await service.requireBundled(state, withTransport: false);
        doc = await service.card(state, zh);
      }
      final list = await service.choices(state);
      if (mounted) {
        catalog = state;
        connection = config;
        form = doc;
        endpoints = list;
      }
    } catch (e) {
      if (mounted) notice = message(e);
    } finally {
      if (mounted) {
        loading = false;
        update();
      }
    }
  }

  Future<void> settings() async {
    final saved = await showDialog<CodexConnection>(
      context: context,
      barrierDismissible: false,
      builder: (_) => CodexConnectionDialog(
        connection: connection,
        assist: widget.assist,
        endpoints: endpoints,
        credentials: widget.credentials,
        library: widget.libraryDirectory,
        androidFiles: widget.assist.androidBundled ? book.files : null,
      ),
    );
    if (saved != null && mounted) await load();
  }

  String label(String action) =>
      form?.nodes.where((n) => n.action == action).firstOrNull?.label ?? action;
  Future<void> send() async {
    if (_lookupFinished case final pending?) {
      await pending;
      if (!mounted) return;
    }
    final b = book,
        s = b.current,
        state = catalog,
        service = widget.assist,
        config = connection,
        source = widget.readSelection;
    if (s == null ||
        state == null ||
        loading ||
        b.runningId != null ||
        form == null) {
      return;
    }
    final action = s.action;
    final question = prompt.text.trim().isEmpty && action != 'codex.assist.ask'
        ? label(action)
        : prompt.text.trim();
    if (question.isEmpty) {
      focus.requestFocus();
      return;
    }
    if ((action == 'codex.assist.rewrite' ||
                action == 'codex.assist.breakdown') &&
            s.references.length != 1 ||
        action == 'codex.assist.summarize' && s.references.isEmpty) {
      setState(
        () => notice = t(
          '请为此操作选择相应的参考卡片。',
          'Choose the reference cards for this action.',
        ),
      );
      return;
    }
    final endpoint = endpoints
        .where((e) => CodexConnection.ref(e) == config.reference)
        .firstOrNull;
    if (!config.subscription && (endpoint == null || !state.ready)) {
      await settings();
      return;
    }
    final provider = config.subscription
        ? 'codex'
        : jsonEncode([config.url, config.model, config.reference]);
    if (s.provider.isNotEmpty &&
        s.provider != provider &&
        s.turns!.isNotEmpty) {
      final approve = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(
            t(
              '使用新连接继续此会话？',
              'Continue this conversation with a new connection?',
            ),
          ),
          content: Text(
            t(
              '本次发送允许 $destination 读取此会话的历史及列出的卡片引用。',
              'This send allows $destination to use this conversation and the listed references.',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: Text(t('取消', 'Cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text(t('确认发送', 'Confirm send')),
            ),
          ],
        ),
      );
      if (approve != true ||
          !mounted ||
          b.current != s ||
          b.runningId != null) {
        return;
      }
    }
    final run = CodexConversationRun(service, state, config, endpoint);
    final errors = t('本次请求中断。', 'The request was interrupted.');
    CodexTurn? turn;
    var lastWrite = DateTime.now();
    try {
      following = true;
      notice = '';
      s.provider = provider;
      b.stopRunning = run.cancel;
      turn = await b.begin(s, question, action);
      final current = turn;
      final reader = CodexReferenceReader(s, current, source);
      final answer = await run.run(b, s, current, reader, (text) {
        if (run.stopped || current.answer == text) return;
        current.answer = text;
        b.changed();
        if (DateTime.now().difference(lastWrite).inMilliseconds > 500) {
          lastWrite = DateTime.now();
          unawaited(b.record(s, current).catchError((Object _) {}));
        }
      });
      if (run.stopped) {
        current.status = CodexTurnStatus.stopped;
      } else {
        current.answer = answer;
        current.status = CodexTurnStatus.complete;
      }
    } catch (e) {
      if (turn != null) {
        turn.status = run.stopped
            ? CodexTurnStatus.stopped
            : CodexTurnStatus.failed;
        turn.notice = run.stopped ? '' : (mounted ? message(e) : errors);
      } else if (mounted) {
        notice = message(e);
      }
    } finally {
      if (turn != null) {
        try {
          await b.record(s, turn);
        } catch (_) {
          // The per-turn write error is retained by the session store.
        }
      }
      if (b.runningId == s.id) b.runningId = null;
      b.stopRunning = null;
      b.changed();
    }
  }

  Future<void> review(CodexTurn turn, bool create) async {
    try {
      final proposal = await widget.assist.proposal(
        catalog!,
        turn.action,
        turn.answer,
      );
      if (mounted) await widget.review(proposal, turn, create);
    } catch (e) {
      if (mounted) setState(() => notice = message(e));
    }
  }

  String message(Object error) {
    if (error == CodexTransferFailure.limit) {
      return t(
        '数据量超出连接上限，未能确认完整回复。可缩短问题或要求模型简短回答。本次请求未自动重发。',
        'The connection reached its data limit. A complete reply could not be confirmed. Try a shorter question or ask for a brief reply. No automatic retry was made.',
      );
    }
    if (error == CodexTransferFailure.deadline) {
      return t(
        '等待模型响应超时，服务可能仍在处理。本次请求未自动重发。',
        'The request timed out. The service may still be processing it. No automatic retry was made.',
      );
    }
    final s = error.toString();
    if (s.contains('codex_missing')) {
      return t(
        '此电脑上未找到 Codex。请安装 Codex 客户端，或从「模型连接」选择 API。',
        'Codex was not found. Install the Codex client or select API in Model connection.',
      );
    }
    if (s.contains('codex_sign_in')) {
      return t(
        '请先在本机 Codex 登录 ChatGPT 账号，再发送。',
        'Sign in to ChatGPT in the local Codex client first.',
      );
    }
    if (s.contains('codex_allowance') ||
        s.contains('codex_account_unavailable')) {
      return t(
        '暂时无法确认套餐内可用额度。可在 Codex 查看登录和用量后重试。',
        'Included usage could not be confirmed. Check your Codex sign-in and usage.',
      );
    }
    if (s.contains('HTTP 401') || s.contains('HTTP 403')) {
      return t(
        '服务拒绝了身份验证。请在「模型连接」检查 API Key。',
        'Authentication was rejected. Check the API key in Model connection.',
      );
    }
    if (s.contains('codex_model_unavailable')) {
      return t(
        '当前连接无法使用所选模型，请重新选择。',
        'This connection cannot use the selected model. Choose another model.',
      );
    }
    if (s.contains('HTTP 404')) {
      return t(
        '服务未找到该接口或模型。请检查地址、接口格式和模型名。',
        'The endpoint or model was not found. Check the URL, format and model.',
      );
    }
    if (s.contains('HTTP 429')) {
      return t(
        '服务已限流或额度不足，请查看服务用量。',
        'The service reported a rate or usage limit.',
      );
    }
    if (s.contains('HTTP 5')) {
      return t('模型服务暂时不可用。', 'The model service is temporarily unavailable.');
    }
    if (s.contains('changed')) {
      return t(
        '卡片或服务已变更，请重新打开后核对。',
        'The cards or connection changed. Reopen and review.',
      );
    }
    if (s.contains('cancelled')) {
      return t('已停止本次请求。', 'This request was stopped.');
    }
    if (s.contains('limit') || error is FormatException) {
      return t(
        '输入或回答超出限制，或服务返回了不完整的内容。',
        'The input or answer exceeded a limit, or the service returned an incomplete response.',
      );
    }
    return t(
      '这次操作未能完成。请检查模型连接后重试。',
      'This operation could not finish. Check the model connection before trying again.',
    );
  }

  Future<void> settingAction(Future<void> Function() change) async {
    try {
      await change();
    } catch (e) {
      if (mounted) setState(() => notice = message(e));
    }
  }

  Widget turnView(CodexTurn v) {
    final colors = Theme.of(context).colorScheme;
    final complete = v.status == CodexTurnStatus.complete;
    final status = switch (v.status) {
      CodexTurnStatus.sending =>
        v.answer.isEmpty
            ? t('等待回答…', 'Waiting for reply…')
            : t('正在回答', 'Writing'),
      CodexTurnStatus.stopped => t('已停止', 'Stopped'),
      CodexTurnStatus.interrupted => t('上次生成已中断', 'Previous reply interrupted'),
      CodexTurnStatus.failed =>
        v.notice.isEmpty ? t('请求失败', 'Request failed') : v.notice,
      CodexTurnStatus.complete => '',
    };
    return Padding(
      key: ValueKey('codex-turn-${v.number}'),
      padding: const EdgeInsets.fromLTRB(0, 8, 0, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.centerRight,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: colors.primaryContainer,
                borderRadius: BorderRadius.circular(14),
              ),
              child: v.question.length <= 1800
                  ? SelectableText(v.question)
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SelectableText(
                          '${String.fromCharCodes(v.question.runes.take(420))}…',
                        ),
                        TextButton(
                          onPressed: () => longText(v.question),
                          child: Text(t('查看完整问题', 'Read full question')),
                        ),
                      ],
                    ),
            ),
          ),
          if (v.references.isNotEmpty)
            Align(
              alignment: Alignment.centerRight,
              child: Text(
                v.references.values.join(' · '),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelSmall,
              ),
            ),
          const SizedBox(height: 9),
          if (v.answer.isNotEmpty)
            if (complete)
              IdeaMarkdown(
                key: ValueKey('codex-answer-${v.number}'),
                data: v.answer,
              )
            else
              SelectableText(
                v.answer,
                key: ValueKey('codex-answer-${v.number}'),
              ),
          if (status.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                status,
                style: Theme.of(context).textTheme.labelSmall,
              ),
            ),
          if (v.answer.isNotEmpty)
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                IconButton(
                  tooltip: t('复制回答', 'Copy answer'),
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.copy_outlined, size: 15),
                  onPressed: () =>
                      Clipboard.setData(ClipboardData(text: v.answer)),
                ),
                if (complete)
                  TextButton(
                    onPressed: () => review(v, true),
                    child: Text(t('存为新卡', 'Review in new draft')),
                  ),
                if (complete &&
                    v.sourceStamp.isNotEmpty &&
                    (v.action == 'codex.assist.rewrite' ||
                        v.action == 'codex.assist.breakdown'))
                  TextButton(
                    onPressed: () => review(v, false),
                    child: Text(t('审阅原卡修改', 'Review in original draft')),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final s = book.current;
    final currentTurns = s?.turns ?? [];
    final running = book.runningId != null;
    final doc = form;
    final actions =
        doc?.nodes
            .where(
              (n) =>
                  n.kind == Kind.button &&
                  codexActions.contains(n.action) &&
                  n.action != 'codex.assist.ask',
            )
            .toList() ??
        [];
    return Material(
      color: colors.surface,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.forum_outlined, size: 19),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    t('Codex 对话', 'Codex conversations'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  key: const ValueKey('codex-connection'),
                  tooltip: t('模型连接', 'Model connection'),
                  onPressed: loading || running ? null : settings,
                  icon: const Icon(Icons.tune, size: 19),
                ),
                IconButton(
                  key: const ValueKey('codex-flip-back'),
                  tooltip: t('翻回外观设置', 'Show appearance'),
                  onPressed: widget.flip,
                  icon: const Icon(Icons.flip_to_back_outlined, size: 19),
                ),
              ],
            ),
            if (s != null)
              Row(
                children: [
                  Expanded(
                    child: DropdownButton<String>(
                      key: const ValueKey('codex-sessions'),
                      isExpanded: true,
                      value: s.id,
                      items: [
                        for (final item in book.items.where(
                          (i) => !i.archived || i == s,
                        ))
                          DropdownMenuItem(
                            value: item.id,
                            child: Text(
                              (item.title.isEmpty
                                      ? t('新会话', 'New conversation')
                                      : item.title) +
                                  (book.runningId == item.id ? ' …' : ''),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (id) {
                        if (id != null && id != s.id) {
                          unawaited(
                            settingAction(
                              () => book.select(
                                book.items.singleWhere((v) => v.id == id),
                              ),
                            ),
                          );
                        }
                      },
                    ),
                  ),
                  IconButton(
                    key: const ValueKey('codex-new-session'),
                    tooltip: t('新建会话', 'New conversation'),
                    onPressed: () => settingAction(() async {
                      await book.create();
                      if (mounted) focus.requestFocus();
                    }),
                    icon: const Icon(Icons.add, size: 20),
                  ),
                  PopupMenuButton<String>(
                    key: const ValueKey('codex-session-menu'),
                    tooltip: t('会话管理', 'Manage conversation'),
                    icon: const Icon(Icons.more_horiz, size: 20),
                    itemBuilder: (_) => [
                      PopupMenuItem(
                        value: 'rename',
                        child: Text(t('重命名', 'Rename')),
                      ),
                      PopupMenuItem(
                        value: 'archive',
                        enabled: book.runningId != s.id,
                        child: Text(t('归档', 'Archive')),
                      ),
                      PopupMenuItem(
                        value: 'archived',
                        child: Text(t('已归档会话', 'Archived conversations')),
                      ),
                      PopupMenuItem(
                        value: 'delete',
                        enabled: book.runningId != s.id,
                        child: Text(t('删除会话', 'Delete conversation')),
                      ),
                    ],
                    onSelected: (a) => settingAction(() => manage(s, a)),
                  ),
                ],
              ),
            if (loading) const LinearProgressIndicator(),
            if (!loading && doc == null && catalog != null)
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton.tonal(
                  key: const ValueKey('codex-enable'),
                  onPressed: () => load(enable: true),
                  child: Text(t('启用会话助手', 'Enable conversation assistant')),
                ),
              ),
            if (notice.isNotEmpty || book.saveFailed)
              Text(
                notice.isNotEmpty
                    ? notice
                    : t(
                        '会话保存失败，请检查可用空间。',
                        'Could not save the conversation. Check available space.',
                      ),
                style: TextStyle(color: colors.error),
              ),
            const Divider(height: 12),
            Expanded(
              child: NotificationListener<UserScrollNotification>(
                onNotification: (n) {
                  following = n.metrics.extentBefore < 40;
                  return false;
                },
                child: ListView.builder(
                  key: ValueKey('codex-messages-${s?.id}'),
                  controller: scroll,
                  reverse: true,
                  itemCount: currentTurns.length,
                  itemBuilder: (_, i) =>
                      turnView(currentTurns[currentTurns.length - 1 - i]),
                ),
              ),
            ),
            const Divider(height: 10),
            if (s != null) ...[
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 88),
                child: SingleChildScrollView(
                  child: Wrap(
                    spacing: 4,
                    runSpacing: 2,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (widget.titles.isNotEmpty && s.references.length < 16)
                        PopupMenuButton<String>(
                          key: const ValueKey('codex-add-card'),
                          tooltip: t('添加卡片引用', 'Add card reference'),
                          icon: const Icon(Icons.attach_file, size: 18),
                          itemBuilder: (_) => [
                            for (final e in widget.titles.entries.where(
                              (e) => !s.references.containsKey(e.key),
                            ))
                              PopupMenuItem(
                                value: e.key,
                                child: Text(
                                  e.value,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                          onSelected: (id) =>
                              book.attach(s, id, widget.titles[id]!),
                        ),
                      if (s.references.isEmpty)
                        Text(
                          t('拖入卡片作为引用', 'Drop a card to reference it'),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      for (final ref in s.references.entries)
                        InputChip(
                          tooltip: t(
                            '打开引用卡片 · 本轮可按需读取',
                            'Open linked card · available on demand for this turn',
                          ),
                          onPressed: widget.titles.containsKey(ref.key)
                              ? () => widget.openReference(ref.key)
                              : null,
                          visualDensity: VisualDensity.compact,
                          label: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 145),
                            child: Text(
                              widget.titles[ref.key] ?? ref.value,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          onDeleted: () {
                            s.references.remove(ref.key);
                            book.modify(s);
                          },
                        ),
                    ],
                  ),
                ),
              ),
              if (s.action != 'codex.assist.ask')
                Align(
                  alignment: Alignment.centerLeft,
                  child: InputChip(
                    label: Text(label(s.action)),
                    onDeleted: () {
                      s.action = 'codex.assist.ask';
                      book.modify(s);
                    },
                  ),
                ),
              CallbackShortcuts(
                bindings: {
                  const SingleActivator(
                    LogicalKeyboardKey.enter,
                    control: true,
                  ): () {
                    if (!prompt.value.composing.isValid) unawaited(send());
                  },
                },
                child: TextField(
                  key: const ValueKey('codex-prompt'),
                  focusNode: focus,
                  controller: prompt,
                  minLines: 1,
                  maxLines: 4,
                  decoration: InputDecoration(
                    hintText: t('输入问题…', 'Ask a question…'),
                    suffixIcon: IconButton(
                      key: const ValueKey('codex-long-edit'),
                      tooltip: t('展开输入框', 'Expand message editor'),
                      icon: const Icon(Icons.open_in_full, size: 16),
                      onPressed: () => longText(s.draft, edit: s),
                    ),
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                  onChanged: (value) {
                    s.draft = value;
                    book.modify(s, notify: false);
                    setState(() {});
                  },
                ),
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  if (actions.isNotEmpty)
                    PopupMenuButton<String>(
                      key: const ValueKey('codex-actions'),
                      tooltip: t('卡片操作', 'Card actions'),
                      icon: const Icon(Icons.auto_fix_high_outlined, size: 17),
                      itemBuilder: (_) => [
                        for (final n in actions)
                          PopupMenuItem(value: n.action, child: Text(n.label)),
                      ],
                      onSelected: (a) {
                        s.action = a;
                        book.modify(s);
                        focus.requestFocus();
                      },
                    ),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Tooltip(
                        message: t('选择模型', 'Choose model'),
                        child: TextButton(
                          key: const ValueKey('codex-model-picker'),
                          onPressed: running || loading
                              ? null
                              : () => settingAction(() => pickModel(s)),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: Text(
                                  destination,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const Icon(Icons.arrow_drop_down, size: 17),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (book.runningId == s.id)
                    TextButton.icon(
                      key: const ValueKey('codex-stop'),
                      icon: const Icon(Icons.stop, size: 15),
                      label: Text(t('停止', 'Stop')),
                      onPressed: book.stopRunning,
                    )
                  else
                    FilledButton(
                      key: const ValueKey('codex-send'),
                      onPressed:
                          !running &&
                              !loading &&
                              doc != null &&
                              (prompt.text.trim().isNotEmpty ||
                                  s.action != 'codex.assist.ask')
                          ? send
                          : null,
                      child: Text(t('发送', 'Send')),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
