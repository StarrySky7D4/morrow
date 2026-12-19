part of 'neumorphic_surface.dart';

/// A native ChoiceChip with state-specific bevels at its actual chip bounds.
class NeumorphicChoiceChip extends StatelessWidget {
  const NeumorphicChoiceChip({
    super.key,
    required this.palette,
    required this.label,
    required this.selected,
    this.onSelected,
    this.avatar,
    this.tooltip,
    this.focusNode,
    this.autofocus = false,
  });

  final Palette palette;
  final Widget label;
  final bool selected;
  final ValueChanged<bool>? onSelected;
  final Widget? avatar;
  final String? tooltip;
  final FocusNode? focusNode;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final active =
        palette.visualStyle == VisualStyle.neumorphism &&
        !MediaQuery.highContrastOf(context);
    return ChoiceChip(
      avatar: avatar,
      label: label,
      selected: selected,
      onSelected: onSelected,
      tooltip: tooltip,
      focusNode: focusNode,
      autofocus: autofocus,
      shape: active
          ? _NeumorphicChipBorder(
              palette: palette,
              selected: selected,
              enabled: onSelected != null,
            )
          : null,
    );
  }
}

class _NeumorphicChipBorder extends StadiumBorder {
  const _NeumorphicChipBorder({
    required this.palette,
    required this.selected,
    required this.enabled,
    super.side,
  });

  final Palette palette;
  final bool selected;
  final bool enabled;

  @override
  _NeumorphicChipBorder copyWith({BorderSide? side}) => _NeumorphicChipBorder(
    palette: palette,
    selected: selected,
    enabled: enabled,
    side: side ?? this.side,
  );

  @override
  bool operator ==(Object other) =>
      other is _NeumorphicChipBorder &&
      super == other &&
      identical(palette, other.palette) &&
      selected == other.selected &&
      enabled == other.enabled;

  @override
  int get hashCode => Object.hash(super.hashCode, palette, selected, enabled);
  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    super.paint(canvas, rect, textDirection: textDirection);
    final rrect = RRect.fromRectAndRadius(
      rect,
      Radius.circular(rect.height / 2),
    );
    final opacity =
        (enabled ? 1.0 : .38) * palette.surfaces.styleDepth.clamp(0, 1);
    if (selected) {
      NeumorphicSurfacePainter.paintInset(
        canvas,
        rrect,
        Colors.black.withValues(alpha: (palette.dark ? .48 : .22) * opacity),
        Colors.white.withValues(alpha: (palette.dark ? .14 : .72) * opacity),
        1.5 * palette.surfaces.styleDepth,
        3,
      );
    } else {
      NeumorphicSurfacePainter._paintEdge(
        canvas,
        rrect,
        Colors.white.withValues(alpha: (palette.dark ? .18 : .75) * opacity),
        Colors.black.withValues(alpha: (palette.dark ? .48 : .22) * opacity),
        palette.surfaces.styleDepth,
      );
    }
  }
}
