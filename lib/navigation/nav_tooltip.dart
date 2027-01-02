import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Where the tooltip sits, seen from its widget.
enum TooltipSide { top, bottom, left, right }

// Styles (sizes are for sss = 1, and get multiplied by it)
const _blur = 10.0;
const _background = Color.fromARGB(50, 0, 0, 0);
const _borderColor = Color.fromARGB(50, 255, 255, 255);
const _borderWidth = 1.5;
const _radius = BorderRadius.all(Radius.circular(10));
const _textPadding = EdgeInsets.symmetric(horizontal: 12, vertical: 12);
const _maxTextWidth = 330.0;
const _arrowWidth = 12.0;
const _arrowLength = 6.0;
const _gap = 6.0; // between the arrow tip and the widget
const _screenMargin = 8.0;
const _fontSize = 11.0;
final _textStyle = GoogleFonts.outfit(
  color: const Color.fromARGB(175, 255, 255, 255),
);

/// The room the arrow needs: on the edge that faces the widget.
EdgeInsets _arrowSpace(TooltipSide side, double sss) {
  final length = _arrowLength * sss;
  return switch (side) {
    TooltipSide.top => EdgeInsets.only(bottom: length),
    TooltipSide.bottom => EdgeInsets.only(top: length),
    TooltipSide.left => EdgeInsets.only(right: length),
    TooltipSide.right => EdgeInsets.only(left: length),
  };
}

/// A frosted glass tooltip, shown on mouse hover and when selected.
class NavTooltip extends StatefulWidget {
  const NavTooltip({
    super.key,
    required this.message,
    required this.child,
    required this.sss,
    this.side = TooltipSide.bottom,
  });

  final String message;
  final Widget child;
  final TooltipSide side;
  final double sss;

  @override
  State<NavTooltip> createState() => _NavTooltipState();
}

class _NavTooltipState extends State<NavTooltip> {
  final portal = OverlayPortalController();
  bool isSelected = false;
  bool isHovered = false;

  bool get shouldShow => isSelected || isHovered;

