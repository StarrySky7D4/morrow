import '../settings_surface.dart';

import 'package:morrow_i18n/morrow_i18n.dart';

import 'dart:async';

import '../appearance.dart';
import 'io_settings_page.dart';
import 'plugin_content_task.dart';
import 'plugin_content_dialog.dart';
import 'credential_manager.dart';
import 'oauth_accounts.dart';
import 'oauth_account_manager.dart';
import 'endpoint_control.dart';
import 'endpoint_manager.dart';
import 'http_task_manager.dart';
import 'file_task_manager.dart';
import 'channel_task_models.dart';
import 'channel_task_manager.dart';
import 'mutation_recovery_manager.dart';
import 'mutation_execution_manager.dart';
import 'mutation_execution_session.dart';
import 'guest_mutation_execution_manager.dart';
import 'guest_mutation_execution_session.dart';
import 'guest_mutation_models.dart';
import 'mutation_task_models.dart';
import 'file_task_models.dart';
import 'fs_watch_models.dart';
import 'fs_watch_session.dart';
import 'fs_watch_manager.dart';
import 'blob_plan_models.dart';
import 'blob_plan_manager.dart';
import 'blob_upload_models.dart';
import 'blob_upload_history_models.dart';
import 'blob_upload_history_manager.dart';
import 'blob_history_delivery_models.dart';
import 'file_task_session.dart';
import 'directory_task_models.dart';
import 'directory_task_session.dart';
import 'directory_task_manager.dart';
import 'io_task_control.dart';
import 'service_control.dart';
import 'service_manager.dart';
import 'service_run_control.dart';
import 'service_run_manager.dart';
import 'service_run_session.dart';

import 'dart:convert';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';

import 'theme_package_import.dart';

import 'package:morrow_plugin_ui/online.dart';

part 'plugin_library/catalog.dart';
part 'plugin_library/entry.dart';
part 'plugin_library/io_settings.dart';
part 'plugin_library/models.dart';
part 'plugin_library/package_actions.dart';
part 'plugin_library/permissions.dart';
part 'plugin_library/tools.dart';

enum PluginLibraryMode { library, io }

class PluginLibrary extends StatefulWidget {
  const PluginLibrary({
    super.key,
    required this.backend,
    required this.onChanged,
    required this.ink,
    required this.muted,
    required this.line,
    required this.radius,
    this.pickPackage,
    this.pickThemePackage,
    this.openIo,
    this.mode = PluginLibraryMode.library,
  });
  final PluginLibraryMode mode;
  final ExternalPluginControl backend;
  final VoidCallback onChanged;
  final Color ink, muted, line;
  final BorderRadius radius;
  final Future<String?> Function()? pickPackage;
  final Future<XFile?> Function()? pickThemePackage;
  final Future<void> Function()? openIo;
  @override
  State<PluginLibrary> createState() => _PluginLibraryState();
}

class _PluginLibraryState extends State<PluginLibrary> {
  final _mutationRecoveryKey = GlobalKey();
  MutationRecoverySeed? _mutationRecoverySeed;
  List<PluginLibraryEntry> _entries = [];
  BigInt? _revision;
  bool _busy = false, _confirmed = false;
  bool _blobDialogOpen = false;
  DialogRoute<void>? _blobRoute;
  int _epoch = 0;
  String? _candidatePath, _toolId, _fileName;
  ThemePackageSelection? _candidateTheme;
  bool get _themeImport =>
      widget.backend is ThemePackageImportControl &&
      (widget.backend as ThemePackageImportControl).supportsThemePackageImport;
  String Function(AppLocalizations)? _message, _result;
  PluginLibraryPage? _preview;
  final Map<String, Set<String>> _approvals = {};
  final Map<String, Set<String>> _ioApprovals = {};
  final _text = TextEditingController();
  PluginTransformHandler? _handler;
  Uint8List? _fileBytes;
  PluginUiController? _controller;
  _ObservedTransport? _transport, _unclosed;
  String? _formId;

