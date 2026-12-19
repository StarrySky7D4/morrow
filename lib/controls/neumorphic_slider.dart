part of 'neumorphic_theme.dart';

class _NeumorphicSliderTrack extends SliderTrackShape
    with BaseSliderTrackShape {
  const _NeumorphicSliderTrack(this.palette);
  final Palette palette;

  @override
  bool get isRounded => true;

  @override
  void paint(
    PaintingContext context,
    Offset offset, {
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required Animation<double> enableAnimation,
    required Offset thumbCenter,
    Offset? secondaryOffset,
    bool isEnabled = false,
    bool isDiscrete = false,
    required TextDirection textDirection,
  }) {
    if ((sliderTheme.trackHeight ?? 0) <= 0) return;
    final progress = enableAnimation.value.clamp(0.0, 1.0);
    Color animated(Color? disabled, Color? enabled, Color fallback) =>
        Color.lerp(
          disabled ?? fallback.withValues(alpha: fallback.a * .45),
          enabled ?? fallback,
          progress,
        )!;
    final rect = getPreferredRect(
      parentBox: parentBox,
      offset: offset,
      sliderTheme: sliderTheme,
      isEnabled: isEnabled,
      isDiscrete: isDiscrete,
    );
    final rrect = RRect.fromRectAndRadius(
      rect,
      Radius.circular(rect.height / 2),
    );
    final canvas = context.canvas;
    canvas.drawRRect(
      rrect,
      Paint()
        ..color = animated(
          sliderTheme.disabledInactiveTrackColor,
          sliderTheme.inactiveTrackColor,
          palette.surface,
        ),
    );
    final active = textDirection == TextDirection.ltr
        ? Rect.fromLTRB(rect.left, rect.top, thumbCenter.dx, rect.bottom)
        : Rect.fromLTRB(thumbCenter.dx, rect.top, rect.right, rect.bottom);
    canvas.save();
    canvas.clipRRect(rrect);
    canvas.drawRect(
      active,
      Paint()
        ..color = animated(
          sliderTheme.disabledActiveTrackColor,
          sliderTheme.activeTrackColor,
          palette.accent,
        ),
    );
    final isLTR = textDirection == TextDirection.ltr;
    if (secondaryOffset != null &&
        (isLTR
            ? secondaryOffset.dx > thumbCenter.dx
            : secondaryOffset.dx < thumbCenter.dx)) {
      final buffer = isLTR
          ? Rect.fromLTRB(
              thumbCenter.dx,
              rect.top,
              secondaryOffset.dx,
              rect.bottom,
            )
          : Rect.fromLTRB(
              secondaryOffset.dx,
              rect.top,
              thumbCenter.dx,
              rect.bottom,
            );
      final radius = Radius.circular(rect.height / 2);
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          buffer,
          topLeft: isLTR ? Radius.zero : radius,
          bottomLeft: isLTR ? Radius.zero : radius,
          topRight: isLTR ? radius : Radius.zero,
          bottomRight: isLTR ? radius : Radius.zero,
        ),
        Paint()
          ..color = animated(
            sliderTheme.disabledSecondaryActiveTrackColor,
            sliderTheme.secondaryActiveTrackColor,
            palette.accent.withValues(alpha: .36),
          ),
      );
    }
    canvas.restore();
    final reliefOpacity =
        (.45 + .55 * progress) * palette.surfaces.styleDepth.clamp(0, 1);
    NeumorphicSurfacePainter.paintInset(
      canvas,
      rrect,
      Colors.black.withValues(
        alpha: (palette.dark ? .48 : .24) * reliefOpacity,
      ),
      Colors.white.withValues(
        alpha: (palette.dark ? .12 : .72) * reliefOpacity,
      ),
      1.5 * palette.surfaces.styleDepth,
      2.5,
    );
  }
}

class _NeumorphicSliderThumb extends SliderComponentShape {
  const _NeumorphicSliderThumb(this.palette);
  final Palette palette;

  @override
  Size getPreferredSize(bool isEnabled, bool isDiscrete) => const Size(20, 20);

  @override
  void paint(
    PaintingContext context,
    Offset center, {
    required Animation<double> activationAnimation,
    required Animation<double> enableAnimation,
    required bool isDiscrete,
    required TextPainter labelPainter,
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required TextDirection textDirection,
    required double value,
    required double textScaleFactor,
    required Size sizeWithOverflow,
  }) {
    final canvas = context.canvas;
    final alpha = .45 + .55 * enableAnimation.value;
    final size = 20.0;
    final rrect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: center, width: size, height: size),
      const Radius.circular(10),
    );
    canvas.drawRRect(
      rrect.shift(const Offset(-1.5, -1.5) * palette.surfaces.styleDepth),
      Paint()
        ..color = Colors.white.withValues(
          alpha:
              (palette.dark ? .16 : .8) *
              alpha *
              palette.surfaces.styleDepth.clamp(0, 1),
        )
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
    );
    canvas.drawRRect(
      rrect.shift(const Offset(1.5, 1.5) * palette.surfaces.styleDepth),
      Paint()
        ..color = Colors.black.withValues(
          alpha:
              (palette.dark ? .55 : .25) *
              alpha *
              palette.surfaces.styleDepth.clamp(0, 1),
        )
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
    );
    canvas.drawRRect(
      rrect,
      Paint()
        ..color = Color.lerp(
          sliderTheme.disabledThumbColor ??
              palette.surface.withValues(alpha: palette.surface.a * .45),
          sliderTheme.thumbColor ?? palette.surface,
          enableAnimation.value.clamp(0.0, 1.0),
        )!,
    );
    canvas.drawRRect(
      rrect.deflate(.6),
      Paint()
        ..color = palette.line.withValues(alpha: palette.line.a * alpha)
        ..style = PaintingStyle.stroke,
    );
  }
}
