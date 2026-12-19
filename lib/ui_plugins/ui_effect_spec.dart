import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../appearance/settings.dart';

const effectDescriptionHandler = 'effect.describe';
const effectRequestType = 'morrow.ui.effect.request.v1';
const effectOutputType = 'morrow.ui.effect.v1';
const maxEffectSpecBytes = 16384;

enum UiPerformanceTier { high, balanced, eco }

/// Declarative, zero-privilege visual effects and resource tier specification
/// (`morrow.ui.effect.v1`). Controls blur, refraction, shadows, motion scaling,
/// ambient painters and per-component overrides without executable shaders.
@immutable
class UiEffectSpec {
  const UiEffectSpec({
    required this.id,
    required this.names,
    required this.descriptions,
    this.performanceTier = UiPerformanceTier.balanced,
    this.glassMode,
    this.visualStyle,
    this.styleDepth,
    this.blurScale = 1.0,
    this.maxBlurSigma = 10.0,
    this.surfaceOpacity,
    this.shadowIntensity = 1.0,
    this.enableBackdropBlur = true,
    this.enableLiquidRefraction = true,
    this.enableAmbientGrain = true,
    this.enableAmbientGlow = true,
    this.enableHeroOrb = true,
    this.enableHoverLift = true,
    this.motionScale = 1.0,
    this.componentOverrides = const {},
  });

  final String id;
  final Map<String, String> names, descriptions;
  final UiPerformanceTier performanceTier;
  final GlassMode? glassMode;
  final VisualStyle? visualStyle;
  final double? styleDepth;
  final double blurScale;
  final double maxBlurSigma;
  final double? surfaceOpacity;
  final double shadowIntensity;
  final bool enableBackdropBlur;
  final bool enableLiquidRefraction;
  final bool enableAmbientGrain;
  final bool enableAmbientGlow;
  final bool enableHeroOrb;
  final bool enableHoverLift;
  final double motionScale;
  final Map<String, ComponentMaterial> componentOverrides;

  String name(Locale locale) => names[locale.languageCode] ?? names['en']!;

  String description(Locale locale) =>
      descriptions[locale.languageCode] ?? descriptions['en']!;

  static UiEffectSpec get defaultPreset => builtinPresets.first;

  static const List<UiEffectSpec> builtinPresets = [
    UiEffectSpec(
      id: 'builtin.balanced',
      names: {'zh': '均衡光学', 'en': 'Balanced Optics'},
      descriptions: {
        'zh': '默认视觉效果：保留适度玻璃模糊、液态高光与流畅过渡。',
        'en':
            'Default balance of glass blur, liquid rim and smooth transitions.',
      },
    ),
    UiEffectSpec(
      id: 'builtin.eco',
      names: {'zh': '节能低耗', 'en': 'Eco Low-Overhead'},
      descriptions: {
        'zh': '关闭实时背景模糊、折射、纹理噪点与悬浮抬升，大幅降低 GPU/内存占用。',
        'en': 'Disables backdrop blur, refraction, grain and lift to cut GPU/RAM load.',
      },
      performanceTier: UiPerformanceTier.eco,
      blurScale: 0,
      maxBlurSigma: 0,
      shadowIntensity: 0.45,
      enableBackdropBlur: false,
      enableLiquidRefraction: false,
      enableAmbientGrain: false,
      enableAmbientGlow: false,
      enableHeroOrb: false,
      enableHoverLift: false,
      motionScale: 0.5,
    ),
    UiEffectSpec(
      id: 'builtin.crystalline',
      names: {'zh': '通透晶玻', 'en': 'Crystalline Glass'},
      descriptions: {
        'zh': '强化通透折射与高采样模糊半径，适合高配桌面显卡。',
        'en': 'Higher blur radius and liquid refraction for high-performance GPUs.',
      },
      performanceTier: UiPerformanceTier.high,
      blurScale: 1.15,
      maxBlurSigma: 14,
      shadowIntensity: 0.85,
    ),
    UiEffectSpec(
      id: 'builtin.tactile',
      names: {'zh': '轻拟物雕琢', 'en': 'Tactile Studio'},
      descriptions: {
        'zh': '增强阴影轮廓并适度收敛模糊开销，突出卡片层次。',
        'en':
            'Crisp fluent edges and moderate blur with stronger depth shadows.',
      },
      visualStyle: VisualStyle.fluent,
      styleDepth: 1.15,
      blurScale: 0.75,
      maxBlurSigma: 8,
      shadowIntensity: 1.2,
      enableLiquidRefraction: false,
    ),
  ];

  static UiEffectSpec? byId(String id) {
    for (final preset in builtinPresets) {
      if (preset.id == id) return preset;
    }
    return null;
  }

  UiEffectSpec withEcoCaps() => UiEffectSpec(
    id: id,
    names: names,
    descriptions: descriptions,
    performanceTier: UiPerformanceTier.eco,
    glassMode: glassMode,
    visualStyle: visualStyle,
    styleDepth: styleDepth,
    blurScale: 0,
    maxBlurSigma: 0,
    surfaceOpacity: surfaceOpacity,
    shadowIntensity: shadowIntensity.clamp(0.0, 0.55),
    enableBackdropBlur: false,
    enableLiquidRefraction: false,
    enableAmbientGrain: false,
    enableAmbientGlow: false,
    enableHeroOrb: false,
    enableHoverLift: false,
    motionScale: motionScale < 0.5 ? motionScale : 0.5,
    componentOverrides: componentOverrides,
  );

