import 'package:material_ui/material_ui.dart';

import '../media/texture_source.dart';
import '../theme_plugins/ui_theme_tokens.dart';
import '../ui_plugins/ui_effect_spec.dart';
import 'settings.dart';

class Palette {
  const Palette(
    this.theme,
    this.mode, [
    this.backdrop = BackgroundMode.ambient,
    this.solidTint = 0,
    this.frostedOpacity = .76,
    this.customColor,
    this.texture,
    this.mediaPlaying = true,
    this.cornerRadius = 20,
    this.grayscale = 0,
    this.themeLightness,
    this.windowRadius = 20,
    this.liquidCanvas = false,
    this.themeColor,
    this.surfaces = const SurfaceSettings(),
    this.uiTheme,
    this.themeFullOverride = false,
    this.uiEffect,
  ]);
  final UiThemeTokens? uiTheme;
  final bool themeFullOverride;
  final UiEffectSpec? uiEffect;
  bool get overridesMaterials => uiTheme != null && themeFullOverride;
  bool get ecoMode => uiEffect?.performanceTier == UiPerformanceTier.eco;
  bool get backdropBlurEnabled => uiEffect?.enableBackdropBlur ?? true;
  bool get liquidRefractionEnabled => uiEffect?.enableLiquidRefraction ?? true;
  bool get hoverLiftEnabled => uiEffect?.enableHoverLift ?? true;
  double get motionScale => uiEffect?.motionScale ?? 1.0;
  double get blurScale => uiEffect?.blurScale ?? 1.0;
  double get maxBlurSigma => uiEffect?.maxBlurSigma ?? 10.0;
  double get shadowIntensity => uiEffect?.shadowIntensity ?? 1.0;
  VisualStyle get visualStyle =>
      (!overridesMaterials &&
          surfaces.visualStyle == VisualStyle.flat &&
          uiEffect?.visualStyle != null)
      ? uiEffect!.visualStyle!
      : surfaces.visualStyle;
  final SurfaceSettings surfaces;
  Palette withSurfaces(SurfaceSettings value) => Palette(
    theme,
    mode,
    backdrop,
    solidTint,
    frostedOpacity,
    customColor,
    texture,
    mediaPlaying,
    cornerRadius,
    grayscale,
    themeLightness,
    windowRadius,
    liquidCanvas,
    themeColor,
    value,
    uiTheme,
    themeFullOverride,
    uiEffect,
  );

  final StudioTheme theme;
  final GlassMode mode;
  final BackgroundMode backdrop;
  final int solidTint;
  final double frostedOpacity;
  final Color? customColor;
  final Color? themeColor;
  final TextureSource? texture;
  final bool mediaPlaying;
  final bool liquidCanvas;
  final double cornerRadius, grayscale, windowRadius;
  final double? themeLightness;
  BorderRadius borderRadius(double base) => BorderRadius.circular(
    base *
        (overridesMaterials ? uiTheme!.radius : cornerRadius.clamp(0, 32)) /
        20 *
        visualStyle.radiusScale,
  );
  BorderRadius componentBorderRadius(double base, {String? componentId}) {
    if (!overridesMaterials && componentId != null) {
      final local = surfaces.resolveComponent(componentId);
      if (local?.enabled == true && local!.cornerRadius != null) {
        return BorderRadius.circular(
          base * local.cornerRadius!.clamp(0, 32) / 20,
        );
      }
    }
    return borderRadius(base);
  }

  Color tone(Color color) {
    final gray = .2126 * color.r + .7152 * color.g + .0722 * color.b;
    return Color.lerp(
      color,
      Color.from(alpha: color.a, red: gray, green: gray, blue: gray),
      isCustom ? grayscale.clamp(0, 1) : 0,
    )!;
  }

