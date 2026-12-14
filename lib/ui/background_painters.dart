part of '../main.dart';

class AmbientPainter extends CustomPainter {
  AmbientPainter(this.p);
  final Palette p;
  static (int, int, Float32List)? _grainCache;

  static void clearCache() => _grainCache = null;

  static Float32List _grainPoints(int w, int h) {
    final cached = _grainCache;
    if (cached != null && cached.$1 == w && cached.$2 == h) {
      return cached.$3;
    }
    const step = 9.0;
    final cols = ((w - 2) / step).ceil().clamp(0, 10000);
    final rows = ((h - 2) / step).ceil().clamp(0, 10000);
    final pts = Float32List(cols * rows * 2);
    final random = math.Random(19);
    var offset = 0;
    for (var y = 2.0; y < h; y += step) {
      for (var x = 2.0; x < w; x += step) {
        if (offset + 1 < pts.length) {
          pts[offset++] = x + random.nextDouble() * 2;
          pts[offset++] = y + random.nextDouble() * 2;
        }
      }
    }
    final trimmed = offset == pts.length ? pts : pts.sublist(0, offset);
    _grainCache = (w, h, trimmed);
    return trimmed;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (p.backdrop == BackgroundMode.transparent) return;
    if (p.backdrop == BackgroundMode.solid) {
      canvas.drawRect(Offset.zero & size, Paint()..color = p.solidColor);
      return;
    }
    canvas.drawRect(Offset.zero & size, Paint()..color = p.background);
    if (p.backdrop == BackgroundMode.texture) {
      if (p.uiEffect?.enableAmbientGrain == false) return;
      final grain = Paint()
        ..color = p.ink.withValues(alpha: p.dark ? .075 : .085)
        ..strokeWidth = 1.2
        ..strokeCap = StrokeCap.round;
      canvas.drawRawPoints(
        ui.PointMode.points,
        _grainPoints(size.width.ceil(), size.height.ceil()),
        grain,
      );
      return;
    }
    if (p.uiEffect?.enableAmbientGlow == false) return;
    void glow(Offset center, double radius, Color color) {
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..shader = RadialGradient(
            colors: [
              p.themeTint(color, .6).withValues(alpha: p.dark ? .25 : .42),
              color.withValues(alpha: 0),
            ],
          ).createShader(Rect.fromCircle(center: center, radius: radius)),
      );
    }

    glow(
      Offset(size.width * .53, size.height * .27),
      size.width * .44,
      const Color(0xFFC4ACEE),
    );
    glow(
      Offset(size.width * .95, size.height * .82),
      size.width * .37,
      const Color(0xFF90B4B1),
    );
    glow(
      Offset(size.width * .35, size.height * 1.03),
      size.width * .37,
      const Color(0xFFE6C3AB),
    );
    final line = Paint()
      ..color = p.accent.withValues(alpha: p.clear ? .10 : .045)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (var i = 0; i < 5; i++) {
      final path = Path()
        ..moveTo(size.width * .1, size.height * .88 + i * 22)
        ..cubicTo(
          size.width * .48,
          size.height * .36 + i * 25,
          size.width * .72,
          size.height * 1.2 + i * 30,
          size.width * 1.1,
          size.height * .25 + i * 40,
        );
      canvas.drawPath(path, line);
    }
  }

  @override
  bool shouldRepaint(AmbientPainter oldDelegate) =>
      oldDelegate.p.theme != p.theme ||
      oldDelegate.p.mode != p.mode ||
      oldDelegate.p.backdrop != p.backdrop ||
      oldDelegate.p.solidTint != p.solidTint ||
      oldDelegate.p.grayscale != p.grayscale ||
      oldDelegate.p.lightness != p.lightness ||
      oldDelegate.p.customColor != p.customColor ||
      oldDelegate.p.themeColor != p.themeColor ||
      oldDelegate.p.uiEffect?.enableAmbientGrain !=
          p.uiEffect?.enableAmbientGrain ||
      oldDelegate.p.uiEffect?.enableAmbientGlow !=
          p.uiEffect?.enableAmbientGlow;
}

class OrbPainter extends CustomPainter {
  OrbPainter(this.p);
  final Palette p;
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width * .57, size.height * .52);
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(-.47);
    final rect = Rect.fromCenter(center: Offset.zero, width: 196, height: 136);
    canvas.drawOval(
      rect.shift(const Offset(0, 19)),
      Paint()
        ..color = p
            .themeTint(const Color(0xFF706283), .6)
            .withValues(alpha: .15)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 21),
    );
    for (var i = 0; i < 16; i++) {
      final t = i / 15;
      final ring = Rect.fromCenter(
        center: Offset(0, -10 + t * 23),
        width: 202 - math.sin(t * math.pi) * 21,
        height: 133 - math.sin(t * math.pi) * 14,
      );
      canvas.drawOval(
        ring,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.6
          ..shader = SweepGradient(
            colors: [
              p.themeTint(const Color(0xFFE5DBF0), .6).withValues(alpha: .65),
              p.themeTint(const Color(0xFF967CAF), .6).withValues(alpha: .48),
              p.themeTint(const Color(0xFFD8E4DC), .6).withValues(alpha: .83),
              Colors.white.withValues(alpha: .94),
              p.themeTint(const Color(0xFFB1A1CA), .6).withValues(alpha: .6),
              p.themeTint(const Color(0xFFE5DBF0), .6).withValues(alpha: .65),
            ],
            transform: GradientRotation(t * .7),
          ).createShader(ring),
      );
    }
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(0, -8), width: 196, height: 128),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = Colors.white.withValues(alpha: .85),
    );
    canvas.restore();
    final star = Paint()
      ..color = p.accent.withValues(alpha: .5)
      ..strokeWidth = 1;
    final pos = Offset(center.dx + 88, center.dy - 85);
    canvas.drawLine(pos - const Offset(0, 6), pos + const Offset(0, 6), star);
    canvas.drawLine(pos - const Offset(6, 0), pos + const Offset(6, 0), star);
  }

  @override
  bool shouldRepaint(OrbPainter oldDelegate) =>
      oldDelegate.p.theme != p.theme ||
      oldDelegate.p.mode != p.mode ||
      oldDelegate.p.themeColor != p.themeColor ||
      oldDelegate.p.grayscale != p.grayscale ||
      oldDelegate.p.lightness != p.lightness;
}
