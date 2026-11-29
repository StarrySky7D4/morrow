import 'package:material_ui/material_ui.dart';

import 'codex_sessions.dart';

typedef CodexLabel = String Function(String zh, String en);

Future<void> renameCodexSession(
  BuildContext context,
  CodexSessions book,
  CodexSession s,
  CodexLabel t,
) async {
  var value = s.title;
  final title = await showDialog<String>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(t('重命名会话', 'Rename conversation')),
      content: TextFormField(
        key: const ValueKey('codex-name-field'),
        initialValue: s.title,
        autofocus: true,
        decoration: InputDecoration(labelText: t('会话名称', 'Conversation name')),
        onChanged: (v) => value = v,
        onFieldSubmitted: (v) {
          if (v.trim().isNotEmpty) Navigator.pop(c, v);
        },
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(c),
          child: Text(t('取消', 'Cancel')),
        ),
        FilledButton(
          key: const ValueKey('codex-name-save'),
          onPressed: () {
            if (value.trim().isNotEmpty) Navigator.pop(c, value);
          },
          child: Text(t('保存', 'Save')),
        ),
      ],
    ),
  );
  if (title != null) await book.rename(s, title);
}

Future<void> deleteCodexSession(
  BuildContext context,
  CodexSessions book,
  CodexSession s,
  CodexLabel t,
) async {
  final name = s.title.isEmpty ? t('新会话', 'New conversation') : s.title;
  final yes = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(t('删除此会话？', 'Delete this conversation?')),
      content: Text(
        t(
          '将永久删除「$name」的问答、草稿和引用记录。',
          'Permanently delete the messages, draft and reference list for “$name”.',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(c, false),
          child: Text(t('取消', 'Cancel')),
        ),
        FilledButton(
          key: const ValueKey('codex-confirm-delete'),
          onPressed: () => Navigator.pop(c, true),
          child: Text(t('删除会话', 'Delete conversation')),
        ),
      ],
    ),
  );
  if (yes == true) await book.remove(s);
}

Future<void> showCodexArchive(
  BuildContext context,
  CodexSessions book,
  CodexLabel t,
) async {
  final action = await showDialog<(CodexSession, String)>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(t('已归档会话', 'Archived conversations')),
      content: SizedBox(
        width: 440,
        child: ListenableBuilder(
          listenable: book,
          builder: (context, _) {
            final archived = book.items.where((s) => s.archived).toList();
            if (archived.isEmpty) {
              return Text(t('暂时没有已归档的会话。', 'No archived conversations.'));
            }
            return ListView(
              shrinkWrap: true,
              children: [
                for (final s in archived)
                  ListTile(
                    title: Text(
                      s.title.isEmpty ? t('新会话', 'New conversation') : s.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          key: ValueKey('codex-restore-${s.id}'),
                          tooltip: t('恢复并打开', 'Restore and open'),
                          icon: const Icon(Icons.unarchive_outlined),
                          onPressed: () => Navigator.pop(c, (s, 'restore')),
                        ),
                        IconButton(
                          key: ValueKey('codex-archive-delete-${s.id}'),
                          tooltip: t('删除会话', 'Delete conversation'),
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () => Navigator.pop(c, (s, 'delete')),
                        ),
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(c),
          child: Text(t('关闭', 'Close')),
        ),
      ],
    ),
  );
  if (action == null || !context.mounted) return;
  if (action.$2 == 'restore') {
    await book.archive(action.$1, false);
    await book.select(action.$1);
  } else {
    await deleteCodexSession(context, book, action.$1, t);
  }
}
