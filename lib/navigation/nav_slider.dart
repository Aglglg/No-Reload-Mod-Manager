import 'package:flutter/material.dart';

import 'nav_item.dart';

/// Left/right (arrows, A/D, D-pad) change the value.
/// Up/down (arrows, W/S, D-pad) move to another item.
class NavSlider extends StatefulWidget {
  const NavSlider({
    super.key,
    required this.value,
    required this.onChanged,
    this.divisions,
    this.onChangeEnd,
    this.min = 0,
    this.max = 1,
    this.label,
    this.activeColor,
  });

  final double value;
  final ValueChanged<double> onChanged;
  final ValueChanged<double>? onChangeEnd;
  final double min;
  final double max;
  final int? divisions;
  final String? label;
  final Color? activeColor;

  @override
  State<NavSlider> createState() => _NavSliderState();
}

class _NavSliderState extends State<NavSlider> {
  final focusNode = FocusNode();

  @override
  void dispose() {
    focusNode.dispose();
    super.dispose();
  }

  void changeBy(int steps) {
    // Without divisions, one press moves 5% of the range.
    final range = widget.max - widget.min;
    final divisions = widget.divisions;
    final stepSize = divisions == null ? range * 0.05 : range / divisions;
    final newValue = (widget.value + steps * stepSize)
        .clamp(widget.min, widget.max);
    if (newValue == widget.value) return; // already at the end

    widget.onChanged(newValue);
    widget.onChangeEnd?.call(newValue);
  }

  // Handles WASD and the gamepad.
  void move(DirectionalFocusIntent intent) {
    switch (intent.direction) {
      case TraversalDirection.left:
        changeBy(-1);
      case TraversalDirection.right:
        changeBy(1);
      case TraversalDirection.up:
      case TraversalDirection.down:
        focusNode.focusInDirection(intent.direction);
    }
  }

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onHover: (_) => selectOnHover(focusNode),
      child: Actions(
        actions: {
          DirectionalFocusIntent: CallbackAction<DirectionalFocusIntent>(
            onInvoke: move,
          ),
        },
        // In "directional" mode, Slider leaves the up/down arrows alone.
        child: MediaQuery(
          data: MediaQuery.of(context).copyWith(
            navigationMode: NavigationMode.directional,
          ),
          child: Slider(
            focusNode: focusNode,
            value: widget.value,
            min: widget.min,
            max: widget.max,
            divisions: widget.divisions,
            label: widget.label,
            activeColor: widget.activeColor,
            onChanged: widget.onChanged,
            onChangeEnd: widget.onChangeEnd,
          ),
        ),
      ),
    );
  }
}
