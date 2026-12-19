import 'package:material_ui/material_ui.dart';

import '../controls/neumorphic_surface.dart';
import '../liquid_glass.dart';
import '../surface_paint_boundary.dart';
import 'palette.dart';
import 'scope.dart';
import 'settings.dart';

// Style changes affect edges and depth only. Glass opacity, blur, tint and
// refraction remain independent, including component-specific overrides.
GlassMaterial _styleGlass(
  GlassMaterial inherited,
  Palette p, {
  required bool recessed,
}) {
  final style = p.visualStyle;
  if (style == VisualStyle.flat) return inherited;
  final depth = p.surfaces.styleDepth;
  BoxShadow shadow(Color color, Offset offset, double blur) => BoxShadow(
    color: color.withValues(alpha: color.a * depth.clamp(0, 1)),
    offset: offset * depth,
    blurRadius: blur,
    // A shifted filled shadow must not darken a transparent panel's interior.
    blurStyle: BlurStyle.outer,
  );
  final darkEdge = p.ink.withValues(alpha: p.dark ? .28 : .18);
  final lightEdge = Colors.white.withValues(alpha: p.dark ? .1 : .58);
  final shadows = switch (style) {
    VisualStyle.flat => <BoxShadow>[],
    VisualStyle.neumorphism => [
      shadow(
        Colors.white.withValues(alpha: p.dark ? .09 : .26),
        const Offset(-1.5, -1.5),
        5,
      ),
      shadow(
        (p.dark ? Colors.black : const Color(0xFF8A8299)).withValues(
          alpha: p.dark ? .24 : .12,
        ),
        const Offset(1.5, 1.5),
        5,
      ),
    ],
    VisualStyle.paper => [shadow(darkEdge, const Offset(0, 2), 1)],
    VisualStyle.clay => [
      shadow(
        lightEdge.withValues(alpha: p.dark ? .08 : .26),
        const Offset(-1, -1.5),
        3,
      ),
      shadow(
        Colors.black.withValues(alpha: p.dark ? .28 : .13),
        const Offset(1, 2),
        4,
      ),
    ],
    VisualStyle.fluent => [
      shadow(
        Colors.black.withValues(alpha: p.dark ? .22 : .07),
        const Offset(0, 1.5),
        4,
      ),
    ],
    VisualStyle.brutalist => [
      shadow(
        p.ink.withValues(alpha: p.dark ? .48 : .65),
        const Offset(2.5, 2.5),
        0,
      ),
    ],
    VisualStyle.industrial => [
      shadow(lightEdge, const Offset(0, -1), 0),
      shadow(darkEdge, const Offset(0, 2), 1),
    ],
  };
  final edge = switch (style) {
    VisualStyle.neumorphism => Colors.white.withValues(
      alpha: p.dark ? .13 : .58,
    ),
    VisualStyle.clay => lightEdge,
    VisualStyle.brutalist => p.ink.withValues(alpha: .65),
    VisualStyle.paper || VisualStyle.industrial => darkEdge,
    _ => p.glassEdge,
  };
  return GlassMaterial(
    blur: inherited.blur,
    liquid: inherited.liquid,
    decoration: inherited.decoration.copyWith(
      boxShadow: recessed ? const [] : shadows,
      border: Border.all(
        color: edge,
        width: style == VisualStyle.brutalist ? 1.8 : 1,
      ),
    ),
  );
}

class Glass extends StatelessWidget {
  const Glass({
    super.key,
    required this.p,
    required this.child,
    this.radius = 20,
    this.dialog = false,
    this.componentId,
    this.recessed = false,
    this.useBackdropGroup = true,
  });
  final Palette p;
  final Widget child;
  final double radius;
  final bool dialog;
  final String? componentId;
  final bool recessed;
  final bool useBackdropGroup;

