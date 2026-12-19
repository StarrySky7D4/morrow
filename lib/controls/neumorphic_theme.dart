import 'package:material_ui/material_ui.dart';

import '../appearance/palette.dart';
import '../appearance/settings.dart';
import '../style_input_border.dart';
import '../styled_checkbox.dart';
import 'neumorphic_surface.dart';

part 'neumorphic_slider.dart';

class NeumorphicInputBorder extends StyledInputBorder {
  const NeumorphicInputBorder({
    required this.surface,
    required this.dark,
    this.darkMix,
    this.styleDepth = 1,
    super.borderRadius,
    super.borderSide,
    super.gapPadding,
  });

  final Color surface;
  final bool dark;
  final double? darkMix;
  final double styleDepth;
  double get darkness => darkMix ?? (dark ? 1 : 0);

  @override
  InputRelief get relief =>
      InputRelief(neumorphic: 1, darkness: darkness, depth: styleDepth);

  @override
  NeumorphicInputBorder copyWith({
    BorderSide? borderSide,
    BorderRadius? borderRadius,
    double? gapPadding,
  }) => NeumorphicInputBorder(
    surface: surface,
    dark: dark,
    darkMix: darkMix,
    styleDepth: styleDepth,
    borderSide: borderSide ?? this.borderSide,
    borderRadius: borderRadius ?? this.borderRadius,
    gapPadding: gapPadding ?? this.gapPadding,
  );

  @override
  NeumorphicInputBorder scale(double t) => NeumorphicInputBorder(
    surface: surface,
    dark: dark,
    darkMix: darkMix,
    styleDepth: styleDepth,
    borderSide: borderSide.scale(t),
    borderRadius: borderRadius * t,
    gapPadding: gapPadding * t,
  );

  @override
  ShapeBorder? lerpFrom(ShapeBorder? a, double t) {
    if (a is NeumorphicInputBorder) {
      return NeumorphicInputBorder(
        surface: Color.lerp(a.surface, surface, t)!,
        dark: t < .5 ? a.dark : dark,
        darkMix: a.darkness + (darkness - a.darkness) * t,
        styleDepth: a.styleDepth + (styleDepth - a.styleDepth) * t,
        borderSide: BorderSide.lerp(a.borderSide, borderSide, t),
        borderRadius: BorderRadius.lerp(a.borderRadius, borderRadius, t)!,
        gapPadding: a.gapPadding + (gapPadding - a.gapPadding) * t,
      );
    }
    return super.lerpFrom(a, t);
  }

  @override
  ShapeBorder? lerpTo(ShapeBorder? b, double t) {
    if (b is NeumorphicInputBorder) return b.lerpFrom(this, t);
    return super.lerpTo(b, t);
  }

  @override
  bool operator ==(Object other) =>
      other is NeumorphicInputBorder &&
      super == other &&
      surface == other.surface &&
      darkness == other.darkness;

  @override
  int get hashCode => Object.hash(super.hashCode, surface, darkness);
}

