import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../plugins/plugin_library.dart';
import 'ui_plugin_controller.dart';
import 'ui_effect_spec.dart';

abstract interface class EffectPluginStore {
  Future<String?> read();
  Future<void> write(String value);
}

/// Only built-in preset and eco override live here. External effect activation belongs to the registry.
class LocalEffectPluginStore implements EffectPluginStore {
  static const key = 'morrow.ui-effect-options.v1';

  @override
  Future<String?> read() async =>
      (await SharedPreferences.getInstance()).getString(key);

  @override
  Future<void> write(String value) async {
    if (!await (await SharedPreferences.getInstance()).setString(key, value)) {
      throw StateError('UI effect options could not be saved');
    }
  }
}

class MemoryEffectPluginStore implements EffectPluginStore {
  String? value;

  @override
  Future<String?> read() async => value;

  @override
  Future<void> write(String value) async => this.value = value;
}

/// Executes bounded pure effect/material providers through the existing plugin manager.
/// Supports an orthogonal Eco override to cap GPU/VRAM cost across any theme or preset.
class EffectPluginController extends UiPluginController<UiEffectSpec> {
  EffectPluginController({required this.store, ExternalPluginControl? backend})
    : super(UiPluginSlot.effect, backend);

  final EffectPluginStore store;
  UiEffectSpec _preset = UiEffectSpec.defaultPreset;
  UiEffectSpec get preset => _preset;
  bool get externalActive => plugin != null;

  bool _ecoOverride = false;
  bool get ecoOverride => _ecoOverride;
  bool get ecoEffective =>
      _ecoOverride ||
      (plugin ?? _preset).performanceTier == UiPerformanceTier.eco;

  UiEffectSpec get effectiveEffect {
    final base = plugin ?? _preset;
    return _ecoOverride ? base.withEcoCaps() : base;
  }

  Future<bool> setEcoMode(bool value) => serial(() async {
    await store.write(
      jsonEncode({'presetId': _preset.id, 'ecoOverride': value}),
    );
    _ecoOverride = value;
  });

  @override
  Future<void> readPreferences() async {
    try {
      final saved = await store.read();
      if (saved != null) {
        final data = jsonDecode(saved);
        if (data is Map) {
          if (data['presetId'] is String) {
            _preset =
                UiEffectSpec.byId(data['presetId'] as String) ??
                UiEffectSpec.defaultPreset;
          }
          if (data['ecoOverride'] is bool) {
            _ecoOverride = data['ecoOverride'] as bool;
          }
        }
      }
    } catch (_) {
      _preset = UiEffectSpec.defaultPreset;
      _ecoOverride = false;
    }
  }

  @override
  Future<UiEffectSpec> describe(
    ExternalPluginControl api,
    PluginLibraryEntry entry,
    BigInt revision,
  ) async {
    final handler = entry.handlers.singleWhere(
      (h) =>
          h.name == effectDescriptionHandler &&
          h.inputType == effectRequestType &&
          h.outputType == effectOutputType,
    );
    final raw = await api.transformExternal(
      entry,
      revision,
      handler,
      Uint8List(0),
    );
    return UiEffectSpec.parse(utf8.decode(raw), expectedId: entry.id);
  }

  Future<bool> selectPreset(String presetId, {UiPluginView? displayed}) {
    final next = UiEffectSpec.byId(presetId);
    if (next == null) {
      return serial(
        () async => throw ArgumentError.value(
          presetId,
          'presetId',
          'Unknown effect preset',
        ),
      );
    }
    return applyPreset(displayed, () async {
      await store.write(
        jsonEncode({'presetId': next.id, 'ecoOverride': _ecoOverride}),
      );
      _preset = next;
    });
  }
}

class EffectPluginScope extends InheritedNotifier<EffectPluginController> {
  const EffectPluginScope({
    super.key,
    required EffectPluginController controller,
    required super.child,
  }) : super(notifier: controller);

  static EffectPluginController? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<EffectPluginScope>()?.notifier;
}
