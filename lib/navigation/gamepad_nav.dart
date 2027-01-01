import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:gamepads/gamepads.dart';

import 'keyboard_nav.dart';

/// A = confirm, B = back, D-pad or left stick = move.
class GamepadNav extends StatefulWidget {
  const GamepadNav({super.key, required this.child});

  final Widget child;

  @override
  State<GamepadNav> createState() => _GamepadNavState();
}

class _GamepadNavState extends State<GamepadNav> {
  // Two limits, so a shaky stick does not flicker on and off.
  static const _stickPushed = 0.6;
  static const _stickReleased = 0.4;

  // Holding a direction: wait a little, then keep moving.
  static const _waitBeforeRepeat = Duration(milliseconds: 400);
  static const _repeatEvery = Duration(milliseconds: 120);

  late final StreamSubscription _inputListener;
  late final StreamSubscription _unplugListener;

  double _stickX = 0;
  double _stickY = 0;
  TraversalDirection? _stickDirection;
  TraversalDirection? _heldDirection;
  Timer? _repeatTimer;

  @override
  void initState() {
    super.initState();
    _inputListener = Gamepads.normalizedEvents.listen(_onInput);
    // An unplugged gamepad never says "released", so stop for it.
    _unplugListener = Gamepads.onDisconnected.listen((_) => _stopMoving());
  }

  @override
  void dispose() {
    _inputListener.cancel();
    _unplugListener.cancel();
    _stopMoving();
    super.dispose();
  }

  void _onInput(NormalizedGamepadEvent event) {
    final isPressed = event.value != 0;

    switch (event.button) {
      case GamepadButton.a:
        if (isPressed) _send(const ActivateIntent());
      case GamepadButton.b:
        if (isPressed) _goBack();
      case GamepadButton.dpadUp:
        _onDpad(TraversalDirection.up, isPressed);
      case GamepadButton.dpadDown:
        _onDpad(TraversalDirection.down, isPressed);
      case GamepadButton.dpadLeft:
        _onDpad(TraversalDirection.left, isPressed);
      case GamepadButton.dpadRight:
        _onDpad(TraversalDirection.right, isPressed);
      default:
        break;
    }

    switch (event.axis) {
      case GamepadAxis.leftStickX:
        _stickX = event.value;
        _onStickMoved();
      case GamepadAxis.leftStickY:
        _stickY = event.value;
        _onStickMoved();
      default:
        break;
    }
  }

  void _onDpad(TraversalDirection direction, bool isPressed) {
    if (isPressed) {
      _startMoving(direction);
    } else if (_heldDirection == direction) {
      _stopMoving();
    }
  }

  void _onStickMoved() {
    final isHorizontal = _stickX.abs() > _stickY.abs();
    final strength = isHorizontal ? _stickX.abs() : _stickY.abs();
    final limit = _stickDirection == null ? _stickPushed : _stickReleased;

    TraversalDirection? direction;
    if (strength > limit) {
      if (isHorizontal) {
        direction =
            _stickX > 0 ? TraversalDirection.right : TraversalDirection.left;
      } else {
        direction =
            _stickY > 0 ? TraversalDirection.up : TraversalDirection.down;
      }
    }

    if (direction == _stickDirection) return; // nothing new
    final oldDirection = _stickDirection;
    _stickDirection = direction;

    if (direction != null) {
      _startMoving(direction);
    } else if (_heldDirection == oldDirection) {
      _stopMoving();
    }
  }

  void _startMoving(TraversalDirection direction) {
    _stopMoving();
    _heldDirection = direction;
    _move(direction);
    _repeatTimer = Timer(_waitBeforeRepeat, () {
      _repeatTimer = Timer.periodic(_repeatEvery, (_) => _move(direction));
    });
  }

  void _stopMoving() {
    _repeatTimer?.cancel();
    _heldDirection = null;
  }

  void _move(TraversalDirection direction) {
    // false: a gamepad cannot type, so it may leave text fields.
    _send(DirectionalFocusIntent(direction, ignoreTextFields: false));
  }

  void _goBack() {
    final focus = FocusManager.instance.primaryFocus;
    final isTyping =
        focus?.context?.findAncestorWidgetOfExactType<EditableText>() != null;

    if (isTyping) {
      focus?.unfocus(disposition: UnfocusDisposition.previouslyFocusedChild);
    } else {
      _send(const BackIntent());
    }
  }

  /// Hands the wish to whichever widget has focus.
  void _send(Intent intent) {
    // Ignore the gamepad while the app is in the background.
    final appState = WidgetsBinding.instance.lifecycleState;
    if (appState != null && appState != AppLifecycleState.resumed) return;

    // Keep the highlight visible, even after touch input.
    FocusManager.instance.highlightStrategy =
        FocusHighlightStrategy.alwaysTraditional;

    final context = FocusManager.instance.primaryFocus?.context;
    if (context != null) Actions.maybeInvoke(context, intent);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
