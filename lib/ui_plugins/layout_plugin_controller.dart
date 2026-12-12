import 'dart:convert';
import 'dart:typed_data';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../plugins/plugin_library.dart';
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
class LayoutPluginController extends ChangeNotifier {
  LayoutPluginController({required this.store, this.backend});

  final LayoutPluginStore store;
  final ExternalPluginControl? backend;

  UiLayoutSpec _preset = UiLayoutSpec.defaultPreset;
  UiLayoutSpec? _plugin;
  String? _digest;
  List<PluginLibraryEntry> _entries = [];
  BigInt? _revision;
  Object? _error;
  bool _disposed = false;
  int _pending = 0;
  Future<void> _tail = Future.value();

  List<PluginLibraryEntry> get entries => List.unmodifiable(_entries);
  UiLayoutSpec? get plugin => _plugin;
  UiLayoutSpec get preset => _preset;
  UiLayoutSpec get effectiveLayout => _plugin ?? _preset;
  bool get externalActive => _plugin != null;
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

  Future<void> restore() async {
    await _serial(() async {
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
      final layouts = <PluginLibraryEntry>[];
      final cursors = <String>{};
      var total = 0;
      while (true) {
        if (page.revision != revision ||
            (total += page.entries.length) > 1024) {
          throw const FormatException('Invalid plugin catalog');
        }
        layouts.addAll(page.entries.where((entry) => entry.isLayout));
        if (page.cursor.isEmpty) break;
        if (!cursors.add(page.cursor)) {
          throw const FormatException('Repeated catalog cursor');
        }
        page = await api.pluginPage(cursor: page.cursor, revision: revision);
      }
      _entries = layouts;
      _revision = revision;
      final enabled = layouts.where((e) => e.enabled).toList();
      if (enabled.length > 1) throw StateError('Multiple active layout plugins');
      if (enabled.isEmpty) {
        _plugin = null;
        _digest = null;
        return;
      }
      final entry = enabled.single;
      if (!entry.available) throw StateError('Layout plugin unavailable');
      final digest = base64Encode(entry.digest);
      if (_digest == digest && _plugin?.id == entry.id) return;
      _plugin = null;
      _digest = null;
      _notify();
      final describe = entry.handlers.singleWhere(
        (h) =>
            h.name == layoutDescriptionHandler &&
            h.inputType == layoutRequestType &&
            h.outputType == layoutOutputType,
      );
      final raw = await api.transformExternal(
        entry,
        revision,
        describe,
        Uint8List(0),
      );
      final layout = UiLayoutSpec.parse(
        utf8.decode(raw),
        expectedId: entry.id,
      );
      if ((await api.pluginPage()).revision != revision) {
        throw StateError('Layout selection changed');
      }
      if (!_disposed) {
        _plugin = layout;
        _digest = digest;
      }
    } catch (_) {
      _plugin = null;
      _digest = null;
      rethrow;
    }
  }

  Future<bool> selectPreset(String presetId) => _serial(() async {
    final next = UiLayoutSpec.byId(presetId);
    if (next == null) {
      throw ArgumentError.value(presetId, 'presetId', 'Unknown layout preset');
    }
    final prev = _preset;
    _preset = next;
    try {
      await store.write(jsonEncode({'presetId': next.id}));
    } catch (_) {
      _preset = prev;
      rethrow;
    }
  });

  Future<bool> activate(String id) => _serial(() async {
    await _refresh();
    final entry = _entries.singleWhere((e) => e.id == id);
    if (!entry.declared.every(entry.approved.contains)) {
      throw StateError('Layout plugin requires approval');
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

class LayoutPluginScope extends InheritedNotifier<LayoutPluginController> {
  const LayoutPluginScope({
    super.key,
    required LayoutPluginController controller,
    required super.child,
  }) : super(notifier: controller);

  static LayoutPluginController? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<LayoutPluginScope>()?.notifier;
}
