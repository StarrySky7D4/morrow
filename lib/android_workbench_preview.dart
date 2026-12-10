import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'main.dart' show MorrowApp;
import 'plugins/studio_storage.dart';
import 'plugins/workbench_channel_android.dart';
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
      final storage = await RustStudioStorage.open(opened);
      if (widget.qualify) {
        await _verifyReadOnly(opened);
        final lyrics = await opened.studio.parseLyrics('[00:01.25]Android');
        if (lyrics.length != 1 ||
            lyrics.single.time != const Duration(milliseconds: 1250) ||
            lyrics.single.text != 'Android') {
          throw StateError('Android isolated studio lyric validation failed');
        }
        debugPrint('Morrow Android isolated studio lyrics verified.');
        debugPrint(
          'Morrow Android shared workbench ${exists ? 'reopened' : 'created'} and rejected a write.',
        );
      }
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

  Future<void> _verifyReadOnly(RustWorkbench host) async {
    final current = await host.readUiLocale();
    try {
      await host.saveUiLocale(current == 'en' ? 'system' : 'en');
    } catch (error) {
      if (error.toString().contains('Android 工作台预览只支持读取内容和外观设置。') &&
          await host.readUiLocale() == current) {
        return;
      }
      rethrow;
    }
    throw StateError('Android workbench accepted a write during qualification');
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
