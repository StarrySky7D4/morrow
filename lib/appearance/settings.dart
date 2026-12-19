import 'package:material_ui/material_ui.dart';

enum GlassMode { frosted, clear, liquid }

enum VisualStyle {
  flat,
  neumorphism,
  paper,
  clay,
  fluent,
  brutalist,
  industrial;

  bool get supportsDepth => this != flat;

  bool get experimental => this != flat && this != neumorphism;

  // Scale the existing radius preference rather than overwriting it. An
  // explicitly square theme stays square in every style.
  double get radiusScale => switch (this) {
    flat || neumorphism => 1,
    paper => .24,
    clay => 1.3,
    fluent => .55,
    brutalist => .18,
    industrial => .4,
  };
}

enum StudioTheme { white, custom, dark }

enum BackgroundMode { ambient, solid, texture, transparent }

@immutable
class ComponentMaterial {
  const ComponentMaterial({
    this.enabled = false,
    this.blur = 22,
    this.opacity = .76,
    this.color,
    this.mode,
    this.cornerRadius,
    this.styleDepth,
    this.followComponent,
  });
  final String? followComponent;
  final GlassMode? mode;
  final double? cornerRadius;
  final double? styleDepth;
  final bool enabled;
  final double blur, opacity;
  final Color? color;
  ComponentMaterial copyWith({
    bool? enabled,
    double? blur,
    double? opacity,
    Color? color,
    GlassMode? mode,
    double? cornerRadius,
    double? styleDepth,
    bool inheritDepth = false,
    String? followComponent,
    bool clearFollow = false,
    bool inheritColor = false,
    bool inheritMode = false,
    bool inheritRadius = false,
  }) => ComponentMaterial(
    enabled: enabled ?? this.enabled,
    blur: blur ?? this.blur,
    opacity: opacity ?? this.opacity,
    color: inheritColor ? null : color ?? this.color,
    mode: inheritMode ? null : mode ?? this.mode,
    cornerRadius: inheritRadius ? null : cornerRadius ?? this.cornerRadius,
    styleDepth: inheritDepth ? null : styleDepth ?? this.styleDepth,
    followComponent: clearFollow
        ? null
        : followComponent ?? this.followComponent,
  );
  Map<String, dynamic> toJson() => {
    'enabled': enabled,
    'blur': blur,
    'opacity': opacity,
    'color': color?.toARGB32(),
    if (mode != null) 'mode': mode!.name,
    if (cornerRadius != null) 'cornerRadius': cornerRadius,
    if (styleDepth != null) 'styleDepth': styleDepth,
    if (followComponent != null) 'followComponent': followComponent,
  };
  factory ComponentMaterial.fromJson(Map<String, dynamic> data) {
    final blur = (data['blur'] as num?)?.toDouble() ?? 22;
    final opacity = (data['opacity'] as num?)?.toDouble() ?? .76;
    final radius = (data['cornerRadius'] as num?)?.toDouble();
    final depth = (data['styleDepth'] as num?)?.toDouble();
    final modeName = data['mode'] as String?;
    final follow = data['followComponent'];
    if ((follow != null &&
            (follow is! String || follow.isEmpty || follow.length > 256)) ||
        (depth != null && (!depth.isFinite || depth < 0 || depth > 2)) ||
        (radius != null && (!radius.isFinite || radius < 0 || radius > 32)) ||
        (modeName != null &&
            !GlassMode.values.any((m) => m.name == modeName)) ||
        !blur.isFinite ||
        !opacity.isFinite ||
        blur < 0 ||
        blur > 40 ||
        opacity < 0 ||
        opacity > 1) {
      throw const FormatException('Invalid component material');
    }
    return ComponentMaterial(
      enabled: data['enabled'] as bool? ?? false,
      blur: blur,
      opacity: opacity,
      color: data['color'] == null ? null : Color(data['color'] as int),
      mode: modeName == null ? null : GlassMode.values.byName(modeName),
      cornerRadius: radius,
      styleDepth: depth,
      followComponent: follow as String?,
    );
  }
}

