import 'package:material_ui/material_ui.dart';

import '../appearance/palette.dart';
import '../appearance/scope.dart';
import '../appearance/settings.dart';
import '../switch_icon_transition.dart';
import 'neumorphic_surface.dart';

/// Uses the native Switch for gestures, keyboard focus, animation and semantics.
/// Its exact Material track bounds receive the recessed painter underneath it.
/// Adaptive switches on Apple platforms keep their native Cupertino appearance.
class NeumorphicSwitch extends StatefulWidget {
  const NeumorphicSwitch({
    super.key,
    required this.palette,
    required this.value,
    required this.onChanged,
    this.adaptive = false,
    this.focusNode,
    this.autofocus = false,
    this.activeThumbColor,
    this.materialTapTargetSize,
    this.mouseCursor,
    this.thumbIcon,
  });

  final Palette palette;
  final bool value;
  final ValueChanged<bool>? onChanged;
  final bool adaptive;
  final FocusNode? focusNode;
  final bool autofocus;
  final Color? activeThumbColor;
  final MaterialTapTargetSize? materialTapTargetSize;
  final MouseCursor? mouseCursor;
  final WidgetStateProperty<Icon?>? thumbIcon;

  @override
  State<NeumorphicSwitch> createState() => _NeumorphicSwitchState();
}