/// Changes only visual theme fields. State, callbacks, padding, text and
/// accessibility behavior remain owned by each standard Material control.
ThemeData applyNeumorphicControls(ThemeData base, Palette palette) {
  if (palette.visualStyle != VisualStyle.neumorphism) return base;

  ButtonStyle buttonStyle(
    ButtonStyle? original,
    double radius, {
    bool filled = false,
  }) {
    return (original ?? const ButtonStyle()).copyWith(
      elevation: const WidgetStatePropertyAll(0),
      shadowColor: const WidgetStatePropertyAll(Colors.transparent),
      shape: WidgetStatePropertyAll(
        RoundedRectangleBorder(borderRadius: palette.borderRadius(radius)),
      ),
      backgroundBuilder: (context, states, child) => NeumorphicSurface(
        palette: palette,
        depth:
            states.contains(WidgetState.pressed) ||
                states.contains(WidgetState.selected)
            ? -1
            : 1,
        borderRadius: palette.borderRadius(radius),
        enabled: !states.contains(WidgetState.disabled),
        focused: states.contains(WidgetState.focused),
        color: filled ? palette.accent : palette.surface,
        child: child ?? const SizedBox.shrink(),
      ),
    );
  }

  final input = base.inputDecorationTheme;
  NeumorphicInputBorder border(Color line, double width) =>
      NeumorphicInputBorder(
        surface: palette.surface,
        dark: palette.dark,
        styleDepth: palette.surfaces.styleDepth,
        borderRadius: palette.borderRadius(13),
        borderSide: BorderSide(color: line, width: width),
      );

  return base.copyWith(
    filledButtonTheme: FilledButtonThemeData(
      style: buttonStyle(base.filledButtonTheme.style, 12, filled: true),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: buttonStyle(base.outlinedButtonTheme.style, 12),
    ),
    textButtonTheme: TextButtonThemeData(
      style: buttonStyle(base.textButtonTheme.style, 10),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: buttonStyle(base.iconButtonTheme.style, 12),
    ),
    inputDecorationTheme: input.copyWith(
      enabledBorder: border(palette.line, 1),
      focusedBorder: border(palette.accent, 1.5),
      errorBorder: border(base.colorScheme.error, 1),
      focusedErrorBorder: border(base.colorScheme.error, 1.5),
      disabledBorder: border(palette.line.withValues(alpha: .45), 1),
      border: border(palette.line, 1),
    ),
    checkboxTheme: base.checkboxTheme.copyWith(
      shape: StyledCheckboxThemeShape(
        insetPalette: palette,
        borderRadius: palette.borderRadius(5),
      ),
      side: BorderSide(color: palette.line, width: 1.5),
    ),
    switchTheme: base.switchTheme.copyWith(
      trackColor: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        final disabled = states.contains(WidgetState.disabled);
        final color = selected
            ? Color.lerp(palette.surface, palette.accent, .58)!
            : Color.lerp(palette.surface, palette.background, .42)!;
        return color.withValues(alpha: disabled ? .4 : 1);
      }),
      trackOutlineColor: WidgetStatePropertyAll(
        palette.dark ? Colors.black.withValues(alpha: .45) : palette.line,
      ),
      trackOutlineWidth: const WidgetStatePropertyAll(2),
      thumbColor: WidgetStateProperty.resolveWith((states) {
        // Contrast belongs to the native moving thumb, not a separately
        // positioned cast that would remain behind during a drag.
        final raised = Color.lerp(
          palette.surface,
          Colors.white,
          palette.dark ? .14 : .5,
        )!;
        return states.contains(WidgetState.disabled)
            ? raised.withValues(alpha: .55)
            : raised;
      }),
    ),
    sliderTheme: base.sliderTheme.copyWith(
      trackHeight: 7,
      trackShape: _NeumorphicSliderTrack(palette),
      thumbShape: _NeumorphicSliderThumb(palette),
      inactiveTrackColor: palette.surface,
      disabledInactiveTrackColor: palette.surface.withValues(
        alpha: palette.surface.a * .45,
      ),
      activeTrackColor: palette.accent.withValues(
        alpha: palette.accent.a * .76,
      ),
      disabledActiveTrackColor: palette.accent.withValues(
        alpha: palette.accent.a * .3,
      ),
      secondaryActiveTrackColor:
          base.sliderTheme.secondaryActiveTrackColor ??
          palette.accent.withValues(alpha: palette.accent.a * .36),
      disabledSecondaryActiveTrackColor:
          base.sliderTheme.disabledSecondaryActiveTrackColor ??
          palette.accent.withValues(alpha: palette.accent.a * .16),
      thumbColor: palette.surface,
      disabledThumbColor: palette.surface.withValues(alpha: .5),
    ),
    chipTheme: base.chipTheme.copyWith(
      elevation: 0,
      pressElevation: 0,
      shadowColor: Colors.transparent,
      selectedShadowColor: Colors.transparent,
      side: BorderSide(color: palette.line),
      backgroundColor: palette.surface,
      selectedColor: Color.lerp(palette.surface, palette.accent, .16),
    ),
  );
}