/// Independent material parameters; theme values remain authoritative by default.
@immutable
class SurfaceSettings {
  const SurfaceSettings({
    this.components = const {},
    this.visualStyle = VisualStyle.flat,
    this.styleDepth = 1,
    this.canvasBlur = 0,
    this.canvasOpacity = 0,
    this.canvasColor,
    this.componentCustom = false,
    this.componentBlur = 22,
    this.componentOpacity = .76,
    this.componentColor,
  });
  final Map<String, ComponentMaterial> components;
  final VisualStyle visualStyle;
  final double styleDepth;
  double depthFor(String? id) {
    final local = resolveComponent(id);
    return local?.enabled == true
        ? local!.styleDepth ?? styleDepth
        : styleDepth;
  }

  final double canvasBlur, canvasOpacity, componentBlur, componentOpacity;
  final Color? canvasColor, componentColor;
  final bool componentCustom;

  /// A missing target inherits the theme. Each hop is checked, so a cycle is
  /// never silently truncated.
  ComponentMaterial? resolveComponent(String? id) {
    if (id == null) return null;
    final visited = <String>{};
    var current = id;
    while (true) {
      if (!visited.add(current)) {
        throw const FormatException('Component material cycle');
      }
      final material = components[current];
      if (material == null) {
        return current == id ? null : const ComponentMaterial();
      }
      final target = material.followComponent;
      if (target == null) return material;
      current = target;
    }
  }

  SurfaceSettings copyWith({
    Map<String, ComponentMaterial>? components,
    VisualStyle? visualStyle,
    double? styleDepth,
    double? canvasBlur,
    double? canvasOpacity,
    Color? canvasColor,
    bool? componentCustom,
    double? componentBlur,
    double? componentOpacity,
    Color? componentColor,
  }) => SurfaceSettings(
    components: components ?? this.components,
    visualStyle: visualStyle ?? this.visualStyle,
    styleDepth: styleDepth ?? this.styleDepth,
    canvasBlur: canvasBlur ?? this.canvasBlur,
    canvasOpacity: canvasOpacity ?? this.canvasOpacity,
    canvasColor: canvasColor ?? this.canvasColor,
    componentCustom: componentCustom ?? this.componentCustom,
    componentBlur: componentBlur ?? this.componentBlur,
    componentOpacity: componentOpacity ?? this.componentOpacity,
    componentColor: componentColor ?? this.componentColor,
  );
  Map<String, dynamic> toJson() => {
    'visualStyle': visualStyle.name,
    'styleDepth': styleDepth,
    'componentMaterials': components.map(
      (key, value) => MapEntry(key, value.toJson()),
    ),
    'canvasBlur': canvasBlur,
    'canvasOpacity': canvasOpacity,
    'canvasColor': canvasColor?.toARGB32(),
    'componentCustom': componentCustom,
    'componentBlur': componentBlur,
    'componentOpacity': componentOpacity,
    'componentColor': componentColor?.toARGB32(),
  };
  factory SurfaceSettings.fromJson(Map<String, dynamic> data) {
    double value(String key, double fallback, double max) {
      final v = (data[key] as num?)?.toDouble() ?? fallback;
      if (!v.isFinite) throw const FormatException('Invalid material value');
      return v.clamp(0, max);
    }

    Color? color(String key) =>
        data[key] == null ? null : Color(data[key] as int).withValues(alpha: 1);
    final style = data['visualStyle'];
    if (style != null &&
        (style is! String ||
            !VisualStyle.values.any((value) => value.name == style))) {
      throw const FormatException('Invalid visual style');
    }
    final depth = (data['styleDepth'] as num?)?.toDouble() ?? 1;
    if (!depth.isFinite || depth < 0 || depth > 2) {
      throw const FormatException('Invalid style depth');
    }
    final settings = SurfaceSettings(
      styleDepth: depth,
      visualStyle: style == null
          ? VisualStyle.flat
          : VisualStyle.values.byName(style),
      components: (data['componentMaterials'] as Map<String, dynamic>? ?? {})
          .map(
            (key, value) => MapEntry(
              key,
              ComponentMaterial.fromJson(value as Map<String, dynamic>),
            ),
          ),
      canvasBlur: value('canvasBlur', 0, 40),
      canvasOpacity: value('canvasOpacity', 0, 1),
      canvasColor: color('canvasColor'),
      componentCustom: data['componentCustom'] as bool? ?? false,
      componentBlur: value('componentBlur', 22, 40),
      componentOpacity: value(
        'componentOpacity',
        (data['frostedOpacity'] as num?)?.toDouble() ?? .76,
        1,
      ),
      componentColor: color('componentColor'),
    );
    for (final id in settings.components.keys) {
      settings.resolveComponent(id);
    }
    return settings;
  }
}