  Map<String, dynamic> toJson() => {
    'schemaVersion': 1,
    'id': id,
    'name': names,
    'description': descriptions,
    'performanceTier': performanceTier.name,
    if (glassMode != null) 'glassMode': glassMode!.name,
    if (visualStyle != null) 'visualStyle': visualStyle!.name,
    if (styleDepth != null) 'styleDepth': styleDepth,
    'blurScale': blurScale,
    'maxBlurSigma': maxBlurSigma,
    if (surfaceOpacity != null) 'surfaceOpacity': surfaceOpacity,
    'shadowIntensity': shadowIntensity,
    'enableBackdropBlur': enableBackdropBlur,
    'enableLiquidRefraction': enableLiquidRefraction,
    'enableAmbientGrain': enableAmbientGrain,
    'enableAmbientGlow': enableAmbientGlow,
    'enableHeroOrb': enableHeroOrb,
    'enableHoverLift': enableHoverLift,
    'motionScale': motionScale,
    if (componentOverrides.isNotEmpty)
      'componentOverrides': componentOverrides.map(
        (key, value) => MapEntry(key, value.toJson()),
      ),
  };

  factory UiEffectSpec.parse(String source, {String? expectedId}) {
    if (utf8.encode(source).length > maxEffectSpecBytes) {
      throw const FormatException('Effect description budget');
    }
    final data = jsonDecode(source);
    if (data is! Map<String, dynamic> || data['schemaVersion'] != 1) {
      throw const FormatException('Unsupported UI effect plugin');
    }
    final rawId = data['id'];
    if (rawId is! String || rawId.isEmpty || rawId.length > 256) {
      throw const FormatException('Invalid effect id');
    }
    if (expectedId != null && rawId != expectedId) {
      throw const FormatException('Effect id mismatch');
    }

    Map<String, String> labels(String key) {
      final raw = data[key];
      if (raw is! Map) throw FormatException('Invalid effect $key');
      final value = Map<String, String>.from(raw);
      if (value['en']?.isNotEmpty != true ||
          value['zh']?.isNotEmpty != true ||
          value.values.any((s) => s.length > 256)) {
        throw FormatException('Invalid effect $key');
      }
      return Map.unmodifiable(value);
    }

    T? optEnum<T extends Enum>(String key, List<T> values) {
      final raw = data[key];
      if (raw == null) return null;
      if (raw is! String) throw FormatException('Invalid effect $key');
      for (final item in values) {
        if (item.name == raw) return item;
      }
      throw FormatException('Invalid effect $key');
    }

    double? optDouble(String key, double min, double max) {
      final raw = data[key];
      if (raw == null) return null;
      if (raw is! num || !raw.isFinite) {
        throw FormatException('Invalid effect $key');
      }
      final v = raw.toDouble();
      if (v < min || v > max) {
        throw FormatException('Effect $key out of range');
      }
      return v;
    }

    double doubleField(String key, double fallback, double min, double max) =>
        optDouble(key, min, max) ?? fallback;

    bool boolField(String key, bool fallback) {
      final raw = data[key];
      if (raw == null) return fallback;
      if (raw is! bool) throw FormatException('Invalid effect $key');
      return raw;
    }

    final overrides = <String, ComponentMaterial>{};
    final rawOverrides = data['componentOverrides'];
    if (rawOverrides != null) {
      if (rawOverrides is! Map || rawOverrides.length > 32) {
        throw const FormatException('Invalid componentOverrides');
      }
      for (final entry in rawOverrides.entries) {
        final key = entry.key;
        final val = entry.value;
        if (key is! String ||
            key.isEmpty ||
            key.length > 256 ||
            val is! Map<String, dynamic>) {
          throw const FormatException('Invalid component override entry');
        }
        overrides[key] = ComponentMaterial.fromJson(val);
      }
      final check = SurfaceSettings(components: overrides);
      for (final id in overrides.keys) {
        check.resolveComponent(id);
      }
    }

    return UiEffectSpec(
      id: rawId,
      names: labels('name'),
      descriptions: labels('description'),
      performanceTier:
          optEnum('performanceTier', UiPerformanceTier.values) ??
          UiPerformanceTier.balanced,
      glassMode: optEnum('glassMode', GlassMode.values),
      visualStyle: optEnum('visualStyle', VisualStyle.values),
      styleDepth: optDouble('styleDepth', 0, 2),
      blurScale: doubleField('blurScale', 1.0, 0, 1.5),
      maxBlurSigma: doubleField('maxBlurSigma', 10.0, 0, 24),
      surfaceOpacity: optDouble('surfaceOpacity', 0.15, 1.0),
      shadowIntensity: doubleField('shadowIntensity', 1.0, 0, 1.5),
      enableBackdropBlur: boolField('enableBackdropBlur', true),
      enableLiquidRefraction: boolField('enableLiquidRefraction', true),
      enableAmbientGrain: boolField('enableAmbientGrain', true),
      enableAmbientGlow: boolField('enableAmbientGlow', true),
      enableHeroOrb: boolField('enableHeroOrb', true),
      enableHoverLift: boolField('enableHoverLift', true),
      motionScale: doubleField('motionScale', 1.0, 0, 1.5),
      componentOverrides: Map.unmodifiable(overrides),
    );
  }
}
