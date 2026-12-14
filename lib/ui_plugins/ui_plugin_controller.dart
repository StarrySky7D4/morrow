import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../plugins/plugin_library.dart';

enum UiPluginSlot {
  theme,
  layout,
  effect;

  bool accepts(PluginLibraryEntry entry) => switch (this) {
    theme => entry.isTheme,
    layout => entry.isLayout,
    effect => entry.isEffect,
  };
}

/// Captured when rendering the controls, not when a queued action executes.
/// Copy digest bytes into immutable keys even if a backend reuses a buffer.
class UiPluginView {
  UiPluginView._(
    this._slot,
    this._revision,
    Iterable<PluginLibraryEntry> catalog,
  ) : entries = List.unmodifiable(catalog.where(_slot.accepts)) {
    for (final entry in entries) {
      _digests[entry.id] = base64Encode(entry.digest);
    }
  }

  final UiPluginSlot _slot;
  final BigInt? _revision;
  final List<PluginLibraryEntry> entries;
  final _digests = <String, String>{};

  PluginLibraryEntry? get _enabled =>
      entries.where((entry) => entry.enabled).singleOrNull;
  bool get hasEnabled => entries.any((entry) => entry.enabled);

  bool _matches(UiPluginView current, String? id) {
    if (_slot != current._slot || _revision != current._revision) return false;
    if (id == null) return !hasEnabled && !current.hasEnabled;
    if (_digests[id] == null || _digests[id] != current._digests[id]) {
      return false;
    }
    final before = entries.singleWhere((entry) => entry.id == id);
    final after = current.entries.singleWhere((entry) => entry.id == id);
    return before.version == after.version &&
        before.enabled == after.enabled &&
        before.available == after.available;
  }
}

class UiPluginSelectionChanged implements Exception {
  const UiPluginSelectionChanged();
}

/// The host enables/disables packages, not individual handlers. Serialize
/// choices per host and invalidate all three slots from one catalog snapshot.
class _UiRegistry {
  static final _registries = Expando<_UiRegistry>();
  static _UiRegistry forHost(ExternalPluginControl? host) =>
      host == null ? _UiRegistry() : (_registries[host] ??= _UiRegistry());

  final slots = <UiPluginController>{};
  Future<void> tail = Future.value();
  int pending = 0;

  void notify() {
    for (final slot in slots.toList()) {
      slot._notify();
    }
  }

  Future<PluginLibraryPage> read(ExternalPluginControl api) async {
    var page = await api.pluginPage();
    final revision = page.revision;
    final entries = <PluginLibraryEntry>[];
    final cursors = <String>{};
    while (true) {
      if (page.revision != revision ||
          entries.length + page.entries.length > 1024 ||
          !cursors.add(page.cursor) ||
          cursors.length > 1024) {
        throw const FormatException('Invalid plugin catalog');
      }
      entries.addAll(page.entries);
      if (page.cursor.isEmpty) break;
      page = await api.pluginPage(cursor: page.cursor, revision: revision);
    }
    if (entries.map((entry) => entry.id).toSet().length != entries.length) {
      throw const FormatException('Duplicate plugin id');
    }
    return PluginLibraryPage(revision: revision, entries: entries, cursor: '');
  }

  Future<void> refresh(ExternalPluginControl api) async {
    try {
      final catalog = await read(api);
      final controllers = slots.toList();
      // Drop displaced presentations before running any replacement provider.
      final changed = controllers
          .where((slot) => slot.view._revision != catalog.revision)
          .toList();
      for (final slot in controllers) {
        slot._bind(catalog);
      }
      notify();
      final publications = <VoidCallback>[];
      for (final slot in controllers) {
        if (!slot.disposed) await slot._describe(api, publications);
      }
      // Never publish descriptors or artwork from an obsolete revision.
      if ((await api.pluginPage()).revision != catalog.revision) {
        throw const UiPluginSelectionChanged();
      }
      // A completed change in another slot supersedes stale action notices.
      // A failed readback, or an unrelated refresh of the same revision, does not.
      for (final slot in changed) {
        slot._actionError = null;
      }
      for (final publish in publications) {
        publish();
      }
    } catch (error) {
      for (final slot in slots) {
        slot._bind(null);
        slot._loadError = error;
      }
      rethrow;
    }
  }
}

abstract class UiPluginController<T extends Object> extends ChangeNotifier {
  UiPluginController(this._slot, this.backend)
    : _registry = _UiRegistry.forHost(backend),
      _view = UiPluginView._(_slot, null, const []) {
    _registry.slots.add(this);
  }

  final ExternalPluginControl? backend;
  final UiPluginSlot _slot;
  final _UiRegistry _registry;
  UiPluginView _view;
  T? _plugin;
  Object? _actionError, _loadError;
  bool _disposed = false;

