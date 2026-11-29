import 'package:material_ui/material_ui.dart';

import 'codex_login.dart';
import 'codex_read_tool.dart';
import 'codex_session_controls.dart';

class CodexModelPicker extends StatefulWidget {
  const CodexModelPicker({
    super.key,
    required this.local,
    required this.current,
    required this.saved,
    required this.t,
    this.remote,
  });
  final bool local;
  final String current;
  final List<String> saved;
  final CodexLabel t;
  final Future<List<CodexModelOption>> Function()? remote;
  @override
  State<CodexModelPicker> createState() => _CodexModelPickerState();
}

class _CodexModelPickerState extends State<CodexModelPicker> {
  late final field = TextEditingController(text: widget.current);
  CodexLogin? login;
  bool busy = false;
  String error = '';
  List<CodexModelOption> models = [];
  @override
  void initState() {
    super.initState();
    if (widget.local || widget.remote != null) load();
  }

  @override
  void dispose() {
    login?.cancel();
    field.dispose();
    super.dispose();
  }

  Future<void> load() async {
    if (busy) return;
    setState(() {
      busy = true;
      error = '';
    });
    try {
      final result = widget.local
          ? await (login = CodexLogin()).models()
          : await widget.remote!();
      if (mounted) setState(() => models = result);
    } catch (_) {
      if (mounted) {
        setState(
          () => error = widget.t(
            '暂时无法读取模型列表。',
            'The model list is temporarily unavailable.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void use(String value) {
    value = value.trim();
    if (value.isEmpty ||
        value.length > 128 ||
        value.contains(RegExp(r'[\x00-\x1f\x7f]'))) {
      return;
    }
    Navigator.pop(context, value);
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.t;
    final options = <String, String>{
      for (final m in models) m.id: m.label.isEmpty ? m.id : m.label,
      for (final id in {
        widget.current,
        ...widget.saved,
      }.where((v) => v.isNotEmpty))
        if (!models.any((m) => m.id == id)) id: id,
    };
    return AlertDialog(
      title: Text(t('选择模型', 'Choose model')),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.local)
                ListTile(
                  key: const ValueKey('codex-model-default'),
                  title: Text(t('跟随 Codex 默认模型', 'Use Codex default')),
                  trailing: widget.current.isEmpty
                      ? const Icon(Icons.check)
                      : null,
                  onTap: () => Navigator.pop(context, ''),
                ),
              if (busy) const LinearProgressIndicator(),
              if (error.isNotEmpty)
                Row(
                  children: [
                    Expanded(child: Text(error)),
                    TextButton(onPressed: load, child: Text(t('重试', 'Retry'))),
                  ],
                ),
              for (final item in options.entries)
                ListTile(
                  key: ValueKey('codex-model-${item.key}'),
                  title: Text(item.value),
                  subtitle: item.value != item.key ? Text(item.key) : null,
                  trailing: item.key == widget.current
                      ? const Icon(Icons.check)
                      : null,
                  onTap: () => use(item.key),
                ),
              if (!widget.local)
                TextField(
                  key: const ValueKey('codex-model-custom'),
                  controller: field,
                  decoration: InputDecoration(
                    labelText: t('其他模型 ID', 'Other model ID'),
                  ),
                  onSubmitted: use,
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(t('取消', 'Cancel')),
        ),
        if (!widget.local)
          FilledButton(
            key: const ValueKey('codex-model-apply'),
            onPressed: () => use(field.text),
            child: Text(t('使用此模型', 'Use model')),
          ),
      ],
    );
  }
}
