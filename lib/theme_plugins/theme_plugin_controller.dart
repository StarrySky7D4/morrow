import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:crypto/crypto.dart';
import 'package:material_ui/material_ui.dart';
import 'package:image/image.dart' as encoded_image;
import 'package:shared_preferences/shared_preferences.dart';

import '../plugins/plugin_library.dart';
import '../ui_plugins/ui_plugin_controller.dart';
import 'ui_theme_tokens.dart';

const themeDescriptionHandler = 'theme.describe';

class UiThemePlugin {
  UiThemePlugin._(
    this.id,
    this.names,
    this.descriptions,
    this.captions,
    this.light,
    this.dark,
    this.artworkSpec,
  );
  final String id;
  final Map<String, String> names, descriptions, captions;
  final UiThemeTokens light, dark;
  final Map<String, dynamic>? artworkSpec;
  Uint8List? artwork;
  String name(Locale locale) => names[locale.languageCode] ?? names['en']!;
  String caption(Locale locale) =>
      captions[locale.languageCode] ?? captions['en']!;
  String description(Locale locale) =>
      descriptions[locale.languageCode] ?? descriptions['en']!;
  factory UiThemePlugin.parse(String source, {required String expectedId}) {
    if (utf8.encode(source).length > 16384) {
      throw const FormatException('Theme description budget');
    }
    final data = jsonDecode(source) as Map<String, dynamic>;
    if (data['schemaVersion'] != 1 || data['id'] != expectedId) {
      throw const FormatException('Unsupported UI theme plugin');
    }
    Map<String, String> labels(String key) {
      final value = Map<String, String>.from(data[key] as Map);
      if (value['en']?.isNotEmpty != true ||
          value['zh']?.isNotEmpty != true ||
          value.values.any((s) => s.length > 256)) {
        throw const FormatException('Invalid theme labels');
      }
      return Map.unmodifiable(value);
    }

    final artwork = data['artwork'] as Map<String, dynamic>?;
    if (artwork != null &&
        (artwork['bytes'] is! int ||
            (artwork['bytes'] as int) < 1 ||
            (artwork['bytes'] as int) > 1024 * 1024 ||
            artwork['sha256'] is! String ||
            !RegExp(r'^[a-f0-9]{64}$').hasMatch(artwork['sha256']) ||
            artwork['width'] is! int ||
            artwork['height'] is! int ||
            (artwork['width'] as int) < 1 ||
            (artwork['width'] as int) > 2048 ||
            (artwork['height'] as int) < 1 ||
            (artwork['height'] as int) > 2048)) {
      throw const FormatException('Invalid artwork budget');
    }
    return UiThemePlugin._(
      expectedId,
      labels('name'),
      labels('description'),
      labels('caption'),
      UiThemeTokens.fromJson(data['light'] as Map<String, dynamic>),
      UiThemeTokens.fromJson(data['dark'] as Map<String, dynamic>),
      artwork,
    );
  }
}

abstract interface class ThemePluginStore {
  Future<String?> read();
  Future<void> write(String value);
}

/// Only presentation overrides live here. Install/enable state belongs to the plugin registry.
class LocalThemePluginStore implements ThemePluginStore {
  static const key = 'morrow.ui-theme-options.v2';
  @override
  Future<String?> read() async =>
      (await SharedPreferences.getInstance()).getString(key);
  @override
  Future<void> write(String value) async {
    if (!await (await SharedPreferences.getInstance()).setString(key, value)) {
      throw StateError('UI theme options could not be saved');
    }
  }
}

class MemoryThemePluginStore implements ThemePluginStore {
  String? value;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String value) async => this.value = value;
}

/// Executes bounded pure theme providers through the existing plugin manager.
/// Never grants content/IO privileges, imports a bundled fallback or restores an
/// enabled state from preferences. Registry changes invalidate cached presentation.
class ThemePluginController extends UiPluginController<UiThemePlugin> {
  ThemePluginController({required this.store, ExternalPluginControl? backend})
    : super(UiPluginSlot.theme, backend);

  final ThemePluginStore store;
  Map<String, bool> _overrides = {};
  bool get active => plugin != null;
  bool get fullOverride => active && _overrides[plugin!.id] == true;
  UiThemeTokens? tokens(bool dark) => dark ? plugin?.dark : plugin?.light;

  @override
  Future<void> readPreferences() async {
    try {
      final saved = await store.read();
      if (saved != null) {
        _overrides = Map<String, bool>.from(jsonDecode(saved) as Map);
      }
    } catch (_) {
      _overrides = {};
    }
  }

  @override
  Future<UiThemePlugin> describe(
    ExternalPluginControl api,
    PluginLibraryEntry entry,
    BigInt revision,
  ) async {
    final describe = entry.handlers.singleWhere(
      (h) => h.name == themeDescriptionHandler,
    );
    final raw = await api.transformExternal(
      entry,
      revision,
      describe,
      Uint8List(0),
    );
    final theme = UiThemePlugin.parse(utf8.decode(raw), expectedId: entry.id);
    final spec = theme.artworkSpec;
    if (spec != null) {
      final handler = entry.handlers.singleWhere(
        (h) =>
            h.name == 'theme.artwork' &&
            h.inputType == 'morrow.ui.theme.chunk.v1' &&
            h.outputType == 'bytes',
      );
      final bytes = BytesBuilder(copy: false);
      final length = spec['bytes'] as int;
      for (var offset = 0; offset < length; offset += 32768) {
        if (disposed) throw StateError('Disposed theme');
        final input = ByteData(4)..setUint32(0, offset, Endian.little);
        final chunk = await api.transformExternal(
          entry,
          revision,
          handler,
          input.buffer.asUint8List(),
        );
        if (chunk.length != (length - offset).clamp(0, 32768)) {
          throw const FormatException('Invalid artwork chunk');
        }
        bytes.add(chunk);
      }
      final image = bytes.takeBytes();
      if (sha256.convert(image).toString() != spec['sha256']) {
        throw const FormatException('Artwork integrity mismatch');
      }
      // Check encoded dimensions before allocating pixels. ImageDescriptor's
      // encoded width/height getters are unavailable on Flutter Web.
      final info = encoded_image.findDecoderForData(image)?.startDecode(image);
      if (info == null ||
          info.width != spec['width'] ||
          info.height != spec['height']) {
        throw const FormatException('Artwork dimensions mismatch');
      }
      final codec = await ui.instantiateImageCodec(image);
      try {
        final frame = await codec.getNextFrame();
        try {
          if (frame.image.width != spec['width'] ||
              frame.image.height != spec['height']) {
            throw const FormatException('Artwork dimensions mismatch');
          }
        } finally {
          frame.image.dispose();
        }
      } finally {
        codec.dispose();
      }
      theme.artwork = image;
    }
    return theme;
  }

  Future<bool> setFullOverride(bool value, {UiPluginView? displayed}) =>
      updateActivePreference(displayed ?? view, (id) async {
        final next = {..._overrides, id: value};
        await store.write(jsonEncode(next));
        _overrides = next;
      });
}

class ThemePluginScope extends InheritedNotifier<ThemePluginController> {
  const ThemePluginScope({
    super.key,
    required ThemePluginController controller,
    required super.child,
  }) : super(notifier: controller);
  static ThemePluginController? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ThemePluginScope>()?.notifier;
}
