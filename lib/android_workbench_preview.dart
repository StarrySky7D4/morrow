import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:material_ui/material_ui.dart';

import 'main.dart' show Idea, MorrowApp;
import 'plugins/studio_storage.dart';
import 'plugins/workbench_channel_android.dart';
import 'plugins/workbench_backend.dart';
import 'plugins/workbench_native.dart';

class AndroidWorkbenchPreview extends StatefulWidget {
  const AndroidWorkbenchPreview({super.key, required this.qualify});

  final bool qualify;

  @override
  State<AndroidWorkbenchPreview> createState() =>
      _AndroidWorkbenchPreviewState();
}

class _AndroidWorkbenchPreviewState extends State<AndroidWorkbenchPreview> {
  RustWorkbench? _host;
  RustStudioStorage? _storage;
  Object? _failure;
  bool _busy = true;

  @override
  void initState() {
    super.initState();
    unawaited(_open());
  }

  Future<void> _open({bool create = false}) async {
    setState(() {
      _busy = true;
      _failure = null;
    });
    RustWorkbench? opened;
    try {
      final exists = await AndroidWorkbenchChannel.exists(
        qualify: widget.qualify,
      );
      if (!exists && !create && !widget.qualify) return;
      final channel = await AndroidWorkbenchChannel.open(
        create: !exists && (create || widget.qualify),
        qualify: widget.qualify,
      );
      opened = await RustWorkbench.connect(channel);
      if (widget.qualify) {
        await _verifySettingsReadOnly(opened);
        await _verifyCardWrites(opened);
        await _verifyAttachment(opened, channel);
        final lyrics = await opened.studio.parseLyrics('[00:01.25]Android');
        if (lyrics.length != 1 ||
            lyrics.single.time != const Duration(milliseconds: 1250) ||
            lyrics.single.text != 'Android') {
          throw StateError('Android isolated studio lyric validation failed');
        }
        debugPrint('Morrow Android isolated studio lyrics verified.');
        debugPrint(
          'Morrow Android audited card writes ${exists ? 'reopened' : 'created'} and verified.',
        );
      }
      final storage = await RustStudioStorage.open(opened);
      if (!mounted) return;
      _host = opened;
      _storage = storage;
      opened = null;
    } catch (error) {
      _failure = error;
      debugPrint('Morrow Android workbench: $error');
    } finally {
      if (opened != null) await _close(opened);
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _verifySettingsReadOnly(RustWorkbench host) async {
    final current = await host.readUiLocale();
    try {
      await host.saveUiLocale(current == 'en' ? 'system' : 'en');
    } catch (error) {
      if (error.toString().contains('Android 工作台暂不支持此操作。') &&
          await host.readUiLocale() == current) {
        return;
      }
      rethrow;
    }
    throw StateError('Android workbench accepted a write during qualification');
  }

  Future<void> _verifyCardWrites(RustWorkbench host) async {
    const id = 'android-workbench-write-v1';
    const create = 'android-workbench-write-v1-create';
    const edit = 'android-workbench-write-v1-edit';
    const title = 'Android 卡片写入验证';
    const editedTitle = 'Android 卡片编辑已封存';
    Idea fixture(String name) => Idea(
      name,
      '通过隔离插件计算并由可信宿主提交。',
      '灵感',
      Idea.icons.first,
      const Color(0xff2563eb),
      id: id,
    );
    final existing = (await host.loadWorkspaceContent())
        .where((idea) => idea.id == id)
        .firstOrNull;
    if (existing == null || existing.contentRevision == BigInt.one) {
      for (var attempt = 0; attempt < 2; attempt++) {
        final created = await host.apply(
          PluginAction.create,
          fixture(title),
          operation: create,
        );
        if (created.contentRevision != BigInt.one || created.title != title) {
          throw StateError('Android create receipt did not match');
        }
      }
      for (var attempt = 0; attempt < 2; attempt++) {
        final edited = await host.apply(
          PluginAction.edit,
          fixture(editedTitle),
          operation: edit,
          sourceRevision: BigInt.one,
        );
        if (edited.contentRevision != BigInt.two ||
            edited.title != editedTitle) {
          throw StateError('Android edit receipt did not match');
        }
      }
    }
    try {
      await host.apply(
        PluginAction.edit,
        fixture('stale'),
        operation: '$edit-stale',
        sourceRevision: BigInt.one,
      );
      throw StateError('Android accepted a stale edit');
    } catch (error) {
      if (!error.toString().contains('revision conflict')) rethrow;
    }
    final saved = (await host.loadWorkspaceContent()).singleWhere(
      (idea) => idea.id == id,
    );
    if (saved.contentRevision != BigInt.two || saved.title != editedTitle) {
      throw StateError('Android stored edit did not match');
    }
  }

  Future<void> _verifyAttachment(
    RustWorkbench host,
    AndroidWorkbenchChannel channel,
  ) async {
    const id = 'android-workbench-attachment-v2';
    const name = 'android-attachment.txt';
    final bytes = Uint8List.fromList(
      utf8.encode('Morrow Android attachment fixture\n'),
    );
    var saved = (await host.loadWorkspaceContent())
        .where((idea) => idea.id == id)
        .firstOrNull;
    if (saved == null) {
      final selected = await channel.prepareAttachment(
        XFile.fromData(bytes, path: name),
      );
      saved = await host.apply(
        PluginAction.create,
        Idea(
          'Android 附件保存与重开',
          '合成文本附件',
          '灵感',
          Idea.icons.first,
          const Color(0xff2563eb),
          id: id,
          attachments: [selected],
        ),
        operation: '$id-create',
      );
    }
    final attachment = saved.attachments.single;
    if (attachment.source.name != name ||
        attachment.size != bytes.length ||
        !listEquals(
          await XFile(attachment.source.location).readAsBytes(),
          bytes,
        )) {
      throw StateError(
        'Android attachment bytes did not survive audited storage',
      );
    }
    debugPrint('Morrow Android audited attachment bytes verified.');
  }

  Future<void> _close(RustWorkbench host) async {
    try {
      await host.close();
    } catch (error) {
      debugPrint('Morrow Android workbench shutdown: $error');
    }
  }

  @override
  void dispose() {
    if (_host case final host?) unawaited(_close(host));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_host case final host?) {
      return MorrowApp(
        storage: _storage,
        workbench: host,
        initialWarning: host.maintenanceWarning,
        pluginManagementAvailable: false,
        simpleCardPreview: true,
        cardAttachmentImport:
            (host.channel as AndroidWorkbenchChannel).prepareAttachment,
      );
    }
    return MaterialApp(
      home: Scaffold(
        body: Center(
          child: _busy
              ? const CircularProgressIndicator()
              : _failure == null
              ? FilledButton(
                  onPressed: () => _open(create: true),
                  child: const Text('创建 Android 工作台'),
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('Android 工作台无法打开，请保留原资料库。'),
                    TextButton(onPressed: _open, child: const Text('重试')),
                  ],
                ),
        ),
      ),
    );
  }
}
