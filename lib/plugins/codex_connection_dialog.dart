import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import 'codex_assist.dart';
import 'codex_connection.dart';
import 'codex_session_files.dart';
import 'credential_manager.dart';
import 'endpoint_control.dart';

class CodexConnectionDialog extends StatefulWidget {
  const CodexConnectionDialog({
    super.key,
    required this.connection,
    required this.assist,
    required this.endpoints,
    required this.credentials,
    required this.library,
    this.androidFiles,
  });
  final CodexConnection connection;
  final CodexAssist assist;
  final List<StoredEndpoint> endpoints;
  final WorkbenchCredentialControl? credentials;
  final String? library;
  final CodexSessionFiles? androidFiles;
  @override
  State<CodexConnectionDialog> createState() => _CodexConnectionDialogState();
}

class _CodexConnectionDialogState extends State<CodexConnectionDialog> {
  late bool login =
      widget.androidFiles == null && widget.connection.subscription;
  late CodexApi api = widget.connection.api;
  late bool disableThinking = widget.connection.disableThinking;
  final secret = TextEditingController();
  late final url = TextEditingController(text: widget.connection.url);
  late final model = TextEditingController(text: widget.connection.model);
  late String selected =
      widget.endpoints.any(
        (e) => CodexConnection.ref(e) == widget.connection.reference,
      )
      ? widget.connection.reference
      : '';
  bool busy = false;
  String error = '';
  String t(String zh, String en) =>
      Localizations.localeOf(context).languageCode == 'zh' ? zh : en;
  @override
  void dispose() {
    url.dispose();
    model.dispose();
    secret.clear();
    secret.dispose();
    super.dispose();
  }

  void select(String? ref) {
    if (ref == null) return;
    setState(() {
      selected = ref;
      disableThinking =
          ref.isNotEmpty &&
          ref == widget.connection.reference &&
          widget.connection.disableThinking;
      secret.clear();
      error = '';
      if (ref.isEmpty) {
        url.clear();
        return;
      }
      final endpoint = widget.endpoints.singleWhere(
        (e) => CodexConnection.ref(e) == ref,
      );
      if (ref == widget.connection.reference) {
        url.text = widget.connection.url;
        api = widget.connection.api;
      } else {
        url.text = endpoint.policy.origin;
      }
    });
  }