  void update() {
    if (!shouldShow) {
      portal.hide();
      return;
    }

    // Wait one frame, so a freshly scrolled item is in its final place.
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        if (mounted && shouldShow) portal.show();
      })
      ..ensureVisualUpdate();
  }

  void setSelected(bool value) {
    isSelected = value;
    update();
  }

  void setHovered(bool value) {
    if (isHovered == value) return;
    isHovered = value;
    update();
  }

  @override
  Widget build(BuildContext context) {
    return OverlayPortal(
      controller: portal,
      overlayChildBuilder: buildTooltip,
      // This Focus only listens. It can never be selected itself.
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onFocusChange: setSelected,
        child: MouseRegion(
          onHover: (_) => setHovered(true),
          onExit: (_) => setHovered(false),
          child: widget.child,
        ),
      ),
    );
  }

  Widget buildTooltip(BuildContext overlayContext) {
    // 1. Where is the widget on the screen?
    final item = context.findRenderObject() as RenderBox;
    final screen = Overlay.of(context).context.findRenderObject() as RenderBox;
    final target =
        item.localToGlobal(Offset.zero, ancestor: screen) & item.size;

    // 2. How big will the bubble be?
    final sss = widget.sss;
    final gap = _gap * sss;
    final style = DefaultTextStyle.of(
      overlayContext,
    ).style.merge(_textStyle).copyWith(fontSize: _fontSize * sss);
    final textSize = measureText(overlayContext, style);
    final padding = _textPadding * sss + _arrowSpace(widget.side, sss);
    final size = padding.inflateSize(textSize);

    // 3. Use the wanted side, or the opposite one if there is no room.
    final side = pickSide(target, size, screen.size);

    // 4. Place it, without leaving the screen.
    final wanted = switch (side) {
      TooltipSide.top => Offset(
        target.center.dx - size.width / 2,
        target.top - gap - size.height,
      ),
      TooltipSide.bottom => Offset(
        target.center.dx - size.width / 2,
        target.bottom + gap,
      ),
      TooltipSide.left => Offset(
        target.left - gap - size.width,
        target.center.dy - size.height / 2,
      ),
      TooltipSide.right => Offset(
        target.right + gap,
        target.center.dy - size.height / 2,
      ),
    };
    final position = Offset(
      keepInside(wanted.dx, screen.size.width - size.width),
      keepInside(wanted.dy, screen.size.height - size.height),
    );

    // 5. The arrow keeps pointing at the widget, even if the bubble moved.
    final isAboveOrBelow =
        side == TooltipSide.top || side == TooltipSide.bottom;
    final arrowAt =
        isAboveOrBelow
            ? target.center.dx - position.dx
            : target.center.dy - position.dy;

    return Positioned(
      left: position.dx,
      top: position.dy,
      child: IgnorePointer(
        child: buildBubble(_BubbleShape(side, arrowAt, sss), style),
      ),
    );
  }

  Size measureText(BuildContext context, TextStyle style) {
    final painter = TextPainter(
      text: TextSpan(text: widget.message, style: style),
      textAlign: TextAlign.center,
      textDirection: Directionality.of(context),
      locale: Localizations.maybeLocaleOf(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout(maxWidth: _maxTextWidth * widget.sss);

    final size = Size(
      painter.width.ceilToDouble(),
      painter.height.ceilToDouble(),
    );
    painter.dispose();
    return size;
  }

  TooltipSide pickSide(Rect target, Size size, Size screen) {
    final gap = _gap * widget.sss;
    final hasRoom = switch (widget.side) {
      TooltipSide.top => target.top >= size.height + gap,
      TooltipSide.bottom => screen.height - target.bottom >= size.height + gap,
      TooltipSide.left => target.left >= size.width + gap,
      TooltipSide.right => screen.width - target.right >= size.width + gap,
    };
    if (hasRoom) return widget.side;

    return switch (widget.side) {
      TooltipSide.top => TooltipSide.bottom,
      TooltipSide.bottom => TooltipSide.top,
      TooltipSide.left => TooltipSide.right,
      TooltipSide.right => TooltipSide.left,
    };
  }

  double keepInside(double value, double end) {
    final margin = _screenMargin * widget.sss;
    return value.clamp(margin, math.max(margin, end - margin));
  }

  Widget buildBubble(_BubbleShape shape, TextStyle style) {
    final padding =
        _textPadding * shape.sss + _arrowSpace(shape.side, shape.sss);

    // Only limit the width. The bubble grows to fit its text.
    final maxWidth = _maxTextWidth * shape.sss + padding.horizontal;

    // t goes from 0 to 1 when the tooltip appears.
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 150),
      curve: Curves.easeOut,
      builder:
          (context, t, _) => Transform.scale(
            scale: 0.92 + 0.08 * t,
            child: ClipPath(
              clipper: ShapeBorderClipper(shape: shape), // blur only inside
              child: BackdropFilter(
                blendMode: BlendMode.src,
                filter: ImageFilter.blur(sigmaX: _blur * t, sigmaY: _blur * t),
                child: Container(
                  constraints: BoxConstraints(maxWidth: maxWidth),
                  padding: padding,
                  decoration: ShapeDecoration(color: _background, shape: shape),
                  child: Opacity(
                    opacity: t,
                    child: Text(
                      widget.message,
                      style: style,
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              ),
            ),
          ),
    );
  }
}

/// A rounded box and its arrow, drawn as one outline.
class _BubbleShape extends ShapeBorder {
  const _BubbleShape(this.side, this.arrowAt, this.sss);

  final TooltipSide side;
  final double arrowAt; // how far along the edge the arrow points
  final double sss;

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) {
    final body = _arrowSpace(side, sss).deflateRect(rect);
    final half = _arrowWidth / 2 * sss;
    final radius = _radius * sss;

    // Keep the arrow away from the round corners.
    final isAboveOrBelow =
        side == TooltipSide.top || side == TooltipSide.bottom;
    final length = isAboveOrBelow ? body.width : body.height;
    final inset = radius.topLeft.x + half;
    final at =
        length < inset * 2 ? length / 2 : arrowAt.clamp(inset, length - inset);

    final x = rect.left + at;
    final y = rect.top + at;

    // Three corners: base, tip, base.
    final arrow = switch (side) {
      TooltipSide.top => [
        Offset(x - half, body.bottom - 1),
        Offset(x, rect.bottom),
        Offset(x + half, body.bottom - 1),
      ],
      TooltipSide.bottom => [
        Offset(x - half, body.top + 1),
        Offset(x, rect.top),
        Offset(x + half, body.top + 1),
      ],
      TooltipSide.left => [
        Offset(body.right - 1, y - half),
        Offset(rect.right, y),
        Offset(body.right - 1, y + half),
      ],
      TooltipSide.right => [
        Offset(body.left + 1, y - half),
        Offset(rect.left, y),
        Offset(body.left + 1, y + half),
      ],
    };

    return Path.combine(
      PathOperation.union,
      Path()..addRRect(radius.toRRect(body)),
      Path()..addPolygon(arrow, true),
    );
  }

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    final border =
        Paint()
          ..style = PaintingStyle.stroke
          // Doubled, because the outer half gets clipped away.
          ..strokeWidth = _borderWidth * 2 * sss
          ..color = _borderColor;

    canvas.drawPath(getOuterPath(rect), border);
  }

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      getOuterPath(rect);

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.zero;

  @override
  ShapeBorder scale(double t) => this;
}
