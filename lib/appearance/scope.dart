import 'package:material_ui/material_ui.dart';

import 'palette.dart';
import 'settings.dart';

Duration motionDuration(BuildContext context, int milliseconds) {
  if (MediaQuery.disableAnimationsOf(context)) return Duration.zero;
  final scale = AppearanceScope.maybeOf(context)?.motionScale ?? 1.0;
  if (scale <= 0.01) return Duration.zero;
  if ((scale - 1.0).abs() <= 0.001) return Duration(milliseconds: milliseconds);
  return Duration(milliseconds: (milliseconds * scale).round().clamp(1, 2000));
}

class AppearanceScope extends InheritedWidget {
  const AppearanceScope({
    super.key,
    required this.palette,
    required super.child,
  });
  final Palette palette;
  static Palette? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppearanceScope>()?.palette;
  static Palette of(BuildContext context) =>
      maybeOf(context) ?? const Palette(StudioTheme.white, GlassMode.frosted);
  @override
  bool updateShouldNotify(AppearanceScope oldWidget) =>
      oldWidget.palette != palette;
}

class SoftSwap extends StatelessWidget {
  const SoftSwap({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: AnimatedSwitcher(
      duration: motionDuration(context, 220),
      switchInCurve: Curves.easeOutCubic,
      layoutBuilder: (current, previous) => Stack(
        alignment: Alignment.center,
        children: [
          ...previous.map((child) => IgnorePointer(child: child)),
          ?current,
        ],
      ),
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        alwaysIncludeSemantics: true,
        child: ScaleTransition(
          scale: Tween<double>(begin: .9, end: 1).animate(animation),
          child: child,
        ),
      ),
      child: child,
    ),
  );
}

class SoftSize extends StatelessWidget {
  const SoftSize({
    super.key,
    required this.child,
    required this.duration,
    this.alignment = Alignment.center,
  });
  final Widget child;
  final Duration duration;
  final Alignment alignment;
  @override
  Widget build(BuildContext context) => MediaQuery.disableAnimationsOf(context)
      ? child
      : AnimatedSize(duration: duration, alignment: alignment, child: child);
}
