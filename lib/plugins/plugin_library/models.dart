part of '../plugin_library.dart';

class PluginLibraryPage {
  const PluginLibraryPage({
    required this.revision,
    required this.entries,
    required this.cursor,
  });
  final BigInt revision;
  final List<PluginLibraryEntry> entries;
  final String cursor;
}

/// Package-declared ceilings only. Constructing this never grants a live budget.
final class PluginMutationBudget {
  PluginMutationBudget({
    required this.maxJobBytes,
    required this.maxBytes,
    this.maxResources = 0,
  }) {
    if (maxJobBytes <= BigInt.zero ||
        maxJobBytes > BigInt.from(32 * 1024 * 1024) ||
        maxBytes < maxJobBytes ||
        maxBytes > BigInt.from(256 * 1024 * 1024) ||
        maxResources < 0 ||
        maxResources > 128) {
      throw const FormatException('Invalid declared mutation budget');
    }
  }

  final BigInt maxJobBytes, maxBytes;
  final int maxResources;
}

class PluginLibraryEntry {
  PluginLibraryEntry({
    required this.id,
    required this.name,
    required this.version,
    required this.digest,
    required this.enabled,
    required this.builtin,
    required this.available,
    required this.declared,
    required this.approved,
    required this.dependencies,
    required this.handlers,
    required this.issue,
    this.declaredIo = const [],
    this.approvedIo = const [],
    this.ioHandlers = const [],
    this.mutationSupported = false,
    this.contentTaskSupported = false,
    this.changesMetadataSupported = false,
    this.directorySupported = false,
    this.fsWatchSupported = false,
    this.fsWatchApproved = false,
    List<String> fsWatchHandlers = const [],
    this.fsWatchLimits,
    this.blobUploadSupported = false,
    this.blobUploadApproved = false,
    this.blobUploadHandlers = const [],
    this.blobPlanners = const [],
    this.blobUploadMaxBytes,
    this.mutationBudget,
    this.channelSupported = false,
    this.channelHandlers = const [],
    this.channelKinds = const [],
    this.channelBudget,
  }) : fsWatchHandlers = List.unmodifiable(fsWatchHandlers) {
    if (fsWatchSupported) {
      for (final handler in fsWatchHandlers) {
        FsWatchValidation.handler(handler);
      }
      if (fsWatchLimits == null ||
          fsWatchHandlers.isEmpty ||
          fsWatchHandlers.length > 16 ||
          fsWatchHandlers.toSet().length != fsWatchHandlers.length ||
          ioHandlers.toSet().length != ioHandlers.length ||
          ioHandlers.length != fsWatchHandlers.length ||
          fsWatchHandlers.any((h) => !ioHandlers.contains(h)) ||
          declaredIo.length != 1 ||
          declaredIo.single != 'file-list' ||
          handlers.isNotEmpty ||
          declared.isNotEmpty ||
          dependencies.isNotEmpty ||
          channelSupported ||
          blobUploadSupported ||
          mutationSupported) {
        throw const FormatException(
          'Invalid directory observation declaration',
        );
      }
    } else if (fsWatchApproved ||
        fsWatchHandlers.isNotEmpty ||
        fsWatchLimits != null) {
      throw const FormatException(
        'Directory observation metadata without support',
      );
    }
    if (blobPlanners.isNotEmpty &&
        (!blobUploadSupported ||
            blobPlanners.map((p) => p.handler).toSet().length !=
                blobPlanners.length ||
            blobPlanners.any(
              (p) =>
                  !blobUploadHandlers.contains(p.uploadHandler) ||
                  blobUploadHandlers.contains(p.handler) ||
                  handlers
                          .where(
                            (h) =>
                                h.name == p.handler &&
                                h.outputType == BlobPlanRequest.outputType &&
                                h.maxInputBytes <= 32768 &&
                                h.maxOutputBytes > 0 &&
                                h.maxOutputBytes <= 34816,
                          )
                          .length !=
                      1,
            ))) {
      throw const FormatException('Invalid package planning mapping');
    }
    if (mutationBudget != null && !mutationSupported) {
      throw const FormatException('Mutation budget without mutation feature');
    }
  }
  final String id, name, version, issue;
  final Uint8List digest;
  final bool enabled, builtin, available;
  final List<String> declared, approved, dependencies, declaredIo, approvedIo;
  final List<PluginTransformHandler> handlers;
  final List<String> ioHandlers;
  final bool mutationSupported;
  final bool contentTaskSupported;
  final bool changesMetadataSupported;
  final bool directorySupported;
  final bool fsWatchSupported, fsWatchApproved;
  final List<String> fsWatchHandlers;
  final FsWatchLimits? fsWatchLimits;
  final bool blobUploadSupported, blobUploadApproved;
  final List<String> blobUploadHandlers;
  final List<BlobPlannerMapping> blobPlanners;
  final BigInt? blobUploadMaxBytes;
  final PluginMutationBudget? mutationBudget;
  final bool channelSupported;
  final List<String> channelHandlers;
  final List<ChannelSourceKind> channelKinds;
  final ChannelBudget? channelBudget;

