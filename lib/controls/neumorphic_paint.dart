part of 'neumorphic_surface.dart';

/// Paints a bounded blend of style edges. No extra child, opacity layer or
/// saveLayer is created; the seven weights only affect border geometry.
class SurfaceStyleBlendPainter extends CustomPainter {
  const SurfaceStyleBlendPainter._({
    required this._frame,
    required this.enabled,
    required this.highContrast,
    required this.fill,
    required this.focused,
  });

  final _SurfaceFrame _frame;
  final bool enabled;
  final bool highContrast;
  final bool fill;
  final bool focused;

  List<double> get styleWeights => List<double>.unmodifiable(_frame.weights);
  BorderRadius get radius => _frame.radius;
  Color get surface => _frame.surface;
  double get depth => _frame.depth;
  double get darkness => _frame.darkness;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || (depth == 0 && !fill && !focused && !highContrast)) {
      return;
    }
    if (fill && _frame.activeWeight > 0) {
      canvas.drawRRect(
        _frame.radius.toRRect(Offset.zero & size),
        Paint()
          ..color = _frame.surface.withValues(
            alpha: _frame.surface.a * _frame.activeWeight,
          ),
      );
    }
    for (final style in VisualStyle.values) {
      final opacity = _frame.weights[style.index];
      if (style == VisualStyle.flat || opacity <= .001) {
        continue;
      }
      if (style == VisualStyle.neumorphism) {
        NeumorphicSurfacePainter(
          depth: depth,
          radius: _frame.radius,
          surface: _frame.surface,
          dark: _frame.dark,
          darkMix: darkness,
          enabled: enabled,
          highContrast: highContrast,
          fill: false,
          focused: focused,
          focusColor: _frame.focusColor,
          opacity: opacity,
        ).paint(canvas, size);
      } else {
        ExperimentalSurfacePainter(
          style: style,
          depth: depth,
          radius: _frame.radius,
          surface: _frame.surface,
          dark: _frame.dark,
          darkMix: darkness,
          enabled: enabled,
          highContrast: highContrast,
          fill: false,
          focused: focused,
          focusColor: _frame.focusColor,
          opacity: opacity,
        ).paint(canvas, size);
      }
    }
  }

  @override
  bool shouldRepaint(covariant SurfaceStyleBlendPainter old) =>
      !_frame.sameAs(old._frame) ||
      enabled != old.enabled ||
      highContrast != old.highContrast ||
      fill != old.fill ||
      focused != old.focused;
}

class _NeumorphicFillPainter extends CustomPainter {
  const _NeumorphicFillPainter({
    required this.color,
    required this.radius,
    this.opacity = 1,
  });

  final Color color;
  final BorderRadius radius;
  final double opacity;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRRect(
      radius.toRRect(Offset.zero & size),
      Paint()..color = color.withValues(alpha: color.a * opacity),
    );
  }

  @override
  bool shouldRepaint(covariant _NeumorphicFillPainter oldDelegate) =>
      color != oldDelegate.color ||
      radius != oldDelegate.radius ||
      opacity != oldDelegate.opacity;
}

/// Paints the same top-left light source for raised and recessed controls.
/// Recessed shadows are clipped to the *inside* of the rounded rectangle.
class NeumorphicSurfacePainter extends CustomPainter {
  const NeumorphicSurfacePainter({
    required this.depth,
    required this.radius,
    required this.surface,
    required this.dark,
    required this.enabled,
    required this.highContrast,
    required this.fill,
    required this.focused,
    required this.focusColor,
    this.opacity = 1,
    this.darkMix,
  });

