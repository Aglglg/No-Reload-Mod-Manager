import 'package:flutter/material.dart';

/// Anything you can reach with keys or gamepad, confirm, or click.
class NavItem extends StatefulWidget {
  const NavItem({
    super.key,
    required this.onConfirm,
    required this.builder,
    this.onFocusChange,
    this.autofocus = false,
  });

  final VoidCallback onConfirm;

  /// Draws the item. [isSelected] tells you how it should look.
  final Widget Function(BuildContext context, bool isSelected) builder;

  /// Runs when focus arrives (true) or leaves (false).
  final ValueChanged<bool>? onFocusChange;

  final bool autofocus; // true on the item that starts selected

  @override
  State<NavItem> createState() => _NavItemState();
}

class _NavItemState extends State<NavItem> {
  final focusNode = FocusNode();
  bool isSelected = false;

  @override
  void dispose() {
    focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // onHover runs only when the mouse truly moves, so a list scrolling
    // under a resting cursor will not steal the selection.
    return MouseRegion(
      onHover: (_) => selectOnHover(focusNode),
      child: FocusableActionDetector(
        focusNode: focusNode,
        autofocus: widget.autofocus,
        mouseCursor: SystemMouseCursors.click,
        onFocusChange: widget.onFocusChange,
        // Only this item rebuilds when its highlight changes.
        onShowFocusHighlight: (value) => setState(() => isSelected = value),
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) => widget.onConfirm(),
          ),
        },
        child: GestureDetector(
          onTap: widget.onConfirm,
          child: widget.builder(context, isSelected),
        ),
      ),
    );
  }
}

// An item sets this first, then UnselectOnEmptyHover reads it.
// (Flutter tells the inner widget about a mouse move before the outer one.)
bool _mouseIsOnItem = false;

/// Call this from onHover of anything the mouse should select.
void selectOnHover(FocusNode focusNode) {
  // The innermost item hears the mouse first, and it wins.
  final isInnermost = !_mouseIsOnItem;
  _mouseIsOnItem = true;
  if (!isInnermost || focusNode.hasFocus) return;

  // Do not pull focus away from someone who is typing.
  final focused = FocusManager.instance.primaryFocus?.context;
  if (focused?.findAncestorWidgetOfExactType<EditableText>() != null) return;

  focusNode.requestFocus();
}

/// Wrap the app with this once. Moving over empty space selects nothing.
class UnselectOnEmptyHover extends StatelessWidget {
  const UnselectOnEmptyHover({super.key, required this.child});

  final Widget child;

  void unselect() {
    final focus = FocusManager.instance.primaryFocus;
    if (focus == null || focus is FocusScopeNode) return; // nothing selected

    // Keep the text field active while someone is typing.
    final isTyping =
        focus.context?.findAncestorWidgetOfExactType<EditableText>() != null;
    if (!isTyping) focus.unfocus();
  }

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onHover: (_) {
        if (!_mouseIsOnItem) unselect();
        _mouseIsOnItem = false;
      },
      onExit: (_) => unselect(), // the mouse left the window
      child: child,
    );
  }
}
