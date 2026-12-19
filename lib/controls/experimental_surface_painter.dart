import 'package:material_ui/material_ui.dart';

import '../appearance/settings.dart';

/// Decorative outlines only. The center stays transparent unless fill is asked
/// for by the caller; the wrapped child retains its element and interaction.
class ExperimentalSurfacePainter extends CustomPainter {
  const ExperimentalSurfacePainter({
    required this.style,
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

  final VisualStyle style;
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

  Color _fade(Color color, {bool relief = true}) => color.withValues(
    alpha:
        color.a *
        opacity.clamp(0.0, 1.0) *
        (relief ? depth.abs().clamp(0.0, 1.0) : 1.0),
  );

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty ||
        opacity <= 0 ||
        (depth == 0 && !fill && !focused && !highContrast)) {
      return;
    }
    final bounds = radius.toRRect(Offset.zero & size);
    final strength = depth.abs().clamp(0.0, 2.0);
    final enabledOpacity = enabled ? 1.0 : .38;
    final darkEdge = Color.lerp(
      const Color(0xFF37323D),
      Colors.black,
      darkness,
    )!.withValues(alpha: (_lightValue(.52, .72)) * enabledOpacity);
    final lightEdge = Colors.white.withValues(
      alpha: (_lightValue(.82, .34)) * enabledOpacity,
    );
    final shadow = Colors.black.withValues(
      alpha: (_lightValue(.18, .48)) * enabledOpacity,
    );
    final inset = depth < 0;
    if (fill && !inset) {
      canvas.drawRRect(bounds, Paint()..color = _fade(surface, relief: false));
    }
    if (highContrast) {
      _stroke(
        canvas,
        bounds.deflate(1),
        Color.lerp(Colors.black, Colors.white, darkness)!,
        2,
        relief: false,
      );
    } else if (depth != 0) {
      switch (style) {
        case VisualStyle.paper:
          if (inset) {
            _stroke(
              canvas,
              bounds,
              darkEdge.withValues(alpha: _lightValue(.28, .4)),
              1,
            );
            _edge(canvas, bounds.deflate(1), lightEdge, darkEdge, 1);
          } else {
            _stroke(
              canvas,
              bounds.shift(Offset(1.5 * strength, 2 * strength)),
              shadow,
              1.2 * strength,
            );
            _stroke(canvas, bounds, lightEdge, 1);
            _edge(canvas, bounds.deflate(.6), lightEdge, darkEdge, .7);
          }
        case VisualStyle.clay:
          if (inset) {
            _inset(canvas, bounds, shadow, lightEdge, 1.5 * strength, 4);
            _stroke(
              canvas,
              bounds.deflate(1),
              lightEdge.withValues(alpha: .3),
              1,
            );
          } else {
            _stroke(
              canvas,
              bounds.shift(Offset(strength, 1.5 * strength)),
              shadow,
              1.5 * strength,
              blur: 2.5,
            );
            _stroke(canvas, bounds.deflate(.8), lightEdge, 2 * strength);
            _edge(canvas, bounds.deflate(2), lightEdge, shadow, 1.5);
          }
        case VisualStyle.fluent:
          if (inset) {
            _stroke(canvas, bounds, darkEdge.withValues(alpha: .35), 1);
            _edge(canvas, bounds.deflate(1), shadow, lightEdge, .8);
          } else {
            _stroke(
              canvas,
              bounds.shift(Offset(0, 1.5 * strength)),
              shadow.withValues(alpha: _lightValue(.12, .22)),
              1.5,
              blur: 3,
            );
            _stroke(
              canvas,
              bounds,
              lightEdge.withValues(alpha: _lightValue(.65, .23)),
              1,
            );
            _edge(canvas, bounds.deflate(.7), lightEdge, shadow, .6);
          }
        case VisualStyle.brutalist:
          final ink = Color.lerp(
            const Color(0xFF211E26),
            Colors.white,
            darkness,
          )!;
          final line = ink.withValues(alpha: enabledOpacity);
          if (inset) {
            _stroke(canvas, bounds, line, 1.8);
            _edge(
              canvas,
              bounds.deflate(1.4),
              line.withValues(alpha: .45 * enabledOpacity),
              Colors.transparent,
              1,
            );
          } else {
            final shift = 2.5 * strength;
            final extrusion = Path.combine(
              PathOperation.difference,
              Path()..addRRect(bounds.shift(Offset(shift, shift))),
              Path()..addRRect(bounds),
            );
            canvas.drawPath(extrusion, Paint()..color = _fade(line));
            _stroke(canvas, bounds, line, 1.8);
          }
        case VisualStyle.industrial:
          if (inset) {
            _stroke(canvas, bounds, darkEdge, 2 * strength);
            _edge(canvas, bounds.deflate(1.5), shadow, lightEdge, 1.5);
            _stroke(
              canvas,
              bounds.deflate(3),
              lightEdge.withValues(alpha: .2),
              .7,
            );
          } else {
            _stroke(
              canvas,
              bounds.shift(Offset(1.5 * strength, 2 * strength)),
              shadow,
              2 * strength,
            );
            _stroke(canvas, bounds, darkEdge, 1.5);
            _edge(canvas, bounds.deflate(1.5), lightEdge, shadow, 1.5);
          }
        case VisualStyle.flat:
        case VisualStyle.neumorphism:
          break;
      }
    }
    if (focused) {
      _stroke(
        canvas,
        bounds.deflate(2),
        focusColor,
        highContrast ? 2.5 : 1.5,
        relief: false,
      );
    }
  }

  void _inset(
    Canvas canvas,
    RRect bounds,
    Color shade,
    Color light,
    double shift,
    double blur,
  ) {
    canvas.save();
    canvas.clipRRect(bounds);
    final outer = Path()
      ..addRect(bounds.outerRect.inflate(blur * 5 + shift + 2));
    for (final (offset, color) in [
      (Offset(shift, shift), shade),
      (Offset(-shift, -shift), light),
    ]) {
      final opening = Path()..addRRect(bounds.shift(offset));
      final wall = Path.combine(PathOperation.difference, outer, opening);
      canvas.drawPath(
        wall,
        Paint()
          ..color = _fade(color)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, blur),
      );
    }
    canvas.restore();
  }

  void _stroke(
    Canvas canvas,
    RRect shape,
    Color color,
    double width, {
    double blur = 0,
    bool relief = true,
  }) {
    canvas.drawRRect(
      shape,
      Paint()
        ..color = _fade(color, relief: relief)
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..maskFilter = blur > 0
            ? MaskFilter.blur(BlurStyle.normal, blur)
            : null,
    );
  }

  void _edge(
    Canvas canvas,
    RRect shape,
    Color top,
    Color bottom,
    double width,
  ) {
    canvas.drawRRect(
      shape,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [_fade(top), Colors.transparent, _fade(bottom)],
        ).createShader(shape.outerRect)
        ..style = PaintingStyle.stroke
        ..strokeWidth = width,
    );
  }

  @override
  bool shouldRepaint(covariant ExperimentalSurfacePainter old) =>
      opacity != old.opacity ||
      darkMix != old.darkMix ||
      style != old.style ||
      depth != old.depth ||
      radius != old.radius ||
      surface != old.surface ||
      dark != old.dark ||
      enabled != old.enabled ||
      highContrast != old.highContrast ||
      fill != old.fill ||
      focused != old.focused ||
      focusColor != old.focusColor;
}
