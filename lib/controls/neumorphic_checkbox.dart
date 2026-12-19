import 'package:material_ui/material_ui.dart';

import '../appearance/palette.dart';
import '../styled_checkbox.dart';

/// Keeps the native Checkbox, including its tristate cycle and semantics.
/// The custom border paints *inside* Flutter's 18px checkbox shape.
class NeumorphicCheckbox extends StatelessWidget {
  const NeumorphicCheckbox({
    super.key,
    required this.palette,
    required this.value,
    required this.onChanged,
    this.tristate = false,
    this.adaptive = false,
    this.focusNode,
    this.autofocus = false,
    this.semanticLabel,
    this.isError = false,
  });

  final Palette palette;
  final bool? value;
  final ValueChanged<bool?>? onChanged;
  final bool tristate;
  final bool adaptive;
  final FocusNode? focusNode;
  final bool autofocus;
  final String? semanticLabel;
  final bool isError;

  @override
  Widget build(BuildContext context) => StyledCheckbox(
    palette: palette,
    value: value,
    onChanged: onChanged,
    tristate: tristate,
    adaptive: adaptive,
    focusNode: focusNode,
    autofocus: autofocus,
    semanticLabel: semanticLabel,
    isError: isError,
  );
}