class _NeumorphicSwitchState extends State<NeumorphicSwitch>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 180),
    value: 1,
  );
  _SwitchRelief? _from, _to;
  bool _motion = true, _apple = false, _highContrast = false;

  _SwitchRelief get displayed => _controller.value == 1
      ? _to!
      : _SwitchRelief.lerp(
          _from!,
          _to!,
          Curves.easeOutCubic.transform(_controller.value),
        );

  void retarget() {
    final p = widget.palette;
    final next = _SwitchRelief(
      amount:
          p.visualStyle == VisualStyle.neumorphism && !_apple && !_highContrast
          ? 1
          : 0,
      depth: p.surfaces.styleDepth,
      darkness: p.dark ? 1 : 0,
      enabled: widget.onChanged == null ? 0 : 1,
      surface: p.surface,
      accent: p.accent,
    );
    if (_to == null) {
      _from = _to = next;
    } else if (!_to!.sameAs(next)) {
      _from = displayed;
      _to = next;
      if (_motion && !_apple && !_highContrast) {
        _controller.forward(from: 0);
      } else {
        _controller.stop();
        _from = _to;
        _controller.value = 1;
      }
    }
    if (!_motion || _apple || _highContrast) {
      _controller.stop();
      _from = _to;
      _controller.value = 1;
    }
  }

  void readEnvironment() {
    final theme = Theme.of(context);
    _apple =
        widget.adaptive &&
        (theme.platform == TargetPlatform.iOS ||
            theme.platform == TargetPlatform.macOS);
    _highContrast = MediaQuery.highContrastOf(context);
    _motion =
        !MediaQuery.disableAnimationsOf(context) &&
        TickerMode.valuesOf(context).enabled;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    readEnvironment();
    retarget();
  }

  @override
  void didUpdateWidget(NeumorphicSwitch oldWidget) {
    super.didUpdateWidget(oldWidget);
    readEnvironment();
    retarget();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _controller,
    builder: (context, _) {
      final theme = Theme.of(context);
      final frame = displayed;
      final weight = frame.amount;
      // Resolve fallbacks only during the handoff. At zero native defaults,
      // custom SwitchThemes and Cupertino adaptations own the entire track.
      final track = weight == 0
          ? null
          : WidgetStateProperty.resolveWith<Color?>((states) {
              final color =
                  SwitchTheme.of(context).trackColor?.resolve(states) ??
                  (states.contains(WidgetState.selected) &&
                          !states.contains(WidgetState.disabled) &&
                          widget.activeThumbColor != null
                      ? widget.activeThumbColor!.withAlpha(0x80)
                      : _switchTrackFallback(theme, states));
              return color.withValues(alpha: color.a * (1 - weight));
            });
      final outline = weight == 0
          ? null
          : WidgetStateProperty.resolveWith<Color?>((states) {
              final color =
                  SwitchTheme.of(context).trackOutlineColor?.resolve(states) ??
                  (!theme.useMaterial3 || states.contains(WidgetState.selected)
                      ? Colors.transparent
                      : states.contains(WidgetState.disabled)
                      ? theme.colorScheme.onSurface.withValues(alpha: .12)
                      : theme.colorScheme.outline);
              return color.withValues(alpha: color.a * (1 - weight));
            });
      // Keep an icon slot in all Material styles. A transparent slot uses the
      // same native thumb radius, avoiding a size jump when glyphs appear.
      final targetIcons = WidgetStateProperty.resolveWith<Icon?>((states) {
        final custom = widget.thumbIcon?.resolve(states);
        if (custom != null) return custom;
        final glyph = switch (widget.palette.visualStyle) {
          VisualStyle.industrial => Icons.power_settings_new_rounded,
          VisualStyle.brutalist => Icons.stop_rounded,
          _ => null,
        };
        return Icon(
          glyph,
          size: 14,
          color:
              (widget.palette.visualStyle == VisualStyle.brutalist
                      ? widget.palette.surface
                      : widget.palette.ink)
                  .withValues(
                    alpha: states.contains(WidgetState.disabled) ? .38 : 1,
                  ),
        );
      });
      return SwitchIconTransition(
        icons: targetIcons,
        animate: _motion && !_apple && !_highContrast,
        fallbackColor: widget.palette.ink,
        builder: (context, icons) {
          final native = widget.adaptive
              ? Switch.adaptive(
                  value: widget.value,
                  onChanged: widget.onChanged,
                  activeThumbColor: widget.activeThumbColor,
                  focusNode: widget.focusNode,
                  autofocus: widget.autofocus,
                  materialTapTargetSize: widget.materialTapTargetSize,
                  mouseCursor: widget.mouseCursor,
                  thumbIcon: _apple ? widget.thumbIcon : icons,
                  trackColor: track,
                  trackOutlineColor: outline,
                )
              : Switch(
                  value: widget.value,
                  onChanged: widget.onChanged,
                  activeThumbColor: widget.activeThumbColor,
                  focusNode: widget.focusNode,
                  autofocus: widget.autofocus,
                  materialTapTargetSize: widget.materialTapTargetSize,
                  mouseCursor: widget.mouseCursor,
                  thumbIcon: _apple ? widget.thumbIcon : icons,
                  trackColor: track,
                  trackOutlineColor: outline,
                );
          return TweenAnimationBuilder<double>(
            tween: Tween<double>(
              begin: widget.value ? 1 : 0,
              end: widget.value ? 1 : 0,
            ),
            duration: _motion
                ? motionDuration(context, theme.useMaterial3 ? 300 : 200)
                : Duration.zero,
            curve: theme.useMaterial3 ? Curves.easeOutBack : Curves.easeInOut,
            child: native,
            builder: (context, position, child) => CustomPaint(
              painter: weight == 0
                  ? null
                  : _NeumorphicSwitchPainter(
                      frame: frame,
                      position: position,
                      textDirection: Directionality.of(context),
                      material3: theme.useMaterial3,
                    ),
              child: child,
            ),
          );
        },
      );
    },
  );
}

// Matches the installed Material Switch defaults. Keep endpoint tests against
// the native control when upgrading Flutter; no fallback applies on Cupertino.
Color _switchTrackFallback(ThemeData theme, Set<WidgetState> states) {
  final disabled = states.contains(WidgetState.disabled);
  final selected = states.contains(WidgetState.selected);
  if (theme.useMaterial3) {
    if (disabled) {
      return (selected
              ? theme.colorScheme.onSurface
              : theme.colorScheme.surfaceContainerHighest)
          .withValues(alpha: .12);
    }
    return selected
        ? theme.colorScheme.primary
        : theme.colorScheme.surfaceContainerHighest;
  }
  final dark = theme.brightness == Brightness.dark;
  if (disabled) return dark ? Colors.white10 : Colors.black12;
  if (selected) return theme.colorScheme.secondary.withAlpha(0x80);
  return dark ? Colors.white30 : const Color(0x52000000);
}

