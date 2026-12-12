import 'dart:convert';
import 'dart:typed_data';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../plugins/plugin_library.dart';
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
class EffectPluginController extends ChangeNotifier {
  EffectPluginController({required this.store, this.backend});

  final EffectPluginStore store;
  final ExternalPluginControl? backend;

  UiEffectSpec _preset = UiEffectSpec.defaultPreset;
  UiEffectSpec? _plugin;
  String? _digest;
  List<PluginLibraryEntry> _entries = [];
  BigInt? _revision;
  bool _ecoOverride = false;
  Object? _error;
  bool _disposed = false;
  int _pending = 0;
  Future<void> _tail = Future.value();

  List<PluginLibraryEntry> get entries => List.unmodifiable(_entries);
  UiEffectSpec? get plugin => _plugin;
  UiEffectSpec get preset => _preset;
  bool get externalActive => _plugin != null;
  bool get ecoOverride => _ecoOverride;
  bool get ecoEffective =>
      _ecoOverride || (_plugin ?? _preset).performanceTier == UiPerformanceTier.eco;

  UiEffectSpec get effectiveEffect {
    final base = _plugin ?? _preset;
    return _ecoOverride ? base.withEcoCaps() : base;
  }

  bool get busy => _pending > 0;
  Object? get error => _error;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<bool> _serial(Future<void> Function() action) {
    if (_disposed) return Future.value(false);
    _pending++;
    _notify();
    final result = _tail.then((_) async {
      if (_disposed) return false;
      try {
        await action();
        _error = null;
        return true;
      } catch (error) {
        _error = error;
        return false;
      }
    });
    _tail = result.then((_) {
      _pending--;
      _notify();
    });
    return result;
  }

  Future<void> _persistPrefs() => store.write(
    jsonEncode({'presetId': _preset.id, 'ecoOverride': _ecoOverride}),
  );

  Future<void> restore() async {
    await _serial(() async {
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
      await _refresh();
    });
  }

  Future<void> refresh() => _serial(_refresh);

  Future<void> _refresh() async {
    final api = backend;
    if (api == null) {
      _plugin = null;
      _digest = null;
      _entries = [];
      return;
    }
    try {
      var page = await api.pluginPage();
      final revision = page.revision;
      final effects = <PluginLibraryEntry>[];
      final cursors = <String>{};
      var total = 0;
      while (true) {
        if (page.revision != revision ||
            (total += page.entries.length) > 1024) {
          throw const FormatException('Invalid plugin catalog');
        }
        effects.addAll(page.entries.where((entry) => entry.isEffect));
        if (page.cursor.isEmpty) break;
        if (!cursors.add(page.cursor)) {
          throw const FormatException('Repeated catalog cursor');
        }
        page = await api.pluginPage(cursor: page.cursor, revision: revision);
      }
      _entries = effects;
      _revision = revision;
      final enabled = effects.where((e) => e.enabled).toList();
      if (enabled.length > 1) throw StateError('Multiple active effect plugins');
      if (enabled.isEmpty) {
        _plugin = null;
        _digest = null;
        return;
      }
      final entry = enabled.single;
      if (!entry.available) throw StateError('Effect plugin unavailable');
      final digest = base64Encode(entry.digest);
      if (_digest == digest && _plugin?.id == entry.id) return;
      _plugin = null;
      _digest = null;
      _notify();
      final describe = entry.handlers.singleWhere(
        (h) =>
            h.name == effectDescriptionHandler &&
            h.inputType == effectRequestType &&
            h.outputType == effectOutputType,
      );
      final raw = await api.transformExternal(
        entry,
        revision,
        describe,
        Uint8List(0),
      );
      final effect = UiEffectSpec.parse(
        utf8.decode(raw),
        expectedId: entry.id,
      );
      if ((await api.pluginPage()).revision != revision) {
        throw StateError('Effect selection changed');
      }
      if (!_disposed) {
        _plugin = effect;
        _digest = digest;
      }
    } catch (_) {
      _plugin = null;
      _digest = null;
      rethrow;
    }
  }

  Future<bool> selectPreset(String presetId) => _serial(() async {
    final next = UiEffectSpec.byId(presetId);
    if (next == null) {
      throw ArgumentError.value(presetId, 'presetId', 'Unknown effect preset');
    }
    final prev = _preset;
    _preset = next;
    try {
      await _persistPrefs();
    } catch (_) {
      _preset = prev;
      rethrow;
    }
  });

  Future<bool> setEcoMode(bool value) => _serial(() async {
    final prev = _ecoOverride;
    _ecoOverride = value;
    try {
      await _persistPrefs();
    } catch (_) {
      _ecoOverride = prev;
      rethrow;
    }
  });

  Future<bool> activate(String id) => _serial(() async {
    await _refresh();
    final entry = _entries.singleWhere((e) => e.id == id);
    if (!entry.declared.every(entry.approved.contains)) {
      throw StateError('Effect plugin requires approval');
    }
    try {
      await backend!.configureExternal(entry, _revision!, entry.approved, true);
    } finally {
      await _refresh();
    }
  });

  Future<bool> deactivate() => _serial(() async {
    await _refresh();
    final entry = _entries.where((e) => e.enabled).firstOrNull;
    try {
      if (entry != null) {
        await backend!.configureExternal(
          entry,
          _revision!,
          entry.approved,
          false,
        );
      }
    } finally {
      await _refresh();
    }
  });

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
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
