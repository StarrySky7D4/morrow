import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../plugins/plugin_library.dart';
import 'ui_plugin_controller.dart';
import 'ui_layout_spec.dart';

abstract interface class LayoutPluginStore {
  Future<String?> read();
  Future<void> write(String value);
}

/// Only built-in preset preference lives here. External layout activation belongs to the registry.
class LocalLayoutPluginStore implements LayoutPluginStore {
  static const key = 'morrow.ui-layout-options.v1';

  @override
  Future<String?> read() async =>
      (await SharedPreferences.getInstance()).getString(key);

  @override
  Future<void> write(String value) async {
    if (!await (await SharedPreferences.getInstance()).setString(key, value)) {
      throw StateError('UI layout options could not be saved');
    }
  }
}

class MemoryLayoutPluginStore implements LayoutPluginStore {
  String? value;

  @override
  Future<String?> read() async => value;

  @override
  Future<void> write(String value) async => this.value = value;
}

/// Executes bounded pure layout providers through the existing plugin manager.
/// Never grants content/IO privileges or activates an external package from preferences.
class LayoutPluginController extends UiPluginController<UiLayoutSpec> {
  LayoutPluginController({required this.store, ExternalPluginControl? backend})
    : super(UiPluginSlot.layout, backend);

  final LayoutPluginStore store;
  UiLayoutSpec _preset = UiLayoutSpec.defaultPreset;
  UiLayoutSpec get preset => _preset;
  bool get externalActive => plugin != null;
  UiLayoutSpec get effectiveLayout => plugin ?? _preset;

  @override
  Future<void> readPreferences() async {
    try {
      final saved = await store.read();
      if (saved != null) {
        final data = jsonDecode(saved);
        if (data is Map && data['presetId'] is String) {
          _preset =
              UiLayoutSpec.byId(data['presetId'] as String) ??
              UiLayoutSpec.defaultPreset;
        }
      }
    } catch (_) {
      _preset = UiLayoutSpec.defaultPreset;
    }
  }

  @override
  Future<UiLayoutSpec> describe(
    ExternalPluginControl api,
    PluginLibraryEntry entry,
    BigInt revision,
  ) async {
    final handler = entry.handlers.singleWhere(
      (h) =>
          h.name == layoutDescriptionHandler &&
          h.inputType == layoutRequestType &&
          h.outputType == layoutOutputType,
    );
    final raw = await api.transformExternal(
      entry,
      revision,
      handler,
      Uint8List(0),
    );
    return UiLayoutSpec.parse(utf8.decode(raw), expectedId: entry.id);
  }

  Future<bool> selectPreset(String presetId, {UiPluginView? displayed}) {
    final next = UiLayoutSpec.byId(presetId);
    if (next == null) {
      return serial(
        () async => throw ArgumentError.value(
          presetId,
          'presetId',
          'Unknown layout preset',
        ),
      );
    }
    return applyPreset(displayed, () async {
      await store.write(jsonEncode({'presetId': next.id}));
      _preset = next;
    });
  }
}

class LayoutPluginScope extends InheritedNotifier<LayoutPluginController> {
  const LayoutPluginScope({
    super.key,
    required LayoutPluginController controller,
    required super.child,
  }) : super(notifier: controller);

  static LayoutPluginController? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<LayoutPluginScope>()?.notifier;
}