  final double depth;
  final BorderRadius radius;
  final Color surface;
  final bool dark;
  final double? darkMix;
  double get darkness => (darkMix ?? (dark ? 1.0 : 0.0)).clamp(0.0, 1.0);
  double _lightValue(double light, double dark) =>
      light + (dark - light) * darkness;
  final bool enabled;
  final bool highContrast;
  final bool fill;
  final bool focused;
  final Color focusColor;
  final double opacity;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || (depth == 0 && !fill && !focused && !highContrast)) {
      return;
    }
    final rect = Offset.zero & size;
    final rrect = radius.toRRect(rect);
    final strength = depth.abs().clamp(0.0, 2.0);
    final reliefStrength = strength.clamp(0.0, 1.0);
    final alpha =
        (enabled ? 1.0 : .38) *
        (highContrast ? 0.0 : 1.0) *
        opacity *
        reliefStrength;
    final light = Color.lerp(
      surface,
      Colors.white,
      _lightValue(.8, .28),
    )!.withValues(alpha: (_lightValue(.82, .20)) * alpha);
    final shade = Color.lerp(
      surface,
      Colors.black,
      _lightValue(.75, .85),
    )!.withValues(alpha: (_lightValue(.24, .52)) * alpha);
    final shift = 1.25 * strength;
    // Keep the Gaussian kernel stable while depth animates.
    const blur = 2.0;

    // Raised relief restores its fill after painting outer casts. Paint only
    // once: a translucent color must not become more opaque before a press.
    if (fill && (depth <= 0 || highContrast)) {
      canvas.drawRRect(
        rrect,
        Paint()..color = surface.withValues(alpha: surface.a * opacity),
      );
    }
    if (!highContrast && depth != 0) {
      if (depth > 0) {
        // Outer casts are visible on free surfaces. The inner edge also reads
        // clearly when Material clips a button's background builder.
        canvas.drawRRect(
          rrect.shift(Offset(-shift, -shift)),
          Paint()
            ..color = light
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5 * strength
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, blur),
        );
        canvas.drawRRect(
          rrect.shift(Offset(shift, shift)),
          Paint()
            ..color = shade
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5 * strength
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, blur),
        );
        if (fill) {
          canvas.drawRRect(
            rrect,
            Paint()..color = surface.withValues(alpha: surface.a * opacity),
          );
        }
        _paintEdge(canvas, rrect, light, shade, strength);
      } else {
        paintInset(canvas, rrect, shade, light, shift, blur);
      }
    }
    if (highContrast || focused) {
      canvas.drawRRect(
        rrect.deflate(1),
        Paint()
          ..color =
              (focused
                      ? focusColor
                      : Color.lerp(Colors.black, Colors.white, darkness)!)
                  .withValues(alpha: opacity)
          ..style = PaintingStyle.stroke
          ..strokeWidth = highContrast ? 2 : 1.5,
      );
    }
  }

  static void paintInset(
    Canvas canvas,
    RRect rrect,
    Color topShade,
    Color bottomLight,
    double shift,
    double blur,
  ) {
    canvas.save();
    canvas.clipRRect(rrect);
    // A blurred complement of a shifted opening creates a real inner shadow.
    // The two opposing offsets shade the upper-left and light the lower-right.
    final outer = Path()
      ..addRect(rrect.outerRect.inflate(blur * 5 + shift + 2));
    for (final (offset, color) in [
      (Offset(shift, shift), topShade),
      (Offset(-shift, -shift), bottomLight),
    ]) {
      final opening = Path()..addRRect(rrect.shift(offset));
      final wall = Path.combine(PathOperation.difference, outer, opening);
      canvas.drawPath(
        wall,
        Paint()
          ..color = color
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, blur),
      );
    }
    canvas.restore();
  }

  static void _paintEdge(
    Canvas canvas,
    RRect rrect,
    Color light,
    Color shade,
    double strength,
  ) {
    final inner = rrect.deflate(
      math.min(1.2 * strength, rrect.outerRect.shortestSide / 5),
    );
    canvas.drawRRect(
      inner,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [light, Colors.transparent, shade],
        ).createShader(inner.outerRect)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2 * strength,
    );
  }

  @override
  bool shouldRepaint(covariant NeumorphicSurfacePainter oldDelegate) =>
      depth != oldDelegate.depth ||
      radius != oldDelegate.radius ||
      surface != oldDelegate.surface ||
      dark != oldDelegate.dark ||
      darkMix != oldDelegate.darkMix ||
      enabled != oldDelegate.enabled ||
      highContrast != oldDelegate.highContrast ||
      fill != oldDelegate.fill ||
      focused != oldDelegate.focused ||
      focusColor != oldDelegate.focusColor ||
      opacity != oldDelegate.opacity;
}
