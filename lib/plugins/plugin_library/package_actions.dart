part of '../plugin_library.dart';

// New packages use .morrowplugin. Keep existing archives selectable for
// inspection and import under the same digest and permission checks.
const _packageExtensions = ['morrowplugin', 'mplugin'];

extension _PackageActions on _PluginLibraryState {
  Future<String?> _pickPackage() async {
    final selected = await openFile(
      acceptedTypeGroups: [
        XTypeGroup(
          label: L10n.of(context).pluginsPackageFile,
          extensions: _packageExtensions,
        ),
      ],
    );
    return selected?.path;
  }

  Future<void> _inspect() => _guard((backend, epoch) async {
    if (_themeImport) {
      final file =
          await (widget.pickThemePackage?.call() ??
              openFile(
                acceptedTypeGroups: [
                  XTypeGroup(
                    label: 'UI plugin',
                    extensions: _packageExtensions,
                  ),
                ],
              ));
      if (file == null || !_current(backend, epoch)) return;
      final selected = await ThemePackageSelection.read(file);
      final preview = await (backend as ThemePackageImportControl)
          .inspectThemePackage(selected);
      if (!_current(backend, epoch)) return;
      if (preview.entries.length != 1) {
        throw const FormatException('Incomplete UI plugin preview');
      }
      _updateView(() {
        _candidateTheme = selected;
        _candidatePath = null;
        _preview = preview;
      });
      return;
    }
    final path = await (widget.pickPackage ?? _pickPackage)();
    if (path == null || !_current(backend, epoch)) return;
    final preview = await backend.inspectPlugin(path);
    if (!_current(backend, epoch)) return;
    if (preview.entries.length != 1) throw const FormatException('插件预览不完整');
    _updateView(() {
      _candidatePath = path;
      _preview = preview;
    });
  }, (l) => l.pluginsInspectFailed);
  Future<void> _import() => _guard((backend, epoch) async {
    final preview = _preview;
    final path = _candidatePath;
    final theme = _candidateTheme;
    if (preview == null || (path == null && theme == null)) return;
    await _closeForm(epoch);
    if (!_current(backend, epoch)) return;
    if (theme != null) {
      await (backend as ThemePackageImportControl).importThemePackage(
        theme,
        Uint8List.fromList(preview.entries.single.digest),
        preview.revision,
      );
    } else {
      await backend.importPlugin(
        path!,
        Uint8List.fromList(preview.entries.single.digest),
        preview.revision,
      );
    }
    if (!_current(backend, epoch)) return;
    _clearTool();
    await _loadPages(backend, epoch);
    if (!_current(backend, epoch)) return;
    final alreadyEnabled = _entries.any(
      (entry) => entry.id == preview.entries.single.id && entry.enabled,
    );
    _updateView(
      () => _message = (l) =>
          alreadyEnabled ? l.pluginsExistingVersion : l.pluginsImportedDisabled,
    );
    widget.onChanged();
  }, (l) => l.pluginsImportUnknown);
  Future<void> _configure(PluginLibraryEntry entry, bool enable) =>
      _guard((backend, epoch) async {
        final revision = _revision!;
        final approval = enable
            ? (_approvals[entry.id] ?? {}).toList()
            : entry.approved;
        await _closeForm(epoch);
        if (!_current(backend, epoch)) return;
        await backend.configureExternal(entry, revision, approval, enable);
        if (!_current(backend, epoch)) return;
        _clearTool();
        await _loadPages(backend, epoch);
        if (_current(backend, epoch)) widget.onChanged();
      }, (l) => l.pluginsApprovalUnknown);

  Future<void> _remove(PluginLibraryEntry entry) =>
      _guard((backend, epoch) async {
        final revision = _revision!;
        await _closeForm(epoch);
        if (!_current(backend, epoch)) return;
        await backend.removeExternal(entry, revision);
        if (!_current(backend, epoch)) return;
        _clearTool();
        await _loadPages(backend, epoch);
        if (!_current(backend, epoch)) return;
        _updateView(() => _message = (l) => l.pluginsUninstalled);
        widget.onChanged();
      }, (l) => l.pluginsUninstallUnknown);
}
