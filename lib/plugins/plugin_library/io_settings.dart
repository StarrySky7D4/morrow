part of '../plugin_library.dart';

extension _LibraryIoSettings on _PluginLibraryState {
  void _openMutationRecovery() {
    final owner = widget.backend;
    if (owner is! MutationTaskSupport || owner is! WorkbenchIoTaskControl) {
      return;
    }
    final request = MutationExecutionSession.forBackend(
      (owner as MutationTaskSupport).mutationTasks,
      owner as WorkbenchIoTaskControl,
    ).request;
    if (request == null) return;
    _showMutationRecovery(request);
  }

  void _openGuestMutationRecovery() {
    final owner = widget.backend;
    if (owner is! GuestMutationSupport ||
        owner is! MutationTaskSupport ||
        owner is! WorkbenchIoTaskControl) {
      return;
    }
    final guest = owner as GuestMutationSupport;
    final native = owner as MutationTaskSupport;
    if (!guest.supportsGuestMutationTasks || !native.supportsMutationTasks) {
      return;
    }
    final request = GuestMutationExecutionSession.forBackend(
      guest.guestMutationTasks,
      owner as WorkbenchIoTaskControl,
    ).request?.selection;
    if (request == null) return;
    _showMutationRecovery(request);
  }

  void _showMutationRecovery(MutationStartRequest request) {
    _updateView(
      () => _mutationRecoverySeed = MutationRecoverySeed(
        packageId: request.packageId,
        packageDigest: request.packageDigest,
        subject: request.subject,
        disposition: request.disposition,
      ),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final target = _mutationRecoveryKey.currentContext;
      if (target != null) {
        unawaited(
          Scrollable.ensureVisible(
            target,
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
          ),
        );
      }
    });
  }

  Widget _ioGroup(String id, Widget child) => Glass(
    key: ValueKey('io-group:$id'),
    componentId: 'io:$id',
    p: AppearanceScope.of(context),
    child: Padding(padding: const EdgeInsets.all(20), child: child),
  );

  Widget _ioSettings() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _note(L10n.of(context).mainIoSettingsGuide),
      const SizedBox(height: 12),
      Align(
        alignment: Alignment.centerRight,
        child: _button(
          L10n.of(context).pluginsRefreshList,
          'plugin-refresh',
          _refresh,
          icon: Icons.refresh,
        ),
      ),
      if (_busy) const LinearProgressIndicator(),
      if (_message != null) _note(_message!(L10n.of(context))),
      const SizedBox(height: 16),
      SettingsSections(
        children: [
          _ioGroup(
            'permissions',
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  L10n.of(context).pluginsIoTitle,
                  style: TextStyle(
                    color: widget.ink,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (_confirmed &&
                    !_entries.any(
                      (e) => e.declaredIo.isNotEmpty || e.approvedIo.isNotEmpty,
                    ))
                  _note(L10n.of(context).mainIoNoDeclarations),
                for (final entry in _entries.where(
                  (e) => e.declaredIo.isNotEmpty || e.approvedIo.isNotEmpty,
                ))
                  PageStorage(
                    key: ValueKey('io-permission-storage-${entry.id}'),
                    bucket: PageStorageBucket(),
                    child: ExpansionTile(
                      key: ValueKey('plugin-io-entry-${entry.id}'),
                      tilePadding: EdgeInsets.zero,
                      title: Text(entry.name),
                      children: [_ioPermissions(entry)],
                    ),
                  ),
              ],
            ),
          ),
          if (widget.backend is WorkbenchServiceControl) ...[
            _ioGroup(
              'ServiceManager',
              ServiceManager(
                backend: widget.backend as WorkbenchServiceControl,
                plugins: _confirmed ? _entries : const [],
                registryRevision: _confirmed ? _revision : null,
                ink: widget.ink,
                muted: widget.muted,
                line: widget.line,
                radius: widget.radius,
              ),
            ),
          ],
          if (widget.backend is WorkbenchServiceRunControl &&
              widget.backend is WorkbenchServiceControl &&
              widget.backend is WorkbenchIoTaskControl) ...[
            _ioGroup(
              'ServiceRunManager',
              ServiceRunManager(
                backend: widget.backend as WorkbenchServiceRunControl,
                ioBackend: widget.backend as WorkbenchIoTaskControl,
                metadataBackend: widget.backend as WorkbenchServiceControl,
                endpointBackend: widget.backend is WorkbenchEndpointControl
                    ? widget.backend as WorkbenchEndpointControl
                    : null,
                plugins: _confirmed ? _entries : const [],
                registryRevision: _confirmed ? _revision : null,
                ink: widget.ink,
                muted: widget.muted,
                line: widget.line,
                radius: widget.radius,
                onChanged: widget.onChanged,
              ),
            ),
          ],
          if (widget.backend is GuestMutationSupport &&
              (widget.backend as GuestMutationSupport)
                  .supportsGuestMutationTasks &&
              widget.backend is WorkbenchIoTaskControl)
            _ioGroup(
              'GuestMutationExecutionManager',
              GuestMutationExecutionManager(
                backend:
                    (widget.backend as GuestMutationSupport).guestMutationTasks,
                ioBackend: widget.backend as WorkbenchIoTaskControl,
                plugins: _confirmed ? _entries : const [],
                registryRevision: _confirmed ? _revision : null,
                ink: widget.ink,
                muted: widget.muted,
                line: widget.line,
                radius: widget.radius,
                onChanged: widget.onChanged,
                onOpenRecovery:
                    widget.backend is MutationTaskSupport &&
                        (widget.backend as MutationTaskSupport)
                            .supportsMutationTasks
                    ? _openGuestMutationRecovery
                    : null,
              ),
            ),
          if (widget.backend is MutationTaskSupport &&
              (widget.backend as MutationTaskSupport).supportsMutationTasks &&
              widget.backend is WorkbenchIoTaskControl)
            _ioGroup(
              'MutationExecutionManager',
              MutationExecutionManager(
                backend: (widget.backend as MutationTaskSupport).mutationTasks,
                ioBackend: widget.backend as WorkbenchIoTaskControl,
                plugins: _confirmed ? _entries : const [],
                registryRevision: _confirmed ? _revision : null,
                ink: widget.ink,
                muted: widget.muted,
                line: widget.line,
                radius: widget.radius,
                onChanged: widget.onChanged,
                onOpenRecovery: _openMutationRecovery,
              ),
            ),
          if (widget.backend is MutationTaskSupport &&
              (widget.backend as MutationTaskSupport).supportsMutationTasks &&
              widget.backend is WorkbenchIoTaskControl)
            _ioGroup(
              'MutationRecoveryManager',
              MutationRecoveryManager(
                key: _mutationRecoveryKey,
                seed: _mutationRecoverySeed,
                backend: (widget.backend as MutationTaskSupport).mutationTasks,
                ioBackend: widget.backend as WorkbenchIoTaskControl,
                plugins: _confirmed ? _entries : const [],
                registryRevision: _confirmed ? _revision : null,
                ink: widget.ink,
                muted: widget.muted,
                line: widget.line,
                radius: widget.radius,
                onChanged: widget.onChanged,
              ),
            ),
          if (_watchControls)
            _ioGroup(
              'FsWatchManager',
              FsWatchManager(
                backend: widget.backend as FsWatchBackend,
                ioBackend: widget.backend as WorkbenchIoTaskControl,
                plugins: _confirmed ? _entries : const [],
                registryRevision: _confirmed ? _revision : null,
                ink: widget.ink,
                muted: widget.muted,
                line: widget.line,
                radius: widget.radius,
                onChanged: widget.onChanged,
              ),
            ),
          if (widget.backend is DirectoryTaskBackend &&
              widget.backend is DirectoryTaskPlatformCapabilities &&
              (widget.backend as DirectoryTaskPlatformCapabilities)
                  .supportsSelectedDirectoryTasks &&
              widget.backend is WorkbenchIoTaskControl)
            _ioGroup(
              'DirectoryTaskManager',
              DirectoryTaskManager(
                backend: widget.backend as DirectoryTaskBackend,
                ioBackend: widget.backend as WorkbenchIoTaskControl,
                plugins: _confirmed ? _entries : const [],
                registryRevision: _confirmed ? _revision : null,
                ink: widget.ink,
                muted: widget.muted,
                line: widget.line,
                radius: widget.radius,
                onChanged: widget.onChanged,
              ),
            ),
          if (widget.backend is FileTaskBackend &&
              widget.backend is FileTaskPlatformCapabilities &&
              (widget.backend as FileTaskPlatformCapabilities)
                  .supportsSelectedFileTasks &&
              widget.backend is WorkbenchIoTaskControl)
            _ioGroup(
              'FileTaskManager',
              FileTaskManager(
                backend: widget.backend as FileTaskBackend,
                ioBackend: widget.backend as WorkbenchIoTaskControl,
                plugins: _confirmed ? _entries : const [],
                registryRevision: _confirmed ? _revision : null,
                ink: widget.ink,
                muted: widget.muted,
                line: widget.line,
                radius: widget.radius,
                onChanged: widget.onChanged,
              ),
            ),
          if (widget.backend is WorkbenchIoTaskControl &&
              widget.backend is WorkbenchEndpointControl) ...[
            _ioGroup(
              'HttpTaskManager',
              HttpTaskManager(
                watchSession: _watchControls
                    ? FsWatchSession.forBackend(
                        widget.backend as FsWatchBackend,
                        widget.backend as WorkbenchIoTaskControl,
                      )
                    : null,
                directorySession: widget.backend is DirectoryTaskBackend
                    ? DirectoryTaskSession.forBackend(
                        widget.backend as DirectoryTaskBackend,
                        widget.backend as WorkbenchIoTaskControl,
                      )
                    : null,
                fileSession: widget.backend is FileTaskBackend
                    ? FileTaskSession.forBackend(
                        widget.backend as FileTaskBackend,
                        widget.backend as WorkbenchIoTaskControl,
                      )
                    : null,
                backend: widget.backend as WorkbenchIoTaskControl,
                serviceSession: widget.backend is WorkbenchServiceRunControl
                    ? ServiceRunSession.forBackend(
                        widget.backend as WorkbenchServiceRunControl,
                        widget.backend as WorkbenchIoTaskControl,
                      )
                    : null,
                endpointBackend: widget.backend as WorkbenchEndpointControl,
                plugins: _confirmed ? _entries : const [],
                registryRevision: _confirmed ? _revision : null,
                ink: widget.ink,
                muted: widget.muted,
                line: widget.line,
                radius: widget.radius,
                onChanged: widget.onChanged,
              ),
            ),
          ],
          if (widget.backend case final WorkbenchOAuthControl oauth
              when oauth.supportsOAuthAccounts &&
                  _confirmed &&
                  _revision != null &&
                  _entries.any(
                    (e) =>
                        e.declaredIo.contains('http-request') &&
                        e.declaredIo.contains('credential-use'),
                  ))
            _ioGroup(
              'OAuthAccountManager',
              OAuthAccountManager(
                backend: oauth,
                entries: _entries,
                revision: _revision!,
                onCatalogChanged: () async {
                  await _guard((backend, epoch) async {
                    await _loadPages(backend, epoch);
                    if (_current(backend, epoch)) widget.onChanged();
                  }, (l) => l.pluginsListUnknown);
                },
              ),
            ),
          if (widget.backend is WorkbenchCredentialControl) ...[
            _ioGroup(
              'CredentialManager',
              CredentialManager(
                backend: widget.backend as WorkbenchCredentialControl,
                ink: widget.ink,
                muted: widget.muted,
                line: widget.line,
                radius: widget.radius,
              ),
            ),
          ],
          if (widget.backend is WorkbenchEndpointControl &&
              _confirmed &&
              _revision != null) ...[
            _ioGroup(
              'EndpointManager',
              EndpointManager(
                backend: widget.backend as WorkbenchEndpointControl,
                plugins: _entries,
                registryRevision: _revision!,
                credentialBackend: widget.backend is WorkbenchCredentialControl
                    ? widget.backend as WorkbenchCredentialControl
                    : null,
                ink: widget.ink,
                muted: widget.muted,
                line: widget.line,
                radius: widget.radius,
              ),
            ),
          ],
        ],
      ),
    ],
  );
}
