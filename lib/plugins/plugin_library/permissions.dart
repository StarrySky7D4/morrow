part of '../plugin_library.dart';

extension _PluginPermissions on _PluginLibraryState {
  Future<void> _openIo() => _guard((backend, epoch) async {
    await _closeForm(epoch);
    if (!mounted || !_current(backend, epoch)) return;
    if (widget.openIo != null) {
      await widget.openIo!();
    } else {
      await Navigator.of(context).push<void>(
        CanvasSettingsRoute<void>(
          builder: (_) =>
              IoSettingsPage(backend: backend, onChanged: widget.onChanged),
        ),
      );
    }
    if (!_current(backend, epoch)) return;
    await _loadPages(backend, epoch, reuseCatalog: true);
  }, (l) => l.pluginsApprovalUnknown);

  Future<void> _configureIo(PluginLibraryEntry entry, {bool revoke = false}) =>
      _guard((backend, epoch) async {
        final revision = _revision!;
        final approval = revoke
            ? <String>[]
            : (_ioApprovals[entry.id] ?? {}).toList();
        await _closeForm(epoch);
        if (!_current(backend, epoch)) return;
        await backend.configureExternalIo(entry, revision, approval);
        if (!_current(backend, epoch)) return;
        _clearTool();
        await _loadPages(backend, epoch);
        if (_current(backend, epoch)) widget.onChanged();
      }, (l) => l.pluginsApprovalUnknown);
  bool get _watchControls =>
      widget.backend is FsWatchBackend &&
      widget.backend is FsWatchPlatformCapabilities &&
      (widget.backend as FsWatchPlatformCapabilities).supportsFsWatch &&
      widget.backend is WorkbenchIoTaskControl;
  Future<void> _configureFsWatch(PluginLibraryEntry entry, bool approved) =>
      _guard((backend, epoch) async {
        if (!_watchControls) return;
        final revision = _revision!;
        await _closeForm(epoch);
        if (!_current(backend, epoch)) return;
        await (backend as FsWatchBackend).approveFsWatch(
          entry.id,
          Uint8List.fromList(entry.digest),
          revision,
          approved,
        );
        if (!_current(backend, epoch)) return;
        await _loadPages(backend, epoch);
        if (_current(backend, epoch)) widget.onChanged();
      }, (l) => l.pluginsApprovalUnknown);
  bool get _blobControls =>
      widget.backend is BlobPlanBackend &&
      widget.backend is BlobUploadBackend &&
      widget.backend is WorkbenchIoTaskControl;
  void _releaseBlobDialog() {
    final route = _blobRoute;
    _blobRoute = null;
    _blobDialogOpen = false;
    if (route == null) return;
    // A dialog outlives its caller's widget unless its exact route is removed.
    // Dispose only this original view after the current navigation frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final navigator = route.navigator;
      if (navigator != null && route.isActive) navigator.removeRoute(route);
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  String _blobText(String zh, String en) =>
      Localizations.localeOf(context).languageCode == 'zh' ? zh : en;
  Future<void> _configureBlob(PluginLibraryEntry entry, bool approved) =>
      _guard((backend, epoch) async {
        if (backend is! BlobUploadBackend) return;
        final revision = _revision!;
        await _closeForm(epoch);
        if (!_current(backend, epoch)) return;
        await (backend as BlobUploadBackend).approveBlobUpload(
          entry.id,
          Uint8List.fromList(entry.digest),
          revision,
          approved,
        );
        if (!_current(backend, epoch)) return;
        await _loadPages(backend, epoch);
        if (_current(backend, epoch)) widget.onChanged();
      }, (l) => l.pluginsApprovalUnknown);
  Future<void> _openBlob([PluginLibraryEntry? entry]) => _guard((
    backend,
    epoch,
  ) async {
    if (!_blobControls) return;
    final revision = _revision;
    await _closeForm(epoch);
    if (!mounted || !_current(backend, epoch)) return;
    // Keep library actions locked, but a user-operated dialog is not a
    // pending background request and must not spin behind it.
    _updateView(() => _blobDialogOpen = true);
    final route = DialogRoute<void>(
      context: context,
      builder: (_) => BlobPlanManager(
        plans: backend as BlobPlanBackend,
        uploads: backend as BlobUploadBackend,
        io: backend as WorkbenchIoTaskControl,
        entry: entry,
        registryRevision: revision,
      ),
    );
    _blobRoute = route;
    try {
      await Navigator.of(context, rootNavigator: true).push(route);
    } finally {
      if (identical(_blobRoute, route)) _blobRoute = null;
      if (_current(backend, epoch)) _updateView(() => _blobDialogOpen = false);
    }
    if (_current(backend, epoch)) await _loadPages(backend, epoch);
  }, (l) => l.pluginsApprovalUnknown);
  Future<void> _openBlobHistory() => _guard((backend, epoch) async {
    if (backend is! BlobUploadHistoryBackend) return;
    await _closeForm(epoch);
    if (!mounted || !_current(backend, epoch)) return;
    _updateView(() => _blobDialogOpen = true);
    final route = DialogRoute<void>(
      context: context,
      builder: (_) => BlobUploadHistoryManager(
        backend: backend as BlobUploadHistoryBackend,
        delivery: backend is BlobHistoryDeliveryBackend
            ? backend as BlobHistoryDeliveryBackend
            : null,
        plugins: _confirmed ? _entries : const [],
        registryRevision: _confirmed ? _revision : null,
      ),
    );
    _blobRoute = route;
    try {
      await Navigator.of(context, rootNavigator: true).push(route);
    } finally {
      if (identical(_blobRoute, route)) _blobRoute = null;
      if (_current(backend, epoch)) _updateView(() => _blobDialogOpen = false);
    }
  }, (l) => l.pluginsApprovalUnknown);

  String _capability(String name) =>
      {
        'summary': L10n.of(context).pluginsSummary,
        'operation': L10n.of(context).pluginsOperation,
        'attachment': L10n.of(context).pluginsAttachment,
        'create-content': L10n.of(context).pluginsCreate,
        'edit-content': L10n.of(context).pluginsEdit,
        'read-content': L10n.of(context).pluginsRead,
        'createContent': L10n.of(context).pluginsCreate,
        'editContent': L10n.of(context).pluginsEdit,
        'readContent': L10n.of(context).pluginsRead,
        'rename': L10n.of(context).pluginsRename,
        'readSummary': L10n.of(context).pluginsSummary,
        'queryOperation': L10n.of(context).pluginsOperation,
        'readAttachment': L10n.of(context).pluginsAttachment,
        'CreateContent': L10n.of(context).pluginsCreate,
        'EditContent': L10n.of(context).pluginsEdit,
        'ReadContent': L10n.of(context).pluginsRead,
        'Rename': L10n.of(context).pluginsRename,
        'ReadSummary': L10n.of(context).pluginsSummary,
        'QueryOperation': L10n.of(context).pluginsOperation,
        'ReadAttachment': L10n.of(context).pluginsAttachment,
      }[name] ??
      L10n.of(context).pluginsOtherCapability(name);
  String _ioCapability(String name) {
    final l = L10n.of(context);
    return {
          'file-read': l.pluginsIoFileRead,
          'file-list': l.pluginsIoFileList,
          'file-create': l.pluginsIoFileCreate,
          'file-replace': l.pluginsIoFileReplace,
          'file-delete': l.pluginsIoFileDelete,
          'file-rename': l.pluginsIoFileRename,
          'http-request': l.pluginsIoHttpRequest,
          'http-listen': l.pluginsIoHttpListen,
          'http-publish': l.pluginsIoHttpPublish,
          'credential-use': l.pluginsIoCredentialUse,
          'websocket-connect': l.pluginsIoWebSocketConnect,
        }[name] ??
        l.pluginsOtherCapability(name);
  }

  Widget _ioPermissions(PluginLibraryEntry entry) {
    final l = L10n.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 12),
        Text(
          l.pluginsIoTitle,
          style: TextStyle(
            color: widget.ink,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
        _note(l.pluginsIoScopeNotice),
        _note(
          entry.approvedIo.isEmpty
              ? l.pluginsIoNoneApproved
              : l.pluginsIoApproved(
                  entry.approvedIo.map(_ioCapability).join(', '),
                ),
        ),
        ...entry.declaredIo.map(
          (cap) => CheckboxListTile(
            key: ValueKey('plugin-io-cap-${entry.id}-$cap'),
            dense: true,
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(
              _ioCapability(cap),
              style: TextStyle(color: widget.ink, fontSize: 12),
            ),
            value: _ioApprovals[entry.id]?.contains(cap) ?? false,
            onChanged: _busy || !_confirmed || !entry.available
                ? null
                : (checked) => _updateView(() {
                    final selected = _ioApprovals.putIfAbsent(
                      entry.id,
                      () => {},
                    );
                    checked == true ? selected.add(cap) : selected.remove(cap);
                  }),
          ),
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _button(
              l.pluginsIoSave,
              'plugin-io-save-${entry.id}',
              !_confirmed || !entry.available
                  ? null
                  : () => _configureIo(entry),
              icon: Icons.security_outlined,
            ),
            if (entry.approvedIo.isNotEmpty)
              _button(
                l.pluginsIoRevoke,
                'plugin-io-revoke-${entry.id}',
                !_confirmed ? null : () => _configureIo(entry, revoke: true),
                icon: Icons.block_outlined,
              ),
          ],
        ),
      ],
    );
  }
}