@immutable
class _SwitchRelief {
  const _SwitchRelief({
    required this.amount,
    required this.depth,
    required this.darkness,
    required this.enabled,
    required this.surface,
    required this.accent,
  });
  final double amount, depth, darkness, enabled;
  final Color surface, accent;
  bool sameAs(_SwitchRelief b) =>
      amount == b.amount &&
      depth == b.depth &&
      darkness == b.darkness &&
      enabled == b.enabled &&
      surface == b.surface &&
      accent == b.accent;
  static _SwitchRelief lerp(_SwitchRelief a, _SwitchRelief b, double t) =>
      _SwitchRelief(
        amount: a.amount + (b.amount - a.amount) * t,
        depth: a.depth + (b.depth - a.depth) * t,
        darkness: a.darkness + (b.darkness - a.darkness) * t,
        enabled: a.enabled + (b.enabled - a.enabled) * t,
        surface: Color.lerp(a.surface, b.surface, t)!,
        accent: Color.lerp(a.accent, b.accent, t)!,
      );
}

class _NeumorphicSwitchPainter extends CustomPainter {
  const _NeumorphicSwitchPainter({
    required this.frame,
    required this.position,
    required this.textDirection,
    required this.material3,
  });

  final _SwitchRelief frame;
  final double position;
  final TextDirection textDirection;
  final bool material3;

  @override
  void paint(Canvas canvas, Size size) {
    final width = material3 ? 52.0 : 33.0;
    final height = material3 ? 32.0 : 14.0;
    final rect = Rect.fromCenter(
      center: size.center(Offset.zero),
      width: width,
      height: height,
    );
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(height / 2));
    final opacity = (.42 + .58 * frame.enabled) * frame.amount;
    final darkness = frame.darkness;
    final relief = opacity * frame.depth.clamp(0, 1);
    final fill = Color.lerp(
      Color.lerp(frame.surface, Colors.black, .02 + .10 * darkness)!,
      frame.accent,
      position * .55,
    )!;
    canvas.drawRRect(rrect, Paint()..color = fill.withValues(alpha: opacity));
    NeumorphicSurfacePainter.paintInset(
      canvas,
      rrect,
      Colors.black.withValues(alpha: (.23 + .27 * darkness) * relief),
      Colors.white.withValues(alpha: (.8 - .68 * darkness) * relief),
      2 * frame.depth,
      3,
    );
    // The native switch alone owns its moving thumb and reaction. A second
    // logical-value shadow cannot follow native drag/pressed geometry.
  }

  @override
  bool shouldRepaint(covariant _NeumorphicSwitchPainter oldDelegate) =>
      !frame.sameAs(oldDelegate.frame) ||
      position != oldDelegate.position ||
      textDirection != oldDelegate.textDirection ||
      material3 != oldDelegate.material3;
}

/// SwitchListTile layout and one merged semantic control with the recessed
/// native switch track. The ListTile owns the row tap and focus as in Flutter.
class NeumorphicSwitchListTile extends StatelessWidget {
  const NeumorphicSwitchListTile({
    super.key,
    required this.palette,
    required this.value,
    required this.onChanged,
    this.title,
    this.subtitle,
    this.secondary,
    this.contentPadding,
    this.focusNode,
    this.autofocus = false,
    this.adaptive = true,
    this.selected = false,
    this.dense,
  });

  final Palette palette;
  final bool value;
  final ValueChanged<bool>? onChanged;
  final Widget? title;
  final Widget? subtitle;
  final Widget? secondary;
  final EdgeInsetsGeometry? contentPadding;
  final FocusNode? focusNode;
  final bool autofocus;
  final bool adaptive;
  final bool selected;
  final bool? dense;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: ListTile(
      title: title,
      subtitle: subtitle,
      leading: secondary,
      trailing: ExcludeFocus(
        child: NeumorphicSwitch(
          palette: palette,
          value: value,
          onChanged: onChanged,
          adaptive: adaptive,
          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
      ),
      enabled: onChanged != null,
      onTap: onChanged == null ? null : () => onChanged!(!value),
      contentPadding: contentPadding,
      focusNode: focusNode,
      autofocus: autofocus,
      selected: selected,
      dense: dense,
    ),
  );
}
