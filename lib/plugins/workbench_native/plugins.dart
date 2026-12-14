part of '../workbench_native.dart';

/// Decode package declarations for display only; no live authority is granted.
@visibleForTesting
PluginLibraryEntry decodePluginLibraryEntry(host.PluginEntryReader row) {
  List<String> texts(Iterable<String?>? values) => [
    for (final value in values ?? <String?>[])
      if (value != null) value else throw const FormatException('插件资料不完整'),
  ];
  if (!row.fsWatchSupported &&
      (row.fsWatchMaxFrames != 0 ||
          row.fsWatchMaxWireBytesBigInt != BigInt.zero ||
          row.fsWatchMaxWindowMs != 0)) {
    throw const FormatException('Observation ceilings without declaration');
  }
  return PluginLibraryEntry(
    id: row.packageId ?? '',
    name: row.name ?? '',
    version: row.packageVersion ?? '',
    digest: Uint8List.fromList(row.digest ?? []),
    enabled: row.enabled,
    builtin: row.builtin,
    available: row.available,
    declared: texts(row.declared),
    approved: texts(row.approved),
    declaredIo: texts(row.declaredIo),
    approvedIo: texts(row.approvedIo),
    ioHandlers: texts(row.ioHandlers),
    channelSupported: row.channelSupported,
    channelHandlers: texts(row.channelHandlers),
    channelKinds: [
      for (final kind in row.channelKinds ?? <int>[])
        if (kind == 1 || kind == 2)
          ChannelSourceKind.values[kind - 1]
        else
          throw const FormatException('Unknown package channel kind'),
    ],
    channelBudget: row.channelBudget == null
        ? null
        : ChannelTaskCodec.hostBudget(row.channelBudget!),
    mutationSupported: row.mutationSupported,
    contentTaskSupported: row.contentTaskSupported,
    changesMetadataSupported: row.changesMetadataSupported,
    directorySupported: row.directorySupported,
    fsWatchSupported: row.fsWatchSupported,
    fsWatchApproved: row.fsWatchApproved,
    fsWatchHandlers: texts(row.fsWatchHandlers),
    fsWatchLimits: row.fsWatchSupported
        ? FsWatchLimits(
            frames: row.fsWatchMaxFrames,
            wireBytes: row.fsWatchMaxWireBytesBigInt,
            windowMs: row.fsWatchMaxWindowMs,
          )
        : null,
    blobUploadSupported: row.blobUploadSupported,
    blobUploadApproved: row.blobUploadApproved,
    blobUploadHandlers: texts(row.blobUploadHandlers),
    blobPlanners: [
      for (final p in row.blobPlanners ?? <host.BlobPlannerReader>[])
        BlobPlannerMapping(p.handler ?? '', p.uploadHandler ?? ''),
    ],
    blobUploadMaxBytes: row.blobUploadSupported
        ? row.blobUploadMaxBytesBigInt
        : null,
    mutationBudget: switch (row.mutationBudget) {
      null => null,
      final budget => PluginMutationBudget(
        maxJobBytes: budget.maxJobBytesBigInt,
        maxBytes: budget.maxBytesBigInt,
        maxResources: budget.maxResources,
      ),
    },
    dependencies: texts(row.dependencies),
    issue: row.issue ?? '',
    handlers: [
      for (final handler in row.handlers ?? <host.PluginHandlerReader>[])
        PluginTransformHandler(
          name: handler.name ?? '',
          inputType: handler.inputType ?? '',
          outputType: handler.outputType ?? '',
          maxInputBytes: handler.maxInputBytes,
          maxOutputBytes: handler.maxOutputBytes,
        ),
    ],
  );
}