  bool get isCustom => theme == StudioTheme.custom;
  double get lightness => switch (theme) {
    StudioTheme.white => .975,
    StudioTheme.custom => themeLightness ?? .885,
    StudioTheme.dark => .095,
  };
  bool get dark => isCustom ? lightness < .46 : theme == StudioTheme.dark;
  bool get clear => !overridesMaterials && mode == GlassMode.clear;
  bool get liquid => !overridesMaterials && mode == GlassMode.liquid;
  Color themeTint(Color color, [double amount = .08]) => uiTheme != null
      ? Color.lerp(color, uiTheme!.accent, amount)!
      : tone(
          themeColor == null
              ? color
              : Color.lerp(color, themeColor!.withValues(alpha: 1), amount)!,
        );
  Color componentColor(Color original) => uiTheme != null
      ? uiTheme!.secondary
      : themeColor == null
      ? tone(original)
      : accent;
  static double _contrast(Color a, Color b) {
    final x = a.computeLuminance(), y = b.computeLuminance();
    return ((x > y ? x : y) + .05) / ((x > y ? y : x) + .05);
  }

  Color get onAccent =>
      _contrast(accent, Colors.white) >= _contrast(accent, Colors.black)
      ? Colors.white
      : Colors.black;
  Color get ink =>
      uiTheme?.ink ??
      (isCustom
          ? themeTint(dark ? Colors.white : Colors.black)
          : themeTint(
              dark ? const Color(0xFFF0EDF8) : const Color(0xFF302D43),
            ));
  Color get muted =>
      uiTheme?.muted ??
      (isCustom
          ? Color.lerp(ink, background, .12)!
          : themeTint(
              dark ? const Color(0xFFB4AEC5) : const Color(0xFF777184),
            ));
  Color get accent {
    if (uiTheme != null) return uiTheme!.accent;
    if (themeColor == null) {
      return tone(dark ? const Color(0xFFC0AFFA) : const Color(0xFF7662BA));
    }
    final selected = tone(themeColor!.withValues(alpha: 1));
    final base = background;
    if (_contrast(selected, base) >= 4.5) return selected;
    final target = _contrast(Colors.white, base) > _contrast(Colors.black, base)
        ? Colors.white
        : Colors.black;
    var low = 0.0, high = 1.0;
    for (var i = 0; i < 12; i++) {
      final mid = (low + high) / 2;
      if (_contrast(Color.lerp(selected, target, mid)!, base) >= 4.5) {
        high = mid;
      } else {
        low = mid;
      }
    }
    return Color.lerp(selected, target, high)!;
  }

  Color get background =>
      uiTheme?.background ??
      (isCustom
          ? themeTint(
              Color.from(
                alpha: 1,
                red: lightness,
                green: lightness,
                blue: lightness,
              ),
              .04,
            )
          : themeTint(switch (theme) {
              StudioTheme.white => const Color(0xFFF9F8FC),
              StudioTheme.custom => const Color(0xFFE1E3E9),
              StudioTheme.dark => const Color(0xFF181720),
            }));
  Color get surface =>
      uiTheme?.surface ??
      (isCustom
          ? themeTint(
              Color.lerp(
                background,
                dark ? Colors.white : Colors.black,
                dark ? .065 : .015,
              )!,
            )
          : themeTint(dark ? const Color(0xFF292634) : Colors.white));
  Color get solidColor =>
      (overridesMaterials ? uiTheme?.background : null) ??
      customColor ??
      (solidTint == 0
          ? background
          : (dark
                ? const [
                    Color(0xFF181720),
                    Color(0xFF282437),
                    Color(0xFF20322D),
                    Color(0xFF342923),
                  ]
                : const [
                    Color(0xFFF9F8FC),
                    Color(0xFFE5DEF0),
                    Color(0xFFDDE9E2),
                    Color(0xFFF0E3D8),
                  ])[solidTint]);
  Color get line => uiTheme?.line ?? ink.withValues(alpha: dark ? .13 : .075);
  Color get glassEdge =>
      uiTheme?.line ??
      (clear
          ? Color.lerp(
              surface,
              Colors.white,
              .75,
            )!.withValues(alpha: dark ? .28 : .50)
          : Color.lerp(
              backdrop == BackgroundMode.solid ? solidColor : surface,
              ink,
              .18,
            )!.withValues(alpha: .32 * frostedOpacity.clamp(.2, 1)));

  Color get captionColor =>
      (overridesMaterials ? uiTheme?.surface : null) ??
      (backdrop == BackgroundMode.transparent ||
              backdrop == BackgroundMode.texture
          ? Colors.transparent
          : (backdrop == BackgroundMode.solid ? solidColor : surface)
                .withValues(alpha: clear ? .06 : frostedOpacity.clamp(.2, 1)));
}
