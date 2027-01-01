import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'nav_item.dart';

/// WASD walks past it. Confirm (or click) starts typing. Esc or Enter stops.
class NavTextField extends StatefulWidget {
  const NavTextField({
    super.key,
    this.controller,
    this.onSubmitted,
    this.autofocus = false,
    this.onChanged,
    this.inputFormatters,
    this.decorationBuilder,
    this.style,
  });

  final TextEditingController? controller;
  final ValueChanged<String>? onSubmitted;
  final bool autofocus;
  final ValueChanged<String>? onChanged;
  final List<TextInputFormatter>? inputFormatters;
  final TextStyle? style;

  /// [isSelected] is true both while selected and while typing.
  final InputDecoration Function(bool isSelected)? decorationBuilder;

  @override
  State<NavTextField> createState() => _NavTextFieldState();
}

class _NavTextFieldState extends State<NavTextField> {
  static final _typingKeys = {
    LogicalKeyboardKey.space,
    LogicalKeyboardKey.enter,
    LogicalKeyboardKey.numpadEnter,
  };

  late final textFocus = FocusNode(
    // Navigation never steps into the field by itself.
    skipTraversal: true,
    // While typing, keep these keys away from "confirm".
    onKeyEvent: (_, event) => _typingKeys.contains(event.logicalKey)
        ? KeyEventResult.skipRemainingHandlers
        : KeyEventResult.ignored,
  );

  @override
  void dispose() {
    textFocus.dispose();
    super.dispose();
  }

  void startTyping() => textFocus.requestFocus();

  // Gives the selection back to the box around the field.
  void stopTyping() {
    textFocus.unfocus(disposition: UnfocusDisposition.previouslyFocusedChild);
  }

  // The suffix icon sits inside the box, where normal navigation cannot
  // find it. So "right" from the box steps into the icon.
  void move(DirectionalFocusIntent intent) {
    final focus = FocusManager.instance.primaryFocus!;
    final inside = focus.traversalDescendants; // the icon, if there is one

    if (intent.direction == TraversalDirection.right && inside.isNotEmpty) {
      inside.first.requestFocus();
    } else {
      focus.focusInDirection(intent.direction);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Actions(
      actions: {
        DirectionalFocusIntent: CallbackAction<DirectionalFocusIntent>(
          onInvoke: move,
        ),
      },
      child: NavItem(
        autofocus: widget.autofocus,
        onConfirm: startTyping,
        builder: (context, isSelected) => TextField(
          focusNode: textFocus,
          controller: widget.controller,
          decoration:
              widget.decorationBuilder?.call(isSelected) ??
              const InputDecoration(),
          onSubmitted: widget.onSubmitted,
          onEditingComplete: stopTyping,
          onChanged: widget.onChanged,
          inputFormatters: widget.inputFormatters,
          style: widget.style,
        ),
      ),
    );
  }
}