  Future<void> save() async {
    if (busy) return;
    setState(() {
      busy = true;
      error = '';
    });
    var saved = false;
    try {
      CodexConnection next = widget.connection.useLogin();
      if (!login) {
        final address = CodexAddress.parse(url.text, api);
        final name = model.text.trim(), key = secret.text.trim();
        if (name.isEmpty ||
            utf8.encode(name).length > 128 ||
            name.contains(RegExp(r'[\x00-\x1f\x7f]'))) {
          throw const FormatException('model');
        }
        if (key.length > 2048 || key.contains(RegExp(r'[^\x21-\x7e]'))) {
          throw const FormatException('key');
        }
        final catalog = await widget.assist.enableBundled();
        await widget.assist.requireBundled(catalog);
        final choices = await widget.assist.choices(catalog);
        final previous = choices
            .where((e) => CodexConnection.ref(e) == selected)
            .firstOrNull;
        if (selected.isNotEmpty &&
            (previous == null || previous.policy.origin != address.origin)) {
          throw const FormatException('changed');
        }
        final endpoint = previous != null && key.isEmpty
            ? previous
            : await approveCodexEndpoint(
                widget.assist,
                catalog,
                address,
                key,
                widget.credentials,
              );
        next = CodexConnection(
          subscription: false,
          reference: CodexConnection.ref(endpoint),
          url: address.origin + address.target,
          model: name,
          api: address.api,
          disableThinking:
              widget.androidFiles != null &&
              address.api == CodexApi.chat &&
              disableThinking,
        );
      }
      await next.save(widget.library, androidFiles: widget.androidFiles);
      saved = true;
      if (mounted) Navigator.of(context).pop(next);
    } on FormatException catch (e) {
      if (mounted) {
        setState(
          () => error = switch (e.message) {
            'model' => t(
              '请填写服务提供的模型名。',
              'Enter the model name from your provider.',
            ),
            'key' => t(
              '请只粘贴 API Key 本身。',
              'Paste the API key without a prefix.',
            ),
            'changed' => t(
              '已批准的服务已变更。要改用其他地址，请选「新连接」。',
              'The saved connection changed. Choose New connection to use another address.',
            ),
            'https' => t(
              '线上服务需要 HTTPS。本机服务可用 HTTP。',
              'Use HTTPS for an online service. Local services can use HTTP.',
            ),
            _ => t(
              '请输入服务的基础地址或完整模型接口地址。',
              'Enter a base URL or a complete model endpoint.',
            ),
          },
        );
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => error = t(
            '连接未保存。请检查服务批准和凭据状态后再试。',
            'Could not save the connection. Check the service approval and key status.',
          ),
        );
      }
    } finally {
      if (!saved && mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final existing = selected.isNotEmpty;
    return PopScope(
      canPop: !busy,
      child: AlertDialog(
        title: Text(t('模型连接', 'Model connection')),
        content: SizedBox(
          width: 450,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.androidFiles == null)
                  Wrap(
                    spacing: 8,
                    children: [
                      ChoiceChip(
                        key: const ValueKey('codex-login-mode'),
                        label: Text(t('Codex 登录', 'Codex sign-in')),
                        selected: login,
                        onSelected: busy
                            ? null
                            : (_) => setState(() {
                                login = true;
                                error = '';
                              }),
                      ),
                      ChoiceChip(
                        key: const ValueKey('codex-api-mode'),
                        label: const Text('API'),
                        selected: !login,
                        onSelected: busy
                            ? null
                            : (_) => setState(() {
                                login = false;
                                error = '';
                              }),
                      ),
                    ],
                  ),
                if (widget.androidFiles == null) const SizedBox(height: 16),
                if (login)
                  Text(
                    t(
                      '使用这台电脑上已登录的 Codex。发送前会检查账号的套餐额度。',
                      'Use Codex signed in on this computer. Included usage is checked before sending.',
                    ),
                  )
                else ...[
                  if (widget.endpoints.isNotEmpty)
                    DropdownButtonFormField<String>(
                      initialValue: selected,
                      decoration: InputDecoration(
                        labelText: t('已批准的连接', 'Approved connection'),
                      ),
                      isExpanded: true,
                      items: [
                        DropdownMenuItem(
                          value: '',
                          child: Text(t('新连接', 'New connection')),
                        ),
                        for (final e in widget.endpoints)
                          DropdownMenuItem(
                            value: CodexConnection.ref(e),
                            child: Text(
                              '${e.policy.origin} · ${CodexConnection.ref(e).substring(0, 6)}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: busy ? null : select,
                    ),
                  TextField(
                    key: const ValueKey('codex-service-url'),
                    controller: url,
                    enabled: !busy,
                    onChanged: (v) {
                      try {
                        final inferred = CodexAddress.parse(v, api).api;
                        if (inferred != api) {
                          setState(() {
                            api = inferred;
                            disableThinking = false;
                          });
                        }
                      } on FormatException {
                        /* Keep partial text while editing. */
                      }
                    },
                    decoration: InputDecoration(
                      labelText: t('服务地址', 'Service URL'),
                      hintText: 'https://…/v1',
                    ),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<CodexApi>(
                    initialValue: api,
                    key: ValueKey('codex-api-format-${api.name}'),
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: t('接口格式', 'API format'),
                    ),
                    items: [
                      for (final f in CodexApi.values)
                        DropdownMenuItem(value: f, child: Text(f.label)),
                    ],
                    onChanged: busy
                        ? null
                        : (v) {
                            if (v == null) return;
                            setState(() {
                              for (final old in CodexApi.values) {
                                if (url.text.endsWith('/${old.suffix}')) {
                                  url.text =
                                      url.text.substring(
                                        0,
                                        url.text.length - old.suffix.length,
                                      ) +
                                      v.suffix;
                                  break;
                                }
                              }
                              if (api != v) disableThinking = false;
                              api = v;
                            });
                          },
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    key: const ValueKey('codex-model'),
                    controller: model,
                    enabled: !busy,
                    decoration: InputDecoration(
                      labelText: t('模型名', 'Model name'),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    key: const ValueKey('codex-api-key'),
                    controller: secret,
                    enabled: !busy,
                    obscureText: true,
                    enableSuggestions: false,
                    autocorrect: false,
                    decoration: InputDecoration(
                      labelText: 'API Key',
                      helperText: existing
                          ? t(
                              '留空沿用这份连接的凭据',
                              'Leave blank to keep the approved credential',
                            )
                          : t(
                              '免密服务可留空',
                              'Leave blank for a service without authentication',
                            ),
                    ),
                  ),
                  if (widget.androidFiles != null && api == CodexApi.chat)
                    SwitchListTile(
                      key: const ValueKey('codex-disable-thinking'),
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        t('请求关闭思考输出', 'Ask the model to skip thinking'),
                      ),
                      subtitle: Text(
                        t(
                          '仅在此连接的模型支持 reasoning_effort=none 时启用，可减少流式回复的数据量。',
                          'Use only if this connection supports reasoning_effort=none. This can reduce streamed data.',
                        ),
                      ),
                      value: disableThinking,
                      onChanged: busy
                          ? null
                          : (v) => setState(() => disableThinking = v),
                    ),
                  const SizedBox(height: 12),
                  Text(
                    t(
                      '此连接用于选择模型，并在你发送时提交问题和引用。',
                      'This connection is used to choose a model and send the questions and references you submit.',
                    ),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
                if (error.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(
                      error,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                if (busy) const LinearProgressIndicator(),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: busy ? null : () => Navigator.pop(context),
            child: Text(t('取消', 'Cancel')),
          ),
          FilledButton(
            key: const ValueKey('codex-save-connection'),
            onPressed: busy ? null : save,
            child: Text(t('保存连接', 'Save connection')),
          ),
        ],
      ),
    );
  }
}
