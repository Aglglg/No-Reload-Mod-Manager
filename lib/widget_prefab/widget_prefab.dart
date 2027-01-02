import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:no_reload_mod_manager/main.dart';
import 'package:no_reload_mod_manager/navigation/nav_item.dart';
import 'package:no_reload_mod_manager/navigation/nav_text_field.dart';
import 'package:no_reload_mod_manager/navigation/nav_tooltip.dart';
import 'package:url_launcher/url_launcher.dart';

class StylizedTextField extends StatelessWidget {
  const StylizedTextField({
    super.key,
    required this.ref,
    required this.sss,
    this.controller,
    this.labelText,
    this.hintText,
    this.errorText,
    this.suffixIcon,
    this.onSuffixIconClick,
    this.onChanged,
    this.inputFormatters,
    this.tooltipMessage,
  });

  final WidgetRef ref;
  final double sss;
  final TextEditingController? controller;
  final String? labelText;
  final String? hintText;
  final String? errorText;
  final IconData? suffixIcon;
  final Function()? onSuffixIconClick;
  final Function(String)? onChanged;
  final List<TextInputFormatter>? inputFormatters;
  final String? tooltipMessage;
  static const _white = Color.fromARGB(255, 255, 255, 255);
  static const _fadedWhite = Color.fromARGB(75, 255, 255, 255);

  @override
  Widget build(BuildContext context) {
    return tooltipMessage == null
        ? _widget()
        : NavTooltip(message: tooltipMessage!, sss: sss, child: _widget());
  }

  Widget _widget() {
    return NavTextField(
      controller: controller,
      onChanged: onChanged,
      inputFormatters: inputFormatters,
      style: GoogleFonts.outfit(color: _white, fontSize: 13 * sss),
      decorationBuilder: buildDecoration,
    );
  }

  InputDecoration buildDecoration(bool isSelected) {
    return InputDecoration(
      isDense: true,
      suffixIcon: suffixIcon == null ? null : buildSuffixIcon(),
      labelText: labelText,
      floatingLabelBehavior: FloatingLabelBehavior.always,
      labelStyle: GoogleFonts.outfit(
        color: const Color.fromARGB(175, 255, 255, 255),
        fontSize: 14 * sss,
        fontWeight: FontWeight.w500,
      ),
      hintText: hintText,
      hintStyle: GoogleFonts.outfit(
        color: const Color.fromARGB(90, 255, 255, 255),
        fontSize: 13 * sss,
        fontWeight: FontWeight.w400,
      ),
      errorText: errorText,
      errorStyle: GoogleFonts.outfit(
        color: Colors.red,
        fontSize: 11 * sss,
        fontWeight: FontWeight.w500,
      ),
      // Plain borders, so Flutter can see when the color changes.
      border: buildBorder(isSelected),
      enabledBorder: buildBorder(isSelected),
      errorBorder: buildBorder(isSelected),
      focusedBorder: buildBorder(true),
      focusedErrorBorder: buildBorder(true),
      contentPadding: EdgeInsets.symmetric(
        horizontal: 25 * sss,
        vertical: 18 * sss,
      ),
    );
  }

  OutlineInputBorder buildBorder(bool isBlue) {
    return OutlineInputBorder(
      borderSide: BorderSide(
        color: isBlue ? getAccentColor(ref) : _fadedWhite,
        width: 1.5 * sss,
      ),
      borderRadius: BorderRadius.circular(25 * sss),
    );
  }

  Widget buildSuffixIcon() {
    return NavItem(
      onConfirm: () => onSuffixIconClick?.call(),
      builder:
          (context, isSelected) => Container(
            width: 50 * sss,
            color: Colors.transparent, // makes the whole area clickable
            child: Icon(
              suffixIcon,
              size: 20 * sss,
              color: isSelected ? getAccentColor(ref) : _fadedWhite,
            ),
          ),
    );
  }
}

class StylizedElevatedButton extends StatelessWidget {
  const StylizedElevatedButton({
    super.key,
    required this.title,
    this.onPressed,
    required this.sss,
    required this.ref,
    this.tooltipMessage,
  });
  final String title;
  final double sss;
  final WidgetRef ref;
  final VoidCallback? onPressed;
  final String? tooltipMessage;