mixin _WorkbenchPlugins on _WorkbenchTransport
    implements
        WorkbenchPluginControl,
        ExternalPluginControl,
        PluginContentBackend,
        ThemePackageImportControl,
        WorkbenchOAuthControl {
  PluginManagementState _pluginState(host.ResponseReader r) =>
      PluginManagementState(
        revision: r.revisionBigInt,
        digest: Uint8List.fromList(r.sha256 ?? []),
        enabled: r.pluginEnabled,
        approved: r.pluginApproved,
        available: r.pluginAvailable,
        writable: !r.readOnly,
      );

  @override
  Future<PluginManagementState> pluginState() async =>
      _pluginState(await _call(host.Action.pluginState));
  @override
  Future<PluginManagementState> configurePlugin(
    PluginManagementState expected,
    bool enable,
  ) async => _pluginState(
    await _call(
      host.Action.pluginConfigure,
      configure: (r) {
        r.revisionBigInt = expected.revision;
        r.sha256 = expected.digest;
        r.limit = enable ? 1 : 0;
      },
    ),
  );
  @override
  PluginUiTransport createPluginUi() => _WorkbenchUiTransport(_owner);

  PluginLibraryPage _libraryPage(host.ResponseReader response) {
    final rows = response.plugins;
    if (rows != null && rows.length > 2) {
      throw const FormatException('插件目录超出分页范围');
    }
    return PluginLibraryPage(
      revision: response.revisionBigInt,
      cursor: response.cursor ?? '',
      entries: [
        for (final row in rows ?? <host.PluginEntryReader>[])
          decodePluginLibraryEntry(row),
      ],
    );
  }

  @override
  Future<PluginLibraryPage> pluginPage({
    String cursor = '',
    BigInt? revision,
  }) async => _libraryPage(
    await _call(
      host.Action.pluginCatalog,
      configure: (r) {
        r.cursor = cursor;
        r.catalogRevisionBound = revision != null;
        if (revision != null) r.revisionBigInt = revision;
      },
    ),
  );

  @override
  Future<PluginLibraryPage> inspectPlugin(String path) async => _libraryPage(
    await _call(
      host.Action.pluginInspect,
      configure: (r) => r.selectedPath = path,
    ),
  );

  @override
  bool get supportsThemePackageImport => channel is WorkbenchDeviceThemes;

  @override
  Future<PluginLibraryPage> inspectThemePackage(
    ThemePackageSelection selected,
  ) => _callDecoded(
    host.Action.pluginInspect,
    themeSelection: selected,
    decode: _libraryPage,
  );

  @override
  Future<void> importThemePackage(
    ThemePackageSelection selected,
    Uint8List digest,
    BigInt revision,
  ) => _callDecoded<void>(
    host.Action.pluginImport,
    themeSelection: selected,
    configure: (r) {
      r.sha256 = digest;
      r.revisionBigInt = revision;
    },
    decode: (_) {},
  );

  @override
  Future<void> importPlugin(
    String path,
    Uint8List digest,
    BigInt revision,
  ) async {
    await _call(
      host.Action.pluginImport,
      configure: (r) {
        r.selectedPath = path;
        r.sha256 = digest;
        r.revisionBigInt = revision;
      },
    );
  }

  void _externalSelection(
    host.RequestBuilder r,
    PluginLibraryEntry entry,
    BigInt revision,
  ) {
    r.id = entry.id;
    r.sha256 = entry.digest;
    r.revisionBigInt = revision;
  }

  @override
  bool get supportsOAuthAccounts => Platform.isWindows;

  @override
  Future<OAuthResult> accountControl(
    PluginLibraryEntry entry,
    BigInt revision,
    OAuthCommand command,
  ) {
    if (!supportsOAuthAccounts) throw UnsupportedError('Windows accounts');
    return _callDecoded<OAuthResult>(
      host.Action.oauthControl,
      configure: (r) {
        _externalSelection(r, entry, revision);
        command.encode(r.initOauthControl());
      },
      decode: (r) => command.decode(
        r.oauthView ??
            (throw const FormatException('Missing Windows account response')),
      ),
      clearReply: true,
    );
  }

  @override
  Future<PluginContentReceipt> runPluginContent(
    PluginLibraryEntry entry,
    BigInt revision,
    PluginContentRequest task,
  ) => _callDecoded<PluginContentReceipt>(
    host.Action.pluginContentTask,
    configure: (r) {
      _externalSelection(r, entry, revision);
      task.encode(r.initPluginContentTask());
    },
    decode: (r) => task.decode(
      r.pluginContentResult ??
          (throw const FormatException("Missing card task receipt")),
    ),
  );

  @override
  Future<void> configureExternal(
    PluginLibraryEntry entry,
    BigInt revision,
    List<String> approved,
    bool enable,
  ) async {
    await _call(
      host.Action.pluginApprove,
      configure: (r) {
        _externalSelection(r, entry, revision);
        r.limit = enable ? 1 : 0;
        final decisions = r.initApprovedCapabilities(approved.length);
        for (var index = 0; index < approved.length; index++) {
          decisions[index] = approved[index];
        }
      },
    );
  }

  @override
  Future<void> configureExternalIo(
    PluginLibraryEntry entry,
    BigInt revision,
    List<String> approved,
  ) async {
    await _call(
      host.Action.pluginApproveIo,
      configure: (r) {
        _externalSelection(r, entry, revision);
        final decisions = r.initApprovedIoCapabilities(approved.length);
        for (var index = 0; index < approved.length; index++) {
          decisions[index] = approved[index];
        }
      },
    );
  }

  @override
  Future<void> removeExternal(PluginLibraryEntry entry, BigInt revision) async {
    await _call(
      host.Action.pluginRemove,
      configure: (r) => _externalSelection(r, entry, revision),
    );
  }

  @override
  Future<Uint8List> transformExternal(
    PluginLibraryEntry entry,
    BigInt revision,
    PluginTransformHandler handler,
    Uint8List input,
  ) async {
    final response = await _call(
      host.Action.pluginTransform,
      configure: (r) {
        _externalSelection(r, entry, revision);
        r.handler = handler.name;
        r.inputType = handler.inputType;
        r.outputType = handler.outputType;
        r.payload = input;
      },
    );
    return Uint8List.fromList(response.payload ?? []);
  }

  @override
  PluginUiTransport createExternalPluginUi(
    PluginLibraryEntry entry,
    BigInt revision,
  ) => _WorkbenchUiTransport(_owner, entry: entry, expectedRevision: revision);
}

