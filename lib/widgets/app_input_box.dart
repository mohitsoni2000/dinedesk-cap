import 'package:flutter/material.dart';
import '../theme/tokens.dart';

/// Focus-aware container for borderless [TextField] inputs (`border: InputBorder.none`).
///
/// Keeps the input surface locked to [AppPalette.surface] (or [background]) across
/// light and dark themes while smoothly highlighting the border with
/// [AppPalette.terraBorder] when any descendant input gains focus, and
/// [AppPalette.dangerText] when [hasError] is true.
class AppInputBox extends StatefulWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final BorderRadius borderRadius;
  final Color? background;
  final Color? unfocusedBorderColor;
  final Color? focusedBorderColor;
  final bool hasError;

  const AppInputBox({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.symmetric(horizontal: 12),
    this.borderRadius = const BorderRadius.all(AppRadii.sm),
    this.background,
    this.unfocusedBorderColor,
    this.focusedBorderColor,
    this.hasError = false,
  });

  @override
  State<AppInputBox> createState() => _AppInputBoxState();
}

class _AppInputBoxState extends State<AppInputBox> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final bg = widget.background ?? palette.surface;
    final borderColor = widget.hasError
        ? palette.dangerText
        : _focused
            ? (widget.focusedBorderColor ?? palette.terraBorder)
            : (widget.unfocusedBorderColor ?? palette.hairline);

    return Focus(
      skipTraversal: true,
      canRequestFocus: false,
      onFocusChange: (bool hasFocus) {
        if (_focused != hasFocus) {
          setState(() => _focused = hasFocus);
        }
      },
      child: AnimatedContainer(
        duration: context.reduceMotion ? Duration.zero : AppMotion.quick,
        curve: AppMotion.entrance,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: widget.borderRadius,
          border: Border.all(color: borderColor, width: 1.5),
        ),
        padding: widget.padding,
        child: widget.child,
      ),
    );
  }
}