  @override
  Widget build(BuildContext context) {
    final local = !p.overridesMaterials
        ? (p.surfaces.resolveComponent(componentId) ??
              (componentId != null
                  ? p.uiEffect?.componentOverrides[componentId]
                  : null))
        : null;
    final custom = local?.enabled ?? false;
    final inheritedTint = p.overridesMaterials
        ? p.surface
        : dialog && p.backdrop == BackgroundMode.solid
        ? p.solidColor
        : p.surface;
    final tint = custom && p.uiTheme == null
        ? local!.color ?? inheritedTint
        : inheritedTint;
    final baseMode = custom
        ? local!.mode ?? p.mode
        : (!p.overridesMaterials && p.uiEffect?.glassMode != null
              ? p.uiEffect!.glassMode!
              : p.mode);
    final mode = p.overridesMaterials ? GlassMode.frosted : baseMode;
    final clear = mode == GlassMode.clear;
    final liquid = mode == GlassMode.liquid && p.liquidRefractionEnabled;
    final borderRadius = p.componentBorderRadius(
      radius,
      componentId: componentId,
    );
    // Editors need a reading surface even when surrounding cards are clear.
    final highContrast = MediaQuery.highContrastOf(context);
    final readable = dialog || highContrast;
    final baseFrosted =
        !p.overridesMaterials && p.uiEffect?.surfaceOpacity != null
        ? p.uiEffect!.surfaceOpacity!.clamp(.2, 1.0).toDouble()
        : p.frostedOpacity.clamp(.2, 1.0).toDouble();
    final top = clear
        ? (readable ? .86 : (p.dark ? .12 : .10))
        : p.overridesMaterials
        ? .95
        : baseFrosted;
    final bottom = clear
        ? (readable ? .80 : .025)
        : p.overridesMaterials
        ? .95
        : baseFrosted;
    final shadowScale = p.shadowIntensity.clamp(0.0, 1.5);
    List<BoxShadow> scaleShadows(List<BoxShadow> items) {
      if (shadowScale <= 0.01 || items.isEmpty) return const <BoxShadow>[];
      if ((shadowScale - 1.0).abs() <= 0.001) return items;
      return [
        for (final s in items)
          BoxShadow(
            color: s.color.withValues(
              alpha: (s.color.a * shadowScale).clamp(0.0, 1.0),
            ),
            offset: s.offset,
            blurRadius: s.blurRadius,
            spreadRadius: s.spreadRadius,
            blurStyle: s.blurStyle,
          ),
      ];
    }

    final flatShadows = recessed
        ? const <BoxShadow>[]
        : scaleShadows(
            dialog
                ? [
                    BoxShadow(
                      color: (p.dark ? Colors.black : const Color(0xFF322848))
                          .withValues(alpha: p.dark ? .46 : .16),
                      blurRadius: 28,
                      offset: const Offset(0, 12),
                    ),
                    BoxShadow(
                      color: (p.dark ? Colors.black : const Color(0xFF322848))
                          .withValues(alpha: p.dark ? .24 : .06),
                      blurRadius: 8,
                      offset: const Offset(0, 3),
                    ),
                  ]
                : [
                    BoxShadow(
                      color: (p.dark ? Colors.black : const Color(0xFF4A3F63))
                          .withValues(
                            alpha: p.dark
                                ? (clear ? .24 : .32)
                                : (clear ? .075 : .105),
                          ),
                      blurRadius: clear ? 14 : 18,
                      offset: Offset(0, clear ? 5 : 7),
                    ),
                  ],
          );
    final inherited = liquid
        ? GlassMaterial.liquid(
            tint: tint,
            dark: p.dark,
            readable: readable,
            borderRadius: borderRadius,
            boxShadow: flatShadows,
          )
        : GlassMaterial(
            blur: clear ? 1 : 22,
            liquid: 0,
            decoration: BoxDecoration(
              borderRadius: borderRadius,
              boxShadow: flatShadows,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  tint.withValues(alpha: top),
                  tint.withValues(alpha: (top + bottom) / 2),
                  tint.withValues(alpha: bottom),
                ],
              ),
              border: Border.all(color: p.glassEdge, width: 1),
            ),
          );
    final effectDepth = !p.overridesMaterials && p.uiEffect?.styleDepth != null
        ? p.uiEffect!.styleDepth!
        : p.surfaces.styleDepth;
    final styledPalette = p.withSurfaces(
      p.surfaces.copyWith(
        visualStyle: p.visualStyle,
        styleDepth: p.overridesMaterials
            ? p.surfaces.styleDepth
            : (local?.enabled == true
                  ? (local!.styleDepth ?? effectDepth)
                  : effectDepth),
      ),
    );
    final styledRaw = _styleGlass(inherited, styledPalette, recessed: recessed);
    final styled = (shadowScale - 1.0).abs() <= 0.001
        ? styledRaw
        : GlassMaterial(
            blur: styledRaw.blur,
            liquid: styledRaw.liquid,
            decoration: styledRaw.decoration.copyWith(
              boxShadow: scaleShadows(
                styledRaw.decoration.boxShadow ?? const <BoxShadow>[],
              ),
            ),
          );
    final rawBlur = custom ? local!.blur : styled.blur;
    final effectiveBlur = !p.backdropBlurEnabled
        ? 0.0
        : (p.uiEffect == null
              ? rawBlur
              : (rawBlur * p.blurScale).clamp(0.0, p.maxBlurSigma).toDouble());
    final effectiveOpacity = custom
        ? (readable ? local!.opacity.clamp(.8, 1.0) : local!.opacity)
        : top;
    final target = custom
        ? GlassMaterial(
            blur: effectiveBlur,
            liquid: styled.liquid,
            decoration: styled.decoration.copyWith(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  tint.withValues(alpha: effectiveOpacity),
                  tint.withValues(alpha: effectiveOpacity),
                ],
              ),
            ),
          )
        : GlassMaterial(
            blur: effectiveBlur,
            liquid: styled.liquid,
            decoration: styled.decoration,
          );
    final opaqueSkip =
        p.ecoMode && !liquid && !clear && effectiveOpacity >= 0.94;
    final backdropEnabled =
        p.backdropBlurEnabled &&
        !opaqueSkip &&
        (dialog ||
            !useBackdropGroup ||
            p.backdrop != BackgroundMode.transparent);
    final useGroup = useBackdropGroup && !dialog;

    return TweenAnimationBuilder<GlassMaterial>(
      tween: GlassMaterialTween(end: target),
      duration: motionDuration(context, 280),
      curve: Curves.easeOutCubic,
      child: child,
      builder: (context, material, surfaceBody) {
        final effectiveRadius =
            material.decoration.borderRadius! as BorderRadius;
        final glassSurface = LiquidGlassSurface(
          material: material,
          tint: tint,
          dark: p.dark,
          readable: dialog,
          borderRadius: effectiveRadius,
          useBackdropGroup: useGroup,
          backdropEnabled: backdropEnabled,
          blurScale: p.blurScale,
          maxBlurSigma: p.maxBlurSigma,
          child: surfaceBody!,
        );
        final surfaceChild = (recessed || highContrast)
            ? NeumorphicSurface(
                palette: styledPalette,
                depth: recessed ? -1 : 0,
                borderRadius: effectiveRadius,
                child: glassSurface,
              )
            : glassSurface;
        return dialog
            ? surfaceChild
            : SurfacePaintBoundary(outset: 24, child: surfaceChild);
      },
    );
  }
}
