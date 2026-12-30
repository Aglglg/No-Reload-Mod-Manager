import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// "Go back". Any widget can answer it in its own way.
class BackIntent extends Intent {
  const BackIntent();
}

const _moveUp = DirectionalFocusIntent(TraversalDirection.up);
const _moveDown = DirectionalFocusIntent(TraversalDirection.down);
const _moveLeft = DirectionalFocusIntent(TraversalDirection.left);
const _moveRight = DirectionalFocusIntent(TraversalDirection.right);
const _confirm = ActivateIntent();
const _back = BackIntent();

/// Every key lives here. Change controls in this one place.
const Map<ShortcutActivator, Intent> navKeys = {
  // Move
  SingleActivator(LogicalKeyboardKey.keyW): _moveUp,
  SingleActivator(LogicalKeyboardKey.keyS): _moveDown,
  SingleActivator(LogicalKeyboardKey.keyA): _moveLeft,
  SingleActivator(LogicalKeyboardKey.keyD): _moveRight,
  SingleActivator(LogicalKeyboardKey.arrowUp): _moveUp,
  SingleActivator(LogicalKeyboardKey.arrowDown): _moveDown,
  SingleActivator(LogicalKeyboardKey.arrowLeft): _moveLeft,
  SingleActivator(LogicalKeyboardKey.arrowRight): _moveRight,

  // Confirm (holding the key fires only once)
  SingleActivator(LogicalKeyboardKey.keyF, includeRepeats: false): _confirm,
  SingleActivator(LogicalKeyboardKey.space, includeRepeats: false): _confirm,
  SingleActivator(LogicalKeyboardKey.enter, includeRepeats: false): _confirm,
  SingleActivator(LogicalKeyboardKey.numpadEnter, includeRepeats: false):
      _confirm,

  // Back
  SingleActivator(LogicalKeyboardKey.escape, includeRepeats: false): _back,
  SingleActivator(LogicalKeyboardKey.backspace, includeRepeats: false): _back,
};

/// Steps aside while the user types, so W, A, S, D, F stay letters.
class _NavShortcutManager extends ShortcutManager {
  _NavShortcutManager() : super(shortcuts: navKeys);

  @override
  KeyEventResult handleKeypress(BuildContext context, KeyEvent event) {
    final focus = FocusManager.instance.primaryFocus;
    final isTyping =
        focus?.context?.findAncestorWidgetOfExactType<EditableText>() != null;

    if (!isTyping) return super.handleKeypress(context, event);

    // While typing, Escape only leaves the text field.
    if (event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.escape) {
      focus?.unfocus(disposition: UnfocusDisposition.previouslyFocusedChild);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }
}

/// Wrap the whole app with this once.
class KeyboardNav extends StatefulWidget {
  const KeyboardNav({
    super.key,
    required this.navigatorKey,
    required this.child,
    this.onBack,
  });

  final GlobalKey<NavigatorState> navigatorKey;
  final Widget child;

  /// Your own "back", used when no dialog or page is open.
  final VoidCallback? onBack;

  @override
  State<KeyboardNav> createState() => _KeyboardNavState();
}

class _KeyboardNavState extends State<KeyboardNav> {
  final _shortcutManager = _NavShortcutManager();

  void _goBack() {
    final navigator = widget.navigatorKey.currentState;

    if (navigator != null && navigator.canPop()) {
      navigator.maybePop(); // close the open dialog first
    } else {
      widget.onBack?.call();
    }
  }

  // Sends the same wish as the keys, so local overrides hear it too.
  void _onMouseDown(PointerDownEvent event) {
    if (event.buttons & kBackMouseButton == 0) return;

    final focused = FocusManager.instance.primaryFocus?.context;
    if (focused != null) Actions.maybeInvoke(focused, const BackIntent());
  }

  @override
  void dispose() {
    _shortcutManager.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: _onMouseDown,
      child: Actions(
        actions: {
          BackIntent: CallbackAction<BackIntent>(onInvoke: (_) => _goBack()),
        },
        child: Shortcuts.manager(
          manager: _shortcutManager,
          child: widget.child,
        ),
      ),
    );
  }
}