  bool _current(ExternalPluginControl backend, int epoch) =>
      mounted && epoch == _epoch && identical(widget.backend, backend);
  @override
  void initState() {
    super.initState();
    unawaited(_refresh(reuseCatalog: true));
  }

  @override
  void didUpdateWidget(covariant PluginLibrary oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.backend, widget.backend)) {
      _epoch++;
      _releaseBlobDialog();
      _releaseForm(oldWidget.backend);
      _busy = false;
      _mutationRecoverySeed = null;
      _confirmed = false;
      _entries = [];
      _revision = null;
      _preview = null;
      _clearTool();
      unawaited(_refresh(reuseCatalog: true));
    }
  }

  void _releaseForm([ExternalPluginControl? owner]) {
    final controller = _controller;
    final transport = _transport ?? _unclosed;
    _controller = null;
    _transport = null;
    _unclosed = null;
    _formId = null;
    if (transport == null) return;
    final pending = _releases[owner ?? widget.backend] ??=
        <_ObservedTransport>{};
    pending.add(transport);
    unawaited(() async {
      try {
        if (controller != null) {
          await controller.close();
          await transport.close();
        } else {
          await transport.closeOrRetry();
        }
        pending.remove(transport);
      } catch (error, stack) {
        FlutterError.reportError(
          FlutterErrorDetails(
            exception: error,
            stack: stack,
            library: 'plugin library',
            context: ErrorDescription('closing an external plugin view'),
          ),
        );
      } finally {
        controller?.dispose();
      }
    }());
  }

  @override
  void dispose() {
    _epoch++;
    _releaseBlobDialog();
    _releaseForm();
    _text.dispose();
    super.dispose();
  }

  Future<void> _drainReleases(ExternalPluginControl backend) async {
    final pending = _releases[backend];
    if (pending == null) return;
    for (final transport in pending.toList()) {
      await transport.closeOrRetry();
      pending.remove(transport);
    }
  }

  Future<void> _closeForm(int epoch) async {
    final controller = _controller;
    final transport = _transport ?? _unclosed;
    if (transport == null) return;
    try {
      if (controller != null) {
        await controller.close();
        await transport.close();
      } else {
        // A new explicit user action may retry the idempotent close request.
        await transport.retryClose();
      }
      if (mounted && epoch == _epoch && identical(_unclosed, transport)) {
        _unclosed = null;
      }
    } catch (_) {
      if (mounted && epoch == _epoch) _unclosed = transport;
      rethrow;
    } finally {
      // On replacement/disposal, _releaseForm owns cleanup of the old controller.
      if (mounted && epoch == _epoch) controller?.dispose();
      if (mounted && epoch == _epoch && identical(_controller, controller)) {
        _controller = null;
        _transport = null;
        _formId = null;
        if (mounted) setState(() {});
      }
    }
  }

  void _updateView(VoidCallback change) => setState(change);

  Future<void> _guard(
    Future<void> Function(ExternalPluginControl, int) action,
    String Function(AppLocalizations) failure,
  ) async {
    if (_busy) return;
    final backend = widget.backend;
    final epoch = _epoch;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await _drainReleases(backend);
      if (!_current(backend, epoch)) return;
      await action(backend, epoch);
    } catch (error) {
      if (!_current(backend, epoch)) return;
      setState(() {
        _confirmed = false;
        _message = (l) =>
            '${l.pluginsUnconfirmed(failure(l))}${_themeImport ? '\n$error' : ''}';
      });
      try {
        await _loadPages(backend, epoch);
      } catch (_) {
        if (_current(backend, epoch)) {
          setState(() => _message = (l) => l.pluginsRefreshFailed(failure(l)));
        }
      }
      if (_current(backend, epoch)) widget.onChanged();
    } finally {
      if (_current(backend, epoch)) setState(() => _busy = false);
    }
  }

  Future<void> _refresh({bool reuseCatalog = false}) =>
      _guard((backend, epoch) async {
        await _drainReleases(backend);
        await _closeForm(epoch);
        if (!_current(backend, epoch)) return;
        setState(() {
          _confirmed = false;
          _clearTool();
        });
        await _loadPages(backend, epoch, reuseCatalog: reuseCatalog);
      }, (l) => l.pluginsListUnknown);

  @override
  Widget build(BuildContext context) => widget.mode == PluginLibraryMode.io
      ? _ioSettings()
      : Padding(
          padding: const EdgeInsets.all(19),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                L10n.of(context).pluginsThirdParty,
                style: TextStyle(
                  color: widget.ink,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 12),
              SettingsNavigationFeedback(
                child: ListTile(
                  key: const ValueKey('io-settings-open'),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: widget.radius,
                    side: BorderSide(color: widget.line),
                  ),
                  title: Text(
                    L10n.of(context).mainIoSettings,
                    style: TextStyle(color: widget.ink, fontSize: 13),
                  ),
                  subtitle: Text(
                    L10n.of(context).mainIoSettingsSummary,
                    style: TextStyle(
                      color: widget.muted,
                      fontSize: 11,
                      height: 1.5,
                    ),
                  ),
                  trailing: Icon(
                    Icons.chevron_right_rounded,
                    color: widget.muted,
                  ),
                  onTap: _busy ? null : _openIo,
                ),
              ),
              const SizedBox(height: 16),
              _note(L10n.of(context).pluginsImportDetails),
              if (_themeImport && _confirmed)
                _note(
                  Localizations.localeOf(context).languageCode == 'zh'
                      ? '已读取此设备的插件目录。Web 仅接受不含业务权限、IO 或依赖的主题、布局和效果插件。若上次导入中断，请核对下方记录，不会自动重复导入或启用。'
                      : 'Loaded this device’s plugin catalog. Web imports support theme, layout and effect plugins without business permissions, IO or dependencies. After an interrupted import, check the list below; imports and activation are never retried automatically.',
                ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _button(
                    _themeImport
                        ? (Localizations.localeOf(context).languageCode == 'zh'
                              ? '选择界面插件'
                              : 'Choose UI plugin')
                        : L10n.of(context).pluginsChoosePackage,
                    'plugin-pick',
                    _inspect,
                    icon: Icons.add,
                  ),
                  _button(
                    L10n.of(context).pluginsRefreshList,
                    'plugin-refresh',
                    _refresh,
                    icon: Icons.refresh,
                  ),
                  if (_blobControls)
                    _button(
                      _blobText('查看原上传任务', 'Review original upload'),
                      'plugin-blob-original',
                      _openBlob,
                      icon: Icons.history,
                    ),
                  if (widget.backend is BlobUploadHistoryBackend)
                    _button(
                      _blobText('历史上传记录', 'Upload history'),
                      'plugin-blob-history',
                      _openBlobHistory,
                      icon: Icons.manage_search,
                    ),
                ],
              ),
              if (_busy && !_blobDialogOpen)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: LinearProgressIndicator(),
                ),
              if (_message != null) _note(_message!(L10n.of(context))),
              if (_preview != null)
                Container(
                  key: const ValueKey('plugin-preview'),
                  margin: const EdgeInsets.symmetric(vertical: 12),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    border: Border.all(color: widget.line),
                    borderRadius: widget.radius,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        L10n.of(
                          context,
                        ).pluginsImportPreview(_preview!.entries.single.name),
                        style: TextStyle(color: widget.ink),
                      ),
                      _facts(_preview!.entries.single),
                      _note(L10n.of(context).pluginsInspectedOnly),
                      Wrap(
                        spacing: 8,
                        children: [
                          _button(
                            L10n.of(context).pluginsImport,
                            'plugin-import',
                            _import,
                          ),
                          _button(
                            L10n.of(context).pluginsCancel,
                            'plugin-cancel-import',
                            () => setState(() {
                              _preview = null;
                              _candidatePath = null;
                              _candidateTheme = null;
                            }),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              if (_confirmed && _entries.isEmpty)
                _note(L10n.of(context).pluginsEmptyLibrary),
              ..._entries.map(_entry),
            ],
          ),
        );
}