  Widget _widget() {
    return ElevatedButton(
      onPressed: onPressed,
      style: ElevatedButton.styleFrom(
        elevation: 0,
        overlayColor: getAccentColor(ref),
      ).copyWith(
        backgroundColor: WidgetStateProperty.resolveWith((states) {
          final isHighlighted =
              states.contains(WidgetState.hovered) ||
              states.contains(WidgetState.focused);

          if (isHighlighted) {
            return getAccentColor(ref, alpha: 127);
          }

          return const Color.fromARGB(75, 255, 255, 255);
        }),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: 12 * sss),
        child: Text(
          title,
          textAlign: TextAlign.center,
          style: GoogleFonts.outfit(
            fontSize: 13 * sss,
            fontWeight: FontWeight.w500,
            color: Colors.white,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return tooltipMessage == null
        ? _widget()
        : NavTooltip(message: tooltipMessage!, sss: sss, child: _widget());
  }
}

enum BorderType { solid, dashed, dotted }

class StylizedLabeledBox extends StatelessWidget {
  const StylizedLabeledBox({
    super.key,
    required this.title,
    required this.child,
    required this.sss,
    this.borderType = BorderType.solid,
    this.padding,
  });

  final String title;
  final Widget child;
  final double sss;
  final BorderType borderType;
  final EdgeInsetsGeometry? padding;

  OutlineInputBorder _buildBorder() {
    final side = BorderSide(
      color: const Color.fromARGB(75, 255, 255, 255),
      width: 1.5 * sss,
    );
    final radius = BorderRadius.circular(10 * sss);

    return switch (borderType) {
      BorderType.solid => OutlineInputBorder(
        borderSide: side,
        borderRadius: radius,
      ),
      BorderType.dashed => DashedInputBorder(
        borderSide: side,
        borderRadius: radius,
        dashLength: 6 * sss,
        spaceLength: 5 * sss,
      ),
      BorderType.dotted => DashedInputBorder(
        borderSide: side,
        borderRadius: radius,
        dashLength: 0.1, // tiny dash + round tip = dot
        spaceLength: 5 * sss,
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    return InputDecorator(
      decoration: InputDecoration(
        isDense: true,
        labelText: title,
        floatingLabelBehavior: FloatingLabelBehavior.always,
        labelStyle: GoogleFonts.outfit(
          color: const Color.fromARGB(175, 255, 255, 255),
          fontSize: 14 * sss,
          fontWeight: FontWeight.w500,
        ),
        border: WidgetStateInputBorder.resolveWith((_) => _buildBorder()),
        contentPadding:
            padding ??
            EdgeInsets.symmetric(horizontal: 25 * sss, vertical: 18 * sss),
      ),
      child: child,
    );
  }
}

class DashedInputBorder extends OutlineInputBorder {
  const DashedInputBorder({
    required this.dashLength,
    required this.spaceLength,
    super.borderSide,
    super.borderRadius,
    super.gapPadding,
  });

  final double dashLength;
  final double spaceLength;

  @override
  void paint(
    Canvas canvas,
    Rect rect, {
    double? gapStart,
    double gapExtent = 0,
    double gapPercentage = 0,
    TextDirection? textDirection,
  }) {
    canvas.save();

    // 1. Forbid drawing where the title lives
    if (gapStart != null && gapExtent > 0 && gapPercentage > 0) {
      final gapWidth = (gapExtent + gapPadding * 2) * gapPercentage;
      final gapLeft =
          textDirection == TextDirection.rtl
              ? gapStart + gapPadding - gapWidth
              : gapStart - gapPadding;

      final titleArea = Rect.fromLTWH(
        rect.left + gapLeft,
        rect.top - borderSide.width,
        gapWidth,
        borderSide.width * 3,
      );
      canvas.clipRect(titleArea, clipOp: ClipOp.difference);
    }

    // 2. Cut the outline into dashes
    final outline =
        Path()
          ..addRRect(borderRadius.toRRect(rect).deflate(borderSide.width / 2));
    final dashes = Path();

    for (final line in outline.computeMetrics()) {
      for (
        double start = 0;
        start < line.length;
        start += dashLength + spaceLength
      ) {
        dashes.addPath(
          line.extractPath(start, start + dashLength),
          Offset.zero,
        );
      }
    }

    // 3. Draw them all at once
    canvas.drawPath(dashes, borderSide.toPaint()..strokeCap = StrokeCap.round);
    canvas.restore();
  }

  // The methods below stop Flutter from turning it back into a solid border

  @override
  DashedInputBorder copyWith({
    BorderSide? borderSide,
    BorderRadius? borderRadius,
    double? gapPadding,
  }) {
    return DashedInputBorder(
      dashLength: dashLength,
      spaceLength: spaceLength,
      borderSide: borderSide ?? this.borderSide,
      borderRadius: borderRadius ?? this.borderRadius,
      gapPadding: gapPadding ?? this.gapPadding,
    );
  }

  @override
  ShapeBorder? lerpFrom(ShapeBorder? a, double t) =>
      a is DashedInputBorder ? this : super.lerpFrom(a, t);

  @override
  ShapeBorder? lerpTo(ShapeBorder? b, double t) =>
      b is DashedInputBorder ? b : super.lerpTo(b, t);

  @override
  bool operator ==(Object other) =>
      super == other &&
      other is DashedInputBorder &&
      other.dashLength == dashLength &&
      other.spaceLength == spaceLength;

  @override
  int get hashCode => Object.hash(super.hashCode, dashLength, spaceLength);
}

class StylizedDropdown extends StatefulWidget {
  const StylizedDropdown({
    super.key,
    required this.ref,
    required this.sss,
    required this.items,
    required this.onChanged,
    this.selectedItem,
    this.labelText,
    this.hintText,
    this.errorText,
  });

  final WidgetRef ref;
  final double sss;
  final List<String> items;
  final ValueChanged<String?> onChanged;
  final String? selectedItem; // null shows the hint
  final String? labelText;
  final String? hintText;
  final String? errorText;

  @override
  State<StylizedDropdown> createState() => _StylizedDropdownState();
}

class _StylizedDropdownState extends State<StylizedDropdown> {
  bool isHovered = false;

  TextStyle _textStyle(
    double size,
    int alpha, [
    FontWeight weight = FontWeight.w400,
  ]) {
    return GoogleFonts.outfit(
      color: Color.fromARGB(alpha, 255, 255, 255),
      fontSize: size * widget.sss,
      fontWeight: weight,
    );
  }

  @override
  Widget build(BuildContext context) {
    final scale = widget.sss;

    return MouseRegion(
      onEnter: (_) => setState(() => isHovered = true),
      onExit: (_) => setState(() => isHovered = false),
      // Only listens, so we know when the dropdown inside has focus
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        child: Builder(
          builder:
              (context) => InputDecorator(
                isHovering: isHovered,
                isFocused: Focus.of(context).hasFocus,
                decoration: _decoration(),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: widget.selectedItem,
                    onChanged: widget.onChanged,
                    isDense: true,
                    isExpanded: true,
                    iconSize: 20 * scale,
                    iconEnabledColor: const Color.fromARGB(75, 255, 255, 255),
                    focusColor: Colors.transparent,
                    dropdownColor: const Color.fromARGB(255, 30, 30, 30),
                    borderRadius: BorderRadius.circular(15 * scale),
                    style: _textStyle(13, 255),
                    hint: Text(
                      widget.hintText ?? '',
                      style: _textStyle(13, 90),
                    ),
                    items: [
                      for (final item in widget.items)
                        DropdownMenuItem(value: item, child: Text(item)),
                    ],
                  ),
                ),
              ),
        ),
      ),
    );
  }

  InputDecoration _decoration() {
    final scale = widget.sss;

    return InputDecoration(
      isDense: true,
      labelText: widget.labelText,
      floatingLabelBehavior: FloatingLabelBehavior.always,
      labelStyle: _textStyle(14, 175, FontWeight.w500),
      errorText: widget.errorText,
      errorStyle: _textStyle(
        11,
        255,
        FontWeight.w500,
      ).copyWith(color: Colors.red),
      border: WidgetStateInputBorder.resolveWith((state) {
        final isActive =
            state.contains(WidgetState.hovered) ||
            state.contains(WidgetState.focused);

        return OutlineInputBorder(
          borderSide: BorderSide(
            color:
                isActive
                    ? getAccentColor(widget.ref)
                    : const Color.fromARGB(75, 255, 255, 255),
            width: 1.5 * scale,
          ),
          borderRadius: BorderRadius.circular(25 * scale),
        );
      }),
      contentPadding: EdgeInsets.symmetric(
        horizontal: 25 * scale,
        vertical: 16 * scale,
      ),
    );
  }
}

class StylizedNetworkImageButtonLaunchUrl extends StatelessWidget {
  const StylizedNetworkImageButtonLaunchUrl({
    super.key,
    required this.linkToBeLaunched,
    required this.linkImage,
    required this.linkImageFocused,
    required this.sss,
    this.tooltipMessage,
  });
  final String linkToBeLaunched;
  final String linkImage;
  final String linkImageFocused;
  final double sss;
  final String? tooltipMessage;

  Future<void> _launchUrl() async {
    try {
      if (!await launchUrl(Uri.parse(linkToBeLaunched))) {}
    } catch (_) {}
  }

  Widget _widget() {
    return NavItem(
      onConfirm: _launchUrl,
      builder: (ctx, isSelected) {
        return Image.network(
          isSelected ? linkImageFocused : linkImage,
          height: 25 * sss,
          errorBuilder: (context, error, stackTrace) {
            return const Icon(Icons.error);
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return tooltipMessage == null
        ? _widget()
        : NavTooltip(message: tooltipMessage!, sss: sss, child: _widget());
  }
}

/// Fades in and rises into place, a little later than the item before it.
class EntranceItem extends StatelessWidget {
  const EntranceItem({
    super.key,
    required this.index,
    required this.controller,
    required this.child,
  });

  final int index;
  final AnimationController controller;
  final Widget child;

  // These are parts of the whole clock: 0.0 is the start, 1.0 is the end.
  static const _delayPerItem = 0.02;
  static const _itemLength = 0.3;
  static const _startOffset = 25.0; // pixels below its real place

  @override
  Widget build(BuildContext context) {
    // Later items share the last slot, so none starts too late.
    final start = math.min(index * _delayPerItem, 1 - _itemLength);

    // Goes from 0 to 1 during this item's own slice of time.
    final progress = controller.drive(
      CurveTween(
        curve: Interval(start, start + _itemLength, curve: Curves.easeOutQuart),
      ),
    );

    return FadeTransition(
      opacity: progress,
      child: AnimatedBuilder(
        animation: progress,
        child: child, // built once, then only moved
        builder:
            (context, child) => Transform.translate(
              offset: Offset(0, _startOffset * (1 - progress.value)),
              child: child,
            ),
      ),
    );
  }
}
