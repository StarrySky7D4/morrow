import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../appearance/palette.dart';
import '../appearance/settings.dart';
import '../surface_paint_boundary.dart';
import 'experimental_surface_painter.dart';

part 'neumorphic_paint.dart';
part 'neumorphic_choice_chip.dart';

/// A visual layer only: the child keeps its own gestures, focus and semantics.
/// Positive depth is raised, negative depth is recessed; at zero only an
/// requested fill and explicit focus or high-contrast outlines remain.
class NeumorphicSurface extends StatefulWidget {
  const NeumorphicSurface({
    super.key,
    required this.palette,
    required this.child,
    this.depth = 1,
    this.borderRadius,
    this.enabled = true,
    this.fill = false,
    this.color,
    this.focused = false,
  });

  final Palette palette;
  final Widget child;
  final double depth;
  final BorderRadius? borderRadius;
  final bool enabled;
  final bool fill;
  final Color? color;
  final bool focused;

  @override
  State<NeumorphicSurface> createState() => _NeumorphicSurfaceState();
}

class _NeumorphicSurfaceState extends State<NeumorphicSurface>
    with SingleTickerProviderStateMixin {
  AnimationController? _controller;
  late _SurfaceFrame _from = _SurfaceFrame.target(widget);
  late _SurfaceFrame _to = _from;
  bool _reduceMotion = false;
  bool _tickerEnabled = true;

  AnimationController _ensureController() =>
      _controller ??= AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 260),
        value: 1,
      );

  _SurfaceFrame get _displayed {
    final c = _controller;
    if (c == null || c.value >= 1) return _to;
    return _SurfaceFrame.lerp(
      _from,
      _to,
      Curves.easeOutCubic.transform(c.value),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.disableAnimationsOf(context);
    _tickerEnabled = TickerMode.valuesOf(context).enabled;
    final c = _controller;
    if (c != null && (_reduceMotion || !_tickerEnabled) && c.isAnimating) {
      c.stop();
      _from = _to;
      c.value = 1;
    }
  }

  @override
  void didUpdateWidget(covariant NeumorphicSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    final next = _SurfaceFrame.target(widget);
    if (_to.sameAs(next)) return;
    final current = _displayed;
    _from = current;
    _to = next;
    final c = _controller;
    if (_reduceMotion ||
        !_tickerEnabled ||
        (current.depth == 0 && next.depth == 0)) {
      if (c != null) {
        c.stop();
        c.value = 1;
      }
      _from = _to;
    } else {
      _ensureController().forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final highContrast = MediaQuery.highContrastOf(context);
    final c = _controller;
    return AnimatedBuilder(
      animation: c ?? kAlwaysCompleteAnimation,
      child: widget.child,
      builder: (context, child) {
        if ((c == null || c.value >= 1) &&
            widget.palette.visualStyle == VisualStyle.flat &&
            !widget.fill &&
            !widget.focused &&
            !highContrast) {
          return SurfacePaintBoundary(child: CustomPaint(child: child));
        }
        final frame = _displayed;
        final settled = c == null || c.value >= 1;
        final active =
            frame.activeWeight > 0 &&
            (frame.depth != 0 || widget.fill || widget.focused || highContrast);
        CustomPainter? edge;
        if (active) {
          if (settled) {
            final style = widget.palette.visualStyle;
            edge = style == VisualStyle.neumorphism
                ? NeumorphicSurfacePainter(
                    depth: frame.depth,
                    radius: frame.radius,
                    surface: frame.surface,
                    dark: frame.dark,
                    enabled: widget.enabled,
                    highContrast: highContrast,
                    fill: widget.fill && frame.depth > 0,
                    focused: widget.focused,
                    focusColor: frame.focusColor,
                  )
                : style == VisualStyle.flat
                ? null
                : ExperimentalSurfacePainter(
                    style: style,
                    depth: frame.depth,
                    radius: frame.radius,
                    surface: frame.surface,
                    dark: frame.dark,
                    enabled: widget.enabled,
                    highContrast: highContrast,
                    fill: widget.fill && frame.depth > 0,
                    focused: widget.focused,
                    focusColor: frame.focusColor,
                  );
          } else {
            edge = SurfaceStyleBlendPainter._(
              frame: frame,
              enabled: widget.enabled,
              highContrast: highContrast,
              fill: widget.fill && frame.depth > 0,
              focused: widget.focused,
            );
          }
        }
        return SurfacePaintBoundary(
          child: CustomPaint(
            painter: frame.depth > 0
                ? edge
                : widget.fill && active
                ? _NeumorphicFillPainter(
                    color: frame.surface,
                    radius: frame.radius,
                    opacity: frame.activeWeight,
                  )
                : null,
            foregroundPainter: frame.depth <= 0 ? edge : null,
            child: child,
          ),
        );
      },
    );
  }
}

/// A fixed seven-slot visual state. Reversals interpolate from the actual
/// displayed weights, so an interrupted A to B to C transition does not jump to B.
class _SurfaceFrame {
  _SurfaceFrame({
    required this.weights,
    required this.depth,
    required this.radius,
    required this.surface,
    required this.focusColor,
    required this.darkness,
  });

  factory _SurfaceFrame.target(NeumorphicSurface widget) {
    final weights = List<double>.filled(VisualStyle.values.length, 0);
    weights[widget.palette.visualStyle.index] = 1;
    return _SurfaceFrame(
      weights: weights,
      depth: widget.depth * widget.palette.surfaces.styleDepth,
      radius: widget.borderRadius ?? widget.palette.borderRadius(12),
      surface: widget.color ?? widget.palette.surface,
      focusColor: widget.palette.accent,
      darkness: widget.palette.dark ? 1 : 0,
    );
  }

  final List<double> weights;
  final double depth;
  final BorderRadius radius;
  final Color surface;
  final Color focusColor;
  final double darkness;
  bool get dark => darkness >= .5;

  double get activeWeight => 1 - weights[VisualStyle.flat.index];

  bool sameAs(_SurfaceFrame other) {
    if (depth != other.depth ||
        radius != other.radius ||
        surface != other.surface ||
        focusColor != other.focusColor ||
        darkness != other.darkness) {
      return false;
    }
    for (var i = 0; i < weights.length; i++) {
      if (weights[i] != other.weights[i]) {
        return false;
      }
    }
    return true;
  }

  static _SurfaceFrame lerp(_SurfaceFrame a, _SurfaceFrame b, double t) =>
      _SurfaceFrame(
        weights: List<double>.generate(
          VisualStyle.values.length,
          (i) => a.weights[i] + (b.weights[i] - a.weights[i]) * t,
        ),
        depth: a.depth + (b.depth - a.depth) * t,
        radius: BorderRadius.lerp(a.radius, b.radius, t)!,
        surface: Color.lerp(a.surface, b.surface, t)!,
        focusColor: Color.lerp(a.focusColor, b.focusColor, t)!,
        darkness: a.darkness + (b.darkness - a.darkness) * t,
      );
}
