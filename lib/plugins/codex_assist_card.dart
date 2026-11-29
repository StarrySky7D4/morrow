import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:material_ui/material_ui.dart';
import 'package:morrow_core_client/ui.dart' show UiDocumentModel, UiNode, Kind;

import '../content/idea_markdown.dart';
import 'codex_assist.dart';
import 'codex_connection.dart';
import 'codex_connection_dialog.dart';
import 'codex_login.dart';
import 'credential_manager.dart';
import 'endpoint_control.dart';

typedef CodexDraftChoice = ({
  CodexProposal proposal,
  CodexCardSource source,
  bool create,
});

class CodexAssistCard extends StatefulWidget {
  const CodexAssistCard({
    super.key,
    required this.assist,
    required this.titles,
    required this.readSelection,
    this.initialCard,
    this.credentials,
    this.libraryDirectory,
  });
  final CodexAssist assist;
  final Map<String, String> titles;
  final CodexCardSource Function(String) readSelection;
  final String? initialCard, libraryDirectory;
  final WorkbenchCredentialControl? credentials;
  @override
  State<CodexAssistCard> createState() => _CodexAssistCardState();
}

class _CodexAssistCardState extends State<CodexAssistCard> {
  late final selected = <String>{
    if (widget.initialCard != null) widget.initialCard!,
  };
  final prompt = TextEditingController();
  final focus = FocusNode();
  final answerKey = GlobalKey();
  bool loaded = false, busy = true, pending = false, unconfirmed = false;
  String kind = 'codex.assist.ask',
      preview = '',
      notice = '',
      lastQuestion = '';
  String? previous;
  CodexCardSource? original;
  CodexProposal? result;
  CodexCatalog? catalog;
  UiDocumentModel? document;
  List<StoredEndpoint> endpoints = [];
  CodexConnection connection = const CodexConnection();
  Future<void> Function()? cancel;
  bool get zh => Localizations.localeOf(context).languageCode == 'zh';
  String t(String cn, String en) => zh ? cn : en;
  String get destination => connection.subscription
      ? t('Codex 登录', 'Codex sign-in')
      : connection.model;
  bool get singular =>
      kind == 'codex.assist.rewrite' || kind == 'codex.assist.breakdown';
  bool get editable => !busy && !unconfirmed && result == null;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!loaded) {
      loaded = true;
      unawaited(load());
    }
  }

  @override
  void dispose() {
    final stop = cancel;
    if (stop != null) unawaited(stop().catchError((Object _) {}));
    prompt.dispose();
    focus.dispose();
    super.dispose();
  }

  Future<void> load({bool enable = false}) async {
    setState(() {
      busy = true;
      notice = '';
    });
    try {
      final config = await CodexConnection.load(widget.libraryDirectory);
      final s = enable
          ? await widget.assist.enableBundled(
              withTransport: !config.subscription,
            )
          : await widget.assist.catalog();
      if (!mounted) return;
      UiDocumentModel? form;
      if (s.cardReady) {
        await widget.assist.requireBundled(s, withTransport: false);
        form = await widget.assist.card(s, zh);
      }
      final choices = await widget.assist.choices(s);
      if (mounted) {
        setState(() {
          catalog = s;
          document = form;
          connection = config;
          endpoints = choices;
        });
      }
    } catch (e) {
      if (mounted) setState(() => notice = message(e));
    } finally {
      if (mounted) setState(() => busy = false);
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
      ),
    );
    if (saved == null || !mounted) return;
    final changed =
        saved.subscription != connection.subscription ||
        saved.model != connection.model ||
        saved.url != connection.url ||
        saved.reference != connection.reference ||
        saved.api != connection.api;
    if (changed && (previous != null || result != null || unconfirmed)) {
      nextQuestion(follow: false);
    }
    await load();
  }

  Future<bool> consent(
    List<CodexCardSource> sources,
    bool shortened,
    String address,
  ) async =>
      await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(t('发送给 $destination？', 'Send to $destination?')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(address),
                const SizedBox(height: 10),
                Text(
                  sources.map((s) => s.title).join('\n'),
                  style: Theme.of(ctx).textTheme.titleSmall,
                ),
                const SizedBox(height: 8),
                Text(
                  t(
                    '将发送这些卡片的标题、正文、分类、阶段、待办、标识和版本，以及本次问题。',
                    'Send the selected titles, text, categories, stages, tasks, IDs and revisions with your question.',
                  ),
                ),
                if (previous != null)
                  Text(
                    t(
                      '包含上一次的提问和回答。',
                      'Includes the preceding question and answer.',
                    ),
                  ),
                if (shortened)
                  Text(t('部分卡片内容将截短。', 'Some card content will be shortened.')),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(t('取消', 'Cancel')),
            ),
            FilledButton(
              key: const ValueKey('codex-confirm'),
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(t('发送一次', 'Send once')),
            ),
          ],
        ),
      ) ??
      false;

  String message(Object error) {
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

  Future<void> send() async {
    final s = catalog;
    if (!editable || s == null || selected.isEmpty) return;
    final question = prompt.text.trim();
    if (kind == 'codex.assist.ask' && question.isEmpty) {
      focus.requestFocus();
      return;
    }
    if (utf8.encode(question).length > 4096) {
      setState(
        () => notice = t(
          '问题太长，请缩短后再发送（最多 4096 字节）。',
          'Shorten the question to 4096 bytes or fewer.',
        ),
      );
      return;
    }
    if (singular && selected.length != 1) {
      setState(
        () => notice = t('此操作需要选一张卡片。', 'Select one card for this action.'),
      );
      return;
    }
    final endpoint = endpoints
        .where((e) => CodexConnection.ref(e) == connection.reference)
        .firstOrNull;
    if (!connection.subscription &&
        (endpoint == null || connection.model.isEmpty || !s.ready)) {
      await settings();
      return;
    }
    final useSignIn = connection.subscription;
    final model = useSignIn ? 'codex' : connection.model;
    setState(() {
      busy = true;
      notice = '';
      preview = '';
    });
    CodexRequest? apiRun;
    CodexLogin? loginRun;
    try {
      final address = useSignIn
          ? null
          : CodexAddress.parse(connection.url, connection.api);
      final format = address?.api.name ?? 'responses';
      final sources = [for (final id in selected) widget.readSelection(id)];
      (Uint8List, bool) snapshot(List<CodexCardSource> cards) =>
          CodexAssist.contextBytes(
            kind,
            model,
            question,
            cards,
            format: format,
            previousAnswer: previous,
          );
      final (input, shortened) = snapshot(sources);
      if (!await consent(
            sources,
            shortened,
            useSignIn
                ? t('本机 Codex · ChatGPT 套餐', 'Local Codex · ChatGPT plan')
                : address!.origin + address.target,
          ) ||
          !mounted) {
        return;
      }
      final checked = await widget.assist.catalog();
      await widget.assist.requireBundled(checked, withTransport: !useSignIn);
      if (checked.revision != s.revision ||
          !checked.cardReady ||
          !listEquals(
            input,
            snapshot([for (final id in selected) widget.readSelection(id)]).$1,
          )) {
        throw StateError('selection changed');
      }
      if (!useSignIn &&
          !(await widget.assist.choices(checked)).any(
            (e) =>
                listEquals(e.reference, endpoint!.reference) &&
                e.revision == endpoint.revision &&
                e.policy.origin == address!.origin,
          )) {
        throw StateError('connection changed');
      }
      if (!mounted) return;
      final payload = await widget.assist.invoke(checked, kind, input);
      if (!mounted) return;
      void update(String text) {
        if (mounted && text != preview) setState(() => preview = text);
      }

      late String answer;
      if (useSignIn) {
        final body = jsonDecode(utf8.decode(payload)) as Map;
        loginRun = CodexLogin();
        setState(() {
          pending = true;
          cancel = loginRun!.cancel;
        });
        answer = await loginRun.run(
          body['instructions'] as String,
          body['input'] as String,
          update,
        );
      } else {
        apiRun = CodexRequest(widget.assist.io);
        setState(() {
          pending = true;
          cancel = apiRun!.cancel;
        });
        answer = await apiRun.run(
          checked,
          endpoint!,
          payload,
          update,
          target: address!.target,
          chat: address.api == CodexApi.chat,
        );
      }
      if (!mounted) return;
      final proposal = await widget.assist.proposal(checked, kind, answer);
      if (mounted) {
        setState(() {
          result = proposal;
          original = sources.first;
          lastQuestion = question.isEmpty ? actionLabel(kind) : question;
        });
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final ctx = answerKey.currentContext;
          if (ctx != null) {
            Scrollable.ensureVisible(
              ctx,
              duration: const Duration(milliseconds: 180),
            );
          }
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          unconfirmed = (apiRun?.sent ?? false) || (loginRun?.sent ?? false);
          notice = message(e);
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
          pending = false;
          cancel = null;
        });
      }
    }
  }

  String actionLabel(String action) =>
      document?.nodes.where((n) => n.action == action).firstOrNull?.label ?? '';
  String get answerText =>
      result?.body ??
      (result?.todos.isNotEmpty == true ? result!.todos.join('\n') : preview);
  void nextQuestion({required bool follow}) {
    setState(() {
      previous = follow ? '$lastQuestion\n\n$answerText' : null;
      result = null;
      original = null;
      preview = '';
      unconfirmed = false;
      notice = '';
      kind = 'codex.assist.ask';
      prompt.clear();
    });
    focus.requestFocus();
  }

  void review(bool create) => Navigator.pop(context, (
    proposal: result!,
    source: original!,
    create: create,
  ));

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context);
    final colors = style.colorScheme;
    final form = document;
    final field = form?.nodes
        .where((n) => n.kind == Kind.textInput && n.action == 'instruction')
        .firstOrNull;
    final ask = form?.nodes
        .where((n) => n.action == 'codex.assist.ask')
        .firstOrNull;
    final actions =
        form?.nodes.where(
          (n) =>
              n.kind == Kind.button &&
              codexActions.contains(n.action) &&
              n.action != 'codex.assist.ask',
        ) ??
        <UiNode>[];
    final addable = widget.titles.entries.where(
      (e) => !selected.contains(e.key),
    );
    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640, maxHeight: 750),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 18, 24, 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      t('卡片助手', 'Card assistant'),
                      style: style.textTheme.headlineSmall,
                    ),
                  ),
                  TextButton.icon(
                    key: const ValueKey('codex-connection'),
                    onPressed: busy ? null : settings,
                    icon: const Icon(Icons.tune, size: 18),
                    label: Text(t('模型连接', 'Model connection')),
                  ),
                  IconButton(
                    tooltip: t('关闭', 'Close'),
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const Divider(height: 20),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            t('参考卡片', 'Card context'),
                            style: style.textTheme.labelLarge,
                          ),
                          for (final id in selected)
                            InputChip(
                              label: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: 300,
                                ),
                                child: Text(
                                  widget.titles[id] ?? id,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              onDeleted: editable
                                  ? () => setState(() {
                                      selected.remove(id);
                                      previous = null;
                                    })
                                  : null,
                            ),
                          if (addable.isNotEmpty && selected.length < 16)
                            PopupMenuButton<String>(
                              key: const ValueKey('codex-add-card'),
                              enabled: editable,
                              tooltip: t('添加卡片', 'Add card'),
                              icon: const Icon(Icons.add_circle_outline),
                              itemBuilder: (_) => [
                                for (final e in addable)
                                  PopupMenuItem(
                                    value: e.key,
                                    child: Text(
                                      e.value,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                              ],
                              onSelected: (id) => setState(() {
                                selected.add(id);
                                previous = null;
                              }),
                            ),
                        ],
                      ),
                      if (selected.isEmpty)
                        Text(
                          t(
                            '选择作为参考的卡片。',
                            'Choose the cards to use as context.',
                          ),
                          style: style.textTheme.bodySmall,
                        ),
                      const SizedBox(height: 12),
                      if (form == null && catalog != null && !busy) ...[
                        Text(
                          t(
                            '启用随包的卡片助手，即可就所选内容提问。',
                            'Enable the bundled card assistant to ask about the selected content.',
                          ),
                        ),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: FilledButton(
                            key: const ValueKey('codex-enable'),
                            onPressed: () => load(enable: true),
                            child: Text(
                              catalog!.find(codexPluginId) == null
                                  ? t('启用卡片助手', 'Enable card assistant')
                                  : t(
                                      '更新并启用卡片助手',
                                      'Update and enable card assistant',
                                    ),
                            ),
                          ),
                        ),
                      ],
                      if (field != null && ask != null) ...[
                        if (previous != null)
                          Align(
                            alignment: Alignment.centerLeft,
                            child: InputChip(
                              label: Text(
                                t('含上次问答', 'Previous exchange included'),
                              ),
                              onDeleted: editable
                                  ? () => setState(() => previous = null)
                                  : null,
                            ),
                          ),
                        TextField(
                          key: const ValueKey('codex-prompt'),
                          controller: prompt,
                          focusNode: focus,
                          enabled: editable,
                          minLines: 2,
                          maxLines: 5,
                          decoration: InputDecoration(
                            labelText: t('你的问题', 'Your question'),
                            hintText: field.label,
                            border: const OutlineInputBorder(),
                          ),
                          onChanged: (_) => setState(() {}),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            for (final node in actions)
                              ChoiceChip(
                                label: Text(node.label),
                                selected: kind == node.action,
                                onSelected: editable && node.enabled
                                    ? (on) => setState(
                                        () => kind = on
                                            ? node.action
                                            : 'codex.assist.ask',
                                      )
                                    : null,
                              ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                destination,
                                style: style.textTheme.bodySmall,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (pending)
                              TextButton.icon(
                                onPressed: cancel,
                                icon: const Icon(Icons.stop, size: 16),
                                label: Text(t('停止', 'Stop')),
                              )
                            else
                              FilledButton.icon(
                                key: const ValueKey('codex-send'),
                                onPressed:
                                    editable &&
                                        selected.isNotEmpty &&
                                        (!singular || selected.length == 1) &&
                                        (kind != 'codex.assist.ask' ||
                                            prompt.text.trim().isNotEmpty)
                                    ? send
                                    : null,
                                icon: const Icon(Icons.arrow_upward, size: 18),
                                label: Text(ask.label),
                              ),
                          ],
                        ),
                      ],
                      if (busy)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 8),
                          child: LinearProgressIndicator(),
                        ),
                      if (notice.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: SelectableText(
                            notice,
                            style: TextStyle(color: colors.error),
                          ),
                        ),
                      if (unconfirmed)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton(
                            onPressed: () => nextQuestion(follow: false),
                            child: Text(t('开始新的提问', 'Start a new question')),
                          ),
                        ),
                      if (!busy && catalog == null)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton(
                            onPressed: load,
                            child: Text(t('重新加载', 'Reload')),
                          ),
                        ),
                      if (result != null || preview.isNotEmpty) ...[
                        const Divider(height: 24),
                        Row(
                          key: answerKey,
                          children: [
                            Expanded(
                              child: Text(
                                t('回答', 'Answer'),
                                style: style.textTheme.titleMedium,
                              ),
                            ),
                            IconButton(
                              tooltip: t('复制回答', 'Copy answer'),
                              onPressed: () => Clipboard.setData(
                                ClipboardData(text: answerText),
                              ),
                              icon: const Icon(Icons.copy_outlined, size: 17),
                            ),
                          ],
                        ),
                        if (result == null)
                          SelectableText(preview)
                        else if (result!.todos.isNotEmpty)
                          for (final step in result!.todos)
                            ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              leading: const Icon(
                                Icons.check_box_outline_blank,
                                size: 18,
                              ),
                              title: SelectableText(step),
                            )
                        else
                          IdeaMarkdown(data: answerText),
                      ],
                    ],
                  ),
                ),
              ),
              if (result != null) ...[
                const Divider(),
                Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    TextButton(
                      key: const ValueKey('codex-follow-up'),
                      onPressed: () => nextQuestion(follow: true),
                      child: Text(t('继续追问', 'Ask a follow-up')),
                    ),
                    if (singular)
                      TextButton(
                        onPressed: () => review(false),
                        child: Text(t('在原卡草稿中审阅', 'Review in original draft')),
                      ),
                    FilledButton.tonal(
                      onPressed: () => review(true),
                      child: Text(t('在新卡草稿中审阅', 'Review in new draft')),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