  UiPluginView get view => _view;
  List<PluginLibraryEntry> get entries => view.entries;
  T? get plugin => _plugin;
  bool get busy => _registry.pending > 0;
  Object? get error => _actionError ?? _loadError;
  bool get disposed => _disposed;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @protected
  Future<bool> serial(Future<void> Function() action) {
    if (_disposed) return Future.value(false);
    _registry.pending++;
    final result = _registry.tail.then((_) async {
      if (_disposed) return false;
      try {
        await action();
        _actionError = null;
        return true;
      } catch (error) {
        _actionError = identical(error, _loadError) ? null : error;
        return false;
      }
    });
    _registry.tail = result.then((_) {
      _registry.pending--;
      _registry.notify();
    });
    _registry.notify();
    return result;
  }

  @protected
  Future<T> describe(
    ExternalPluginControl api,
    PluginLibraryEntry entry,
    BigInt revision,
  );

  void _bind(PluginLibraryPage? page) {
    final old = _view;
    _view = UiPluginView._(_slot, page?.revision, page?.entries ?? const []);
    final active = _view._enabled;
    if (active == null ||
        !active.available ||
        old._enabled?.id != active.id ||
        old._digests[active.id] != _view._digests[active.id]) {
      _plugin = null;
    }
    _loadError = null;
  }

  Future<void> _describe(
    ExternalPluginControl api,
    List<VoidCallback> publications,
  ) async {
    try {
      final entry = _view._enabled;
      if (entry == null) {
        if (_view.hasEnabled) throw StateError('Multiple active plugins');
        return;
      }
      if (!entry.available) throw StateError('Plugin unavailable');
      if (_plugin != null) return;
      final value = await describe(api, entry, _view._revision!);
      publications.add(() {
        if (!_disposed) _plugin = value;
      });
    } catch (error) {
      // A bad descriptor cannot hide the registered package or prevent
      // recovery of this slot or independent use of another slot.
      _loadError = error;
    }
  }

  @protected
  Future<void> readPreferences();

  Future<void> restore() => restoreAll([this]);

  /// Load each preference store once and read one shared catalog on startup.
  static Future<void> restoreAll(
    Iterable<UiPluginController> controllers,
  ) async {
    final slots = controllers.toList();
    await Future.wait([for (final c in slots) c.serial(c.readPreferences)]);
    await refreshAll(slots);
  }

  static Future<void> refreshAll(
    Iterable<UiPluginController?> controllers,
  ) async {
    final seen = <_UiRegistry>{};
    await Future.wait([
      for (final c in controllers.nonNulls)
        if (!c.disposed && seen.add(c._registry)) c.refresh(),
    ]);
  }

  Future<void> _refreshCatalog() async {
    final api = backend;
    if (api == null) return;
    await _registry.refresh(api);
    if (_loadError != null) throw _loadError!;
  }

  Future<void> refresh() => serial(_refreshCatalog);

  Future<bool> activate(String id, {UiPluginView? displayed}) =>
      _change(displayed ?? view, activateId: id);

  Future<bool> deactivate({UiPluginView? displayed}) =>
      _change(displayed ?? view);

  @protected
  Future<bool> updateActivePreference(
    UiPluginView shown,
    Future<void> Function(String id) save,
  ) => serial(() async {
    final id = shown._enabled?.id;
    await _refreshCatalog();
    if (_disposed ||
        id == null ||
        plugin == null ||
        view._enabled?.id != id ||
        !shown._matches(view, id)) {
      throw const UiPluginSelectionChanged();
    }
    await save(id);
  });

  @protected
  Future<bool> applyPreset(
    UiPluginView? displayed,
    Future<void> Function() save,
  ) => _change(displayed ?? view, save: save);

  Future<bool> _change(
    UiPluginView shown, {
    String? activateId,
    Future<void> Function()? save,
  }) => serial(() async {
    final api = backend;
    final enable = activateId != null;
    if (api != null) {
      final id = activateId ?? shown._enabled?.id;
      try {
        // Only registry metadata is needed here. In particular, do not run
        // a broken provider before disabling or replacing its package.
        final page = await _registry.read(api);
        final current = UiPluginView._(_slot, page.revision, page.entries);
        if (_disposed || !shown._matches(current, id)) {
          throw const UiPluginSelectionChanged();
        }
        if (id != null) {
          final entry = current.entries.singleWhere((entry) => entry.id == id);
          if (enable &&
              (entry.enabled ||
                  !entry.available ||
                  !entry.declared.every(entry.approved.contains))) {
            throw StateError('Plugin unavailable or requires approval');
          }
          await api.configureExternal(
            entry,
            page.revision,
            entry.approved,
            enable,
          );
        }
      } catch (_) {
        // Refresh even after rejection. A second failure is recorded as a load
        // error but must not replace the reason the configuration was refused.
        try {
          await _refreshCatalog();
        } catch (_) {
          // The registry records each slot's load failure.
        }
        rethrow;
      }
      await _refreshCatalog();
      if (_disposed ||
          (enable
              ? view._enabled?.id != id ||
                    view._digests[id] != shown._digests[id]
              : view.hasEnabled)) {
        throw const UiPluginSelectionChanged();
      }
    } else if (enable) {
      throw StateError('Plugin backend unavailable');
    }
    if (save != null) await save();
  });

  @override
  void dispose() {
    _disposed = true;
    _registry.slots.remove(this);
    super.dispose();
  }
}