class _WorkbenchUiTransport implements PluginUiTransport {
  _WorkbenchUiTransport(this.backend, {this.entry, this.expectedRevision});
  final RustWorkbench backend;
  final PluginLibraryEntry? entry;
  final BigInt? expectedRevision;
  BigInt? _generation;
  Future<PluginUiReply>? _opening;
  Future<void>? _closing;
  bool _closed = false;
  PluginUiReply _reply(host.ResponseReader r) {
    final generation = r.uiGenerationBigInt;
    _generation ??= generation;
    if (_generation != generation) throw const FormatException('表单代次不匹配');
    final failure = switch (r.uiCode) {
      0 => null,
      1 => PluginUiFailureKind.rejected,
      2 => PluginUiFailureKind.plugin,
      3 => PluginUiFailureKind.execution,
      4 => PluginUiFailureKind.unavailable,
      _ => throw const FormatException('未知表单状态'),
    };
    return PluginUiReply(
      view: r.uiView ?? '',
      generation: generation,
      revision: r.revisionBigInt,
      serial: r.uiSerialBigInt,
      documentBytes: failure == null ? r.payload : null,
      failure: failure == null
          ? null
          : PluginUiFailure(
              failure,
              r.uiFailure ?? '',
              hostMessage: switch (failure) {
                PluginUiFailureKind.rejected => PluginUiHostMessage.rejected,
                PluginUiFailureKind.execution => PluginUiHostMessage.execution,
                PluginUiFailureKind.unavailable =>
                  PluginUiHostMessage.unavailable,
                _ => null,
              },
            ),
    );
  }

  @override
  Future<PluginUiReply> open(String seed) {
    if (_closed || _opening != null) throw StateError('表单已打开或关闭');
    return _opening = backend
        ._call(
          entry == null ? host.Action.uiOpen : host.Action.externalUiOpen,
          configure: (r) {
            r.name = seed;
            if (entry != null) {
              backend._externalSelection(r, entry!, expectedRevision!);
            }
          },
        )
        .then(_reply);
  }

  @override
  Future<PluginUiReply> event(Uint8List bytes) async {
    if (_closed || _generation == null) throw StateError('表单不可用');
    return _reply(
      await backend._call(
        entry == null ? host.Action.uiEvent : host.Action.externalUiEvent,
        configure: (r) {
          if (entry != null) r.id = entry!.id;
          r.offsetBigInt = _generation!;
          r.payload = bytes;
        },
      ),
    );
  }

  @override
  Future<void> close() {
    final current = _closing;
    if (current != null) return current;
    late Future<void> observed;
    observed = _close().then<void>(
      (_) {},
      onError: (Object error, StackTrace stack) {
        if (identical(_closing, observed)) _closing = null;
        Error.throwWithStackTrace(error, stack);
      },
    );
    return _closing = observed;
  }

  Future<void> _close() async {
    _closed = true;
    try {
      await _opening;
    } catch (_) {
      return;
    }
    if (_generation != null) {
      await backend._call(
        entry == null ? host.Action.uiClose : host.Action.externalUiClose,
        configure: (r) {
          if (entry != null) r.id = entry!.id;
          r.offsetBigInt = _generation!;
        },
      );
    }
  }
}