  /// Catalog metadata enables only this UI entry; it grants no live authority.
  List<PluginTransformHandler> get directoryChannelHandlers {
    if (!channelSupported ||
        declared.isNotEmpty ||
        approved.isNotEmpty ||
        declaredIo.isNotEmpty ||
        approvedIo.isNotEmpty ||
        ioHandlers.isNotEmpty ||
        dependencies.isNotEmpty ||
        mutationSupported ||
        mutationBudget != null ||
        channelBudget == null ||
        channelKinds.isEmpty ||
        channelKinds.toSet().length != channelKinds.length ||
        channelHandlers.isEmpty ||
        channelHandlers.any((name) => name.isEmpty) ||
        channelHandlers.toSet().length != channelHandlers.length ||
        handlers.any((handler) => handler.name.isEmpty) ||
        handlers.map((handler) => handler.name).toSet().length !=
            handlers.length) {
      return const [];
    }
    final selected = <PluginTransformHandler>[];
    for (final name in channelHandlers) {
      final matches = handlers.where((handler) => handler.name == name);
      if (matches.length != 1) return const [];
      final handler = matches.single;
      if (handler.inputType != ChannelDirectory.inputType ||
          handler.maxInputBytes < ChannelDirectory.singleEndpointWireBytes ||
          handler.maxInputBytes > 65536) {
        return const [];
      }
      selected.add(handler);
    }
    return List.unmodifiable(selected);
  }

  bool get hasEligibleDirectoryChannels => directoryChannelHandlers.isNotEmpty;

  bool get isTheme =>
      !channelSupported && handlers.any((h) => h.isThemeDescriptor);

  bool get isLayout =>
      !channelSupported && handlers.any((h) => h.isLayoutDescriptor);

  bool get isEffect =>
      !channelSupported && handlers.any((h) => h.isEffectDescriptor);

  bool get isUiPresentationPlugin => isTheme || isLayout || isEffect;
}

class PluginTransformHandler {
  const PluginTransformHandler({
    required this.name,
    required this.inputType,
    required this.outputType,
    required this.maxInputBytes,
    required this.maxOutputBytes,
  });
  final String name, inputType, outputType;
  final int maxInputBytes, maxOutputBytes;

  bool get isThemeDescriptor =>
      name == 'theme.describe' &&
      inputType == 'morrow.ui.theme.request.v1' &&
      outputType == 'morrow.ui.theme.v1';

  bool get isLayoutDescriptor =>
      name == 'layout.describe' &&
      inputType == 'morrow.ui.layout.request.v1' &&
      outputType == 'morrow.ui.layout.v1';

  bool get isEffectDescriptor =>
      name == 'effect.describe' &&
      inputType == 'morrow.ui.effect.request.v1' &&
      outputType == 'morrow.ui.effect.v1';

  // A package may also expose ordinary transforms. Omit only the dedicated
  // presentation and managed-form handlers from the raw transform picker.
  bool get isUiHandler =>
      name == 'ui.form' ||
      name == 'ui.edit' ||
      isThemeDescriptor ||
      isLayoutDescriptor ||
      isEffectDescriptor ||
      (name == 'theme.artwork' &&
          inputType == 'morrow.ui.theme.chunk.v1' &&
          outputType == 'bytes');
}

abstract interface class ExternalPluginControl {
  Future<PluginLibraryPage> pluginPage({String cursor = '', BigInt? revision});
  Future<PluginLibraryPage> inspectPlugin(String path);
  Future<void> importPlugin(String path, Uint8List digest, BigInt revision);
  Future<void> configureExternal(
    PluginLibraryEntry entry,
    BigInt revision,
    List<String> approved,
    bool enable,
  );
  Future<void> configureExternalIo(
    PluginLibraryEntry entry,
    BigInt revision,
    List<String> approved,
  );
  Future<void> removeExternal(PluginLibraryEntry entry, BigInt revision);
  Future<Uint8List> transformExternal(
    PluginLibraryEntry entry,
    BigInt revision,
    PluginTransformHandler handler,
    Uint8List input,
  );
  PluginUiTransport createExternalPluginUi(
    PluginLibraryEntry entry,
    BigInt revision,
  );
}
