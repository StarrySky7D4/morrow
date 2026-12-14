part of '../plugin_library.dart';

extension _LibraryEntryView on _PluginLibraryState {
  Widget _note(String text) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Text(
      text,
      style: TextStyle(color: widget.muted, fontSize: 11, height: 1.6),
    ),
  );
  Widget _button(
    String label,
    String key,
    VoidCallback? action, {
    IconData icon = Icons.chevron_right,
  }) => OutlinedButton.icon(
    key: ValueKey(key),
    onPressed: _busy ? null : action,
    style: OutlinedButton.styleFrom(
      foregroundColor: widget.ink,
      minimumSize: const Size(0, 38),
      side: BorderSide(color: widget.line),
      shape: RoundedRectangleBorder(borderRadius: widget.radius),
    ),
    icon: Icon(icon, size: 16),
    label: Text(label, style: const TextStyle(fontSize: 11)),
  );
  Widget _facts(PluginLibraryEntry entry) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _note('${entry.id} · ${entry.version}'),
      if (entry.isTheme)
        _note(
          Localizations.localeOf(context).languageCode == 'zh'
              ? '主题插件 · 可叠加界面风格；启用时会停用其他主题。'
              : 'Theme plugin · combines with styles; enabling disables other themes.',
        ),
      if (entry.isLayout)
        _note(
          Localizations.localeOf(context).languageCode == 'zh'
              ? '布局插件 · 声明式工作台布局；启用时会停用其他布局插件，窄屏保留宿主响应布局。'
              : 'Layout plugin · declarative workbench layout; enabling disables other layout plugins.',
        ),
      if (entry.isEffect)
        _note(
          Localizations.localeOf(context).languageCode == 'zh'
              ? '效果与材质插件 · 控制模糊、光效与性能档位；启用时会停用其他效果插件。'
              : 'Effect plugin · controls blur, optics and performance tier; enabling disables other effect plugins.',
        ),
      _note(
        entry.declared.isEmpty
            ? L10n.of(context).pluginsNoPermissions
            : L10n.of(context)
                  .pluginsDeclared(entry.declared.map(_capability).join(', ')),
      ),
      if (entry.declaredIo.isNotEmpty)
        _note(
          L10n.of(
            context,
          ).pluginsIoDeclared(entry.declaredIo.map(_ioCapability).join(', ')),
        ),
      if (entry.mutationSupported) ...[
        _note(L10n.of(context).pluginsGuestMutationDeclared),
        if (entry.mutationBudget case final budget?) ...[
          _note(
            L10n.of(context).pluginsGuestMutationBudget(
              budget.maxBytes.toString(),
              budget.maxJobBytes.toString(),
            ),
          ),
          _note(L10n.of(context).pluginsGuestMutationBudgetNotice),
        ],
      ],
      if (entry.dependencies.isNotEmpty) ...[
        _note(L10n.of(context).pluginsDependenciesNotice),
        ...entry.dependencies.map(_note),
      ],
      if (entry.issue.isNotEmpty) _note(entry.issue),
    ],
  );
  Widget _entry(PluginLibraryEntry entry) {
    final usable = _confirmed && entry.available && entry.enabled;
    // Keep ephemeral expansion/form state out of the settings scroll bucket.
    // Unkeyed descendant text fields must not read an expansion boolean either.
    return PageStorage(
      bucket: PageStorageBucket(),
      child: ExpansionTile(
        key: ValueKey('plugin-entry-${entry.id}'),
        tilePadding: EdgeInsets.zero,
        childrenPadding: const EdgeInsets.only(bottom: 12),
        title: Text(
          entry.name,
          style: TextStyle(color: widget.ink, fontSize: 13),
        ),
        subtitle: Text(
          entry.builtin
              ? L10n.of(context).pluginsBuiltin
              : entry.enabled
              ? L10n.of(context).pluginsEnabled
              : L10n.of(context).pluginsDisabled,
          style: TextStyle(color: widget.muted, fontSize: 11),
        ),
        children: [
          _facts(entry),
          if (entry.builtin)
            _note(L10n.of(context).pluginsManageAbove)
          else ...[
            if (entry.declared.isNotEmpty) ...[
              const SizedBox(height: 12),
              _note(L10n.of(context).pluginsContentPermissions),
            ],
            ...entry.declared.map(
              (cap) => CheckboxListTile(
                key: ValueKey('plugin-cap-${entry.id}-$cap'),
                dense: true,
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(
                  _capability(cap),
                  style: TextStyle(color: widget.ink, fontSize: 12),
                ),
                value: _approvals[entry.id]?.contains(cap) ?? false,
                onChanged: _busy || !_confirmed
                    ? null
                    : (checked) => _updateView(() {
                        final selected = _approvals.putIfAbsent(
                          entry.id,
                          () => {},
                        );
                        checked == true
                            ? selected.add(cap)
                            : selected.remove(cap);
                      }),
              ),
            ),
            if (entry.fsWatchSupported && _watchControls)
              CheckboxListTile(
                key: ValueKey('plugin-watch-allow-${entry.id}'),
                value: entry.fsWatchApproved,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(L10n.of(context).pluginsWatchAllow),
                subtitle: Text(L10n.of(context).pluginsWatchAllowNotice),
                onChanged:
                    _busy || !_confirmed || !entry.enabled || !entry.available
                    ? null
                    : (value) => _configureFsWatch(entry, value == true),
              ),
            if (entry.blobUploadSupported && _blobControls)
              CheckboxListTile(
                key: ValueKey('plugin-blob-allow-${entry.id}'),
                value: entry.blobUploadApproved,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(
                  _blobText('允许此插件保存内容', 'Allow this plugin to save content'),
                ),
                subtitle: Text(
                  _blobText(
                    '每次保存仍需查看提案并单独批准。',
                    'Each save still requires reviewing and approving its proposal.',
                  ),
                ),
                onChanged:
                    _busy || !_confirmed || !entry.enabled || !entry.available
                    ? null
                    : (value) => _configureBlob(entry, value == true),
              ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (!entry.isUiPresentationPlugin ||
                    !entry.enabled ||
                    entry.declared.isNotEmpty)
                  _button(
                    entry.enabled
                        ? L10n.of(context).pluginsSavePermissions
                        : L10n.of(context).pluginsApproveEnable,
                    'plugin-approve-${entry.id}',
                    !_confirmed || !entry.available
                        ? null
                        : () => _configure(entry, true),
                    icon: Icons.check_circle_outline,
                  ),
                if (entry.enabled)
                  _button(
                    L10n.of(context).pluginsDisable,
                    'plugin-disable-${entry.id}',
                    !_confirmed ? null : () => _configure(entry, false),
                    icon: Icons.pause_circle_outline,
                  ),
                _button(
                  L10n.of(context).pluginsUninstallKeepContent,
                  'plugin-remove-${entry.id}',
                  !_confirmed ? null : () => _remove(entry),
                  icon: Icons.remove_circle_outline,
                ),
                if (entry.contentTaskSupported &&
                    widget.backend is PluginContentBackend)
                  _button(
                    L10n.of(context).pluginsCardTask,
                    'plugin-content-${entry.id}',
                    !usable || !entry.approved.any(PluginContentAction.permits)
                        ? null
                        : () {
                            final owner = widget.backend;
                            final revision = _revision!;
                            final epoch = _epoch;
                            showDialog<void>(
                              context: context,
                              barrierDismissible: false,
                              builder: (_) => PluginContentDialog(
                                backend: owner as PluginContentBackend,
                                entry: entry,
                                revision: revision,
                                isCurrent: () =>
                                    _current(owner, epoch) &&
                                    _confirmed &&
                                    _revision == revision,
                                onCommitted: widget.onChanged,
                              ),
                            );
                          },
                    icon: Icons.article_outlined,
                  ),
                if (entry.channelSupported)
                  _button(
                    'Local channels',
                    'plugin-channel-${entry.id}',
                    !usable ||
                            !entry.hasEligibleDirectoryChannels ||
                            widget.backend is! ChannelTaskBackend ||
                            !(widget.backend as ChannelTaskBackend)
                                .supportsLocalChannels
                        ? null
                        : () => showDialog<void>(
                            context: context,
                            builder: (_) => ChannelTaskManager(
                              backend: widget.backend as ChannelTaskBackend,
                              entry: entry,
                              registryRevision: _revision!,
                            ),
                          ),
                    icon: Icons.stream_outlined,
                  ),
                if (entry.blobPlanners.isNotEmpty && _blobControls)
                  _button(
                    _blobText('保存内容', 'Save content'),
                    'plugin-blob-plan-${entry.id}',
                    !usable || !entry.blobUploadApproved
                        ? null
                        : () => _openBlob(entry),
                    icon: Icons.save_outlined,
                  ),
                if (_transforms(entry).isNotEmpty)
                  _button(
                    L10n.of(context).pluginsUseTransform,
                    'plugin-transform-${entry.id}',
                    !usable ? null : () => _selectTool(entry),
                    icon: Icons.auto_fix_high_outlined,
                  ),
                if (_standardUi(entry))
                  _button(
                    _formId == entry.id
                        ? L10n.of(context).pluginsCloseView
                        : L10n.of(context).pluginsOpenView,
                    'plugin-ui-${entry.id}',
                    !usable
                        ? null
                        : () {
                            if (_formId == entry.id) {
                              unawaited(
                                _guard(
                                  (_, epoch) => _closeForm(epoch),
                                  (l) => l.pluginsCloseUnknown,
                                ),
                              );
                            } else {
                              unawaited(_openForm(entry));
                            }
                          },
                    icon: Icons.view_quilt_outlined,
                  ),
              ],
            ),
            if (_toolId == entry.id) ...[
              const SizedBox(height: 12),
              DropdownButton<PluginTransformHandler>(
                key: const ValueKey('plugin-handler'),
                isExpanded: true,
                value: _handler,
                items: _transforms(entry)
                    .map(
                      (handler) => DropdownMenuItem(
                        value: handler,
                        child: Text(
                          handler.name,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    )
                    .toList(),
                onChanged: _busy
                    ? null
                    : (handler) => _updateView(() {
                        _handler = handler;
                        _result = null;
                        _fileBytes = null;
                        _fileName = null;
                      }),
              ),
              TextField(
                key: const ValueKey('plugin-input'),
                controller: _text,
                enabled: !_busy && _fileBytes == null,
                minLines: 2,
                maxLines: 5,
                decoration: InputDecoration(
                  labelText: L10n.of(context).pluginsTextInput,
                ),
                onChanged: (_) => _updateView(() => _result = null),
              ),
              if (_fileName != null)
                _note(L10n.of(context).pluginsSelectedFile(_fileName!)),
              Wrap(
                spacing: 8,
                children: [
                  _button(
                    L10n.of(context).pluginsChooseSmallFile,
                    'plugin-input-file',
                    _pickInput,
                    icon: Icons.attach_file,
                  ),
                  if (_fileBytes != null)
                    _button(
                      L10n.of(context).pluginsUseText,
                      'plugin-input-text',
                      () => _updateView(() {
                        _fileBytes = null;
                        _fileName = null;
                        _result = null;
                      }),
                    ),
                  _button(
                    L10n.of(context).pluginsTransform,
                    'plugin-run',
                    () => _transform(entry),
                  ),
                ],
              ),
              if (_result != null)
                SelectableText(
                  _result!(L10n.of(context)),
                  key: const ValueKey('plugin-result'),
                  style: TextStyle(color: widget.ink, fontSize: 12),
                ),
              _note(L10n.of(context).pluginsPreviewOnly),
            ],
            if (_formId == entry.id && _controller != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: ManagedPluginForm(controller: _controller!),
              ),
          ],
        ],
      ),
    );
  }
}
