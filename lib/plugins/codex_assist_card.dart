import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:morrow_plugin_ui/morrow_plugin_ui.dart';

import 'codex_assist.dart';
import 'credential_manager.dart';
import 'endpoint_control.dart';
import 'endpoint_manager.dart';

typedef CodexDraftChoice = ({
  CodexProposal proposal,
  CodexCardSource source,
  bool create,
});

/// The guest supplies the interactive form. Destination, consent and draft
/// controls stay on the trusted side of the visible card.
class CodexAssistCard extends StatefulWidget {
  const CodexAssistCard({
    super.key,
    required this.assist,
    required this.titles,
    required this.readSelection,
    this.initialCard,
    this.credentials,
  });
  final CodexAssist assist;
  final Map<String, String> titles;
  final CodexCardSource Function(String) readSelection;
  final String? initialCard;
  final WorkbenchCredentialControl? credentials;
  @override
  State<CodexAssistCard> createState() => _CodexAssistCardState();
}

class _CodexAssistCardState extends State<CodexAssistCard> {
  late final selected = <String>{
    if (widget.initialCard != null) widget.initialCard!,
  };
  late bool zh;
  bool busy = true, loaded = false, uncertain = false;
  String model = '', instruction = '', preview = '', notice = '';
  CodexCatalog? catalog;
  UiDocumentModel? document;
  List<StoredEndpoint> endpoints = [];
  StoredEndpoint? endpoint;
  CodexRequest? request;
  CodexProposal? result;
  CodexCardSource? original;
  String? action;
  String t(String cn, String en) => zh ? cn : en;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    zh = Localizations.localeOf(context).languageCode == 'zh';
    if (!loaded) {
      loaded = true;
      unawaited(load());
    }
  }

  @override
  void dispose() {
    final pending = request;
    if (pending != null) unawaited(pending.cancel().catchError((Object _) {}));
    super.dispose();
  }

  Future<void> load({bool enable = false}) async {
    if (!mounted) return;
    setState(() {
      busy = true;
      notice = '';
    });
    try {
      final s = enable
          ? await widget.assist.enableBundled()
          : await widget.assist.catalog();
      if (!mounted) return;
      UiDocumentModel? form;
      List<StoredEndpoint> choices = [];
      if (s.ready) {
        await widget.assist.requireBundled(s);
        form = await widget.assist.card(s, zh);
        choices = await widget.assist.choices(s);
      }
      if (mounted) {
        setState(() {
          catalog = s;
          document = form;
          endpoints = choices;
          endpoint =
              choices
                  .where((e) => listEquals(e.reference, endpoint?.reference))
                  .firstOrNull ??
              choices.firstOrNull;
        });
      }
    } catch (e) {
      if (mounted) setState(() => notice = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<bool> confirm(String title, String body, String button) async =>
      await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(title),
          content: SingleChildScrollView(child: Text(body)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(t('取消', 'Cancel')),
            ),
            FilledButton(
              key: const ValueKey('codex-confirm'),
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(button),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> settings() async {
    final s = catalog!;
    final colors = Theme.of(context).colorScheme;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t('服务与凭据', 'Endpoint and credentials')),
        content: SizedBox(
          width: 600,
          child: SingleChildScrollView(
            child: Column(
              children: [
                if (widget.credentials != null)
                  CredentialManager(
                    backend: widget.credentials!,
                    ink: colors.onSurface,
                    muted: colors.onSurfaceVariant,
                    line: colors.outlineVariant,
                    radius: BorderRadius.circular(10),
                  ),
                EndpointManager(
                  backend: widget.assist.endpoints,
                  plugins: [s.find(codexTransportId)!],
                  registryRevision: s.revision,
                  credentialBackend: widget.credentials,
                  ink: colors.onSurface,
                  muted: colors.onSurfaceVariant,
                  line: colors.outlineVariant,
                  radius: BorderRadius.circular(10),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(t('完成', 'Done')),
          ),
        ],
      ),
    );
    if (mounted) await load();
  }

  Future<void> generate(String kind) async {
    if (busy || uncertain || result != null || !codexActions.contains(kind)) {
      return;
    }
    final dest = endpoint, state = catalog;
    if (dest == null ||
        state == null ||
        model.trim().isEmpty ||
        selected.isEmpty ||
        (kind != 'codex.assist.summarize' && selected.length != 1)) {
      setState(
        () => notice = t(
          '请选择服务、填写模型名。改写和拆解各选一张卡片。',
          'Select an endpoint and enter a model. Rewrite and breakdown use one card.',
        ),
      );
      return;
    }
    setState(() {
      busy = true;
      notice = '';
      preview = '';
    });
    var posted = false;
    try {
      final sources = [for (final id in selected) widget.readSelection(id)];
      final (input, truncated) = CodexAssist.contextBytes(
        kind,
        model,
        instruction,
        sources,
      );
      final names = sources.map((s) => s.title).join('\n');
      final consent =
          '${dest.policy.origin}/v1/responses\n${model.trim()}\n\n$names\n\n${t("将发送所选卡片的标题、正文、类别、阶段、待办、卡片 ID、版本及补充要求。", "Send the selected titles, bodies, categories, stages, tasks, card IDs, revisions and instructions.")}';
      final ok = await confirm(
        t('向模型发送所选卡片？', 'Send selected cards to this model?'),
        consent +
            (truncated
                ? t(
                    '\n部分内容已按大小上限截短。',
                    '\nSome content was shortened to fit the limit.',
                  )
                : ''),
        t('发送一次', 'Send once'),
      );
      if (!mounted || !ok) return;
      final verified = await widget.assist.catalog();
      await widget.assist.requireBundled(verified);
      if (verified.revision != state.revision || !verified.ready) {
        throw StateError(
          t('插件状态已变更，请刷新。', 'Plugin state changed. Refresh first.'),
        );
      }
      final valid = await widget.assist.choices(verified);
      if (!valid.any(
        (v) =>
            listEquals(v.reference, dest.reference) &&
            v.revision == dest.revision,
      )) {
        throw StateError(t('端点批准已变更。', 'The endpoint approval changed.'));
      }
      final fresh = CodexAssist.contextBytes(kind, model, instruction, [
        for (final id in selected) widget.readSelection(id),
      ]).$1;
      if (!listEquals(fresh, input)) {
        throw StateError(t('所选卡片已有新版本。', 'Selected content has changed.'));
      }
      if (!mounted) return;
      final body = await widget.assist.invoke(verified, kind, input);
      if (!mounted) return;
      final run = CodexRequest(widget.assist.io);
      setState(() => request = run);
      String answer;
      try {
        answer = await run.run(verified, dest, body, (text) {
          if (mounted && preview != text) setState(() => preview = text);
        });
      } finally {
        posted = run.sent;
      }
      if (!mounted) return;
      final parsed = await widget.assist.proposal(verified, kind, answer);
      if (mounted) {
        setState(() {
          result = parsed;
          action = kind;
          original = sources.first;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          uncertain = posted;
          notice = posted
              ? t(
                  '本次请求已结束，尚无可采用的提案。已收到的文字可复制。',
                  'This request ended without a confirmed proposal. Received text can be copied.',
                )
              : e.toString();
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
          request = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final locked = busy || result != null || uncertain;
    return AlertDialog(
      title: const Text('Codex'),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (catalog != null && document == null && !busy) ...[
                Text(
                  t(
                    '启用交互卡片和受管联网插件。每次发送前会显示所选卡片和目的地。',
                    'Enable the interaction card and managed network plugin. Review the selection and destination before each request.',
                  ),
                ),
                FilledButton(
                  onPressed: () async {
                    if (await confirm(
                          t('启用 Codex 辅助', 'Enable Codex assistance'),
                          t(
                            '安装随包提供的两个插件，允许联网插件在已批准的端点使用宿主保管的凭据。',
                            'Install the two bundled plugins and allow the transport to use host-held credentials for approved endpoints.',
                          ),
                          t('启用', 'Enable'),
                        ) &&
                        mounted) {
                      await load(enable: true);
                    }
                  },
                  child: Text(t('启用 Codex 辅助', 'Enable Codex assistance')),
                ),
              ],
              if (document != null) ...[
                Text(
                  t('所选卡片', 'Selected cards'),
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                if (selected.isEmpty)
                  Text(t('请先选择一张卡片。', 'Select a card to begin.')),
                Wrap(
                  spacing: 6,
                  children: [
                    for (final id in selected)
                      InputChip(
                        label: Text(widget.titles[id] ?? id),
                        onDeleted: locked
                            ? null
                            : () => setState(() => selected.remove(id)),
                      ),
                  ],
                ),
                if (widget.titles.keys.any((id) => !selected.contains(id)) &&
                    selected.length < 16)
                  DropdownButton<String>(
                    key: const ValueKey('codex-add-card'),
                    hint: Text(t('添加卡片', 'Add a card')),
                    isExpanded: true,
                    items: [
                      for (final e in widget.titles.entries.where(
                        (e) => !selected.contains(e.key),
                      ))
                        DropdownMenuItem(
                          value: e.key,
                          child: Text(
                            e.value,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: locked
                        ? null
                        : (v) {
                            if (v != null) setState(() => selected.add(v));
                          },
                  ),
                const SizedBox(height: 12),
                if (endpoints.isEmpty)
                  Text(
                    t(
                      '先批准一个支持 Responses API 的服务，并允许 POST 请求。',
                      'Approve a Responses API endpoint that accepts POST requests to start.',
                    ),
                  ),
                if (endpoints.isNotEmpty)
                  DropdownButton<StoredEndpoint>(
                    value: endpoint,
                    isExpanded: true,
                    items: [
                      for (final e in endpoints)
                        DropdownMenuItem(
                          value: e,
                          child: Text(
                            '${e.policy.origin} · ${base64UrlEncode(e.reference).substring(0, 8)}',
                          ),
                        ),
                    ],
                    onChanged: locked
                        ? null
                        : (v) => setState(() => endpoint = v),
                  ),
                TextButton(
                  onPressed: locked ? null : settings,
                  child: Text(
                    t('配置服务与凭据', 'Configure endpoint and credentials'),
                  ),
                ),
                ExcludeFocus(
                  excluding: locked,
                  child: AbsorbPointer(
                    absorbing: locked,
                    child: PluginForm(
                      document: document!,
                      viewIdentity: catalog!.find(codexPluginId)!.id,
                      actionsEnabled: !locked,
                      onIntent: (event) {
                        if (locked) return;
                        if (event.kind == EventKind.editText &&
                            event.action == 'model') {
                          model = event.text;
                        }
                        if (event.kind == EventKind.editText &&
                            event.action == 'instruction') {
                          instruction = event.text;
                        }
                        if (event.kind == EventKind.activate) {
                          unawaited(generate(event.action));
                        }
                      },
                    ),
                  ),
                ),
              ],
              if (busy)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: LinearProgressIndicator(),
                ),
              if (notice.isNotEmpty) SelectableText(notice),
              if (notice.isNotEmpty && !locked && document == null)
                TextButton(onPressed: load, child: Text(t('重新加载', 'Reload'))),
              if (result != null || preview.isNotEmpty) ...[
                const Divider(),
                Text(
                  t('草稿预览', 'Draft preview'),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                SelectableText(
                  result?.body ??
                      (result?.todos.isNotEmpty == true
                          ? result!.todos.join('\n')
                          : preview),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        if (request != null)
          TextButton(
            onPressed: () async {
              try {
                await request?.cancel();
              } catch (_) {
                if (mounted) {
                  setState(
                    () => notice = t('取消结果待核对', 'Cancellation unconfirmed'),
                  );
                }
              }
            },
            child: Text(t('取消生成', 'Cancel generation')),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(result == null ? t('关闭', 'Close') : t('丢弃', 'Discard')),
        ),
        if (result != null && action != 'codex.assist.summarize')
          TextButton(
            onPressed: () => Navigator.pop(context, (
              proposal: result!,
              source: original!,
              create: false,
            )),
            child: Text(
              action == 'codex.assist.breakdown' && original!.versioned
                  ? t('在原卡正文中审阅待办清单', 'Review checklist in original card body')
                  : t('在原卡草稿中审阅', 'Review in original draft'),
            ),
          ),
        if (result != null)
          FilledButton(
            onPressed: () => Navigator.pop(context, (
              proposal: result!,
              source: original!,
              create: true,
            )),
            child: Text(t('在新卡草稿中审阅', 'Review in new draft')),
          ),
      ],
    );
  }
}
