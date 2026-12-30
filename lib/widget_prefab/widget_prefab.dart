import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:no_reload_mod_manager/main.dart';
import 'package:no_reload_mod_manager/navigation/nav_item.dart';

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

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      onChanged: onChanged,
      inputFormatters: inputFormatters,
      maxLines: 1,
      decoration: InputDecoration(
        isDense: true,
        suffixIcon:
            suffixIcon != null
                ? NavItem(
                  onConfirm: () async {
                    if (onSuffixIconClick != null) {
                      onSuffixIconClick!();
                    }
                  },
                  builder:
                      (ctx, isSelected) => Container(
                        width: 50 * sss,
                        color: Colors.transparent,
                        child: Icon(
                          suffixIcon,
                          size: 20 * sss,
                          color:
                              isSelected
                                  ? getAccentColor(ref)
                                  : Color.fromARGB(75, 255, 255, 255),
                        ),
                      ),
                )
                : null,
        labelText: labelText,
        floatingLabelBehavior: FloatingLabelBehavior.always,
        labelStyle: GoogleFonts.inter(
          color: const Color.fromARGB(175, 255, 255, 255),
          fontSize: 14 * sss,
          fontWeight: FontWeight.w500,
        ),
        hintText: hintText,
        hintStyle: GoogleFonts.inter(
          color: const Color.fromARGB(90, 255, 255, 255),
          fontSize: 13 * sss,
          fontWeight: FontWeight.w400,
        ),
        errorText: errorText,
        errorStyle: GoogleFonts.inter(
          color: Colors.red,
          fontSize: 11 * sss,
          fontWeight: FontWeight.w500,
        ),

        border: WidgetStateInputBorder.resolveWith((state) {
          return OutlineInputBorder(
            borderSide: BorderSide(
              color:
                  state.contains(WidgetState.hovered) ||
                          state.contains(WidgetState.focused)
                      ? getAccentColor(ref)
                      : const Color.fromARGB(75, 255, 255, 255),
              width: 1.5 * sss,
            ),
            borderRadius: BorderRadius.circular(25 * sss),
          );
        }),
        contentPadding: EdgeInsets.symmetric(
          horizontal: 25 * sss,
          vertical: 18 * sss,
        ),
      ),
      style: GoogleFonts.inter(
        color: const Color.fromARGB(255, 255, 255, 255),
        fontSize: 13 * sss,
        fontWeight: FontWeight.normal,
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
  });
  final String title;
  final double sss;
  final WidgetRef ref;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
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
          style: GoogleFonts.inter(
            fontSize: 13 * sss,
            fontWeight: FontWeight.w500,
            color: Colors.white,
          ),
        ),
      ),
    );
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
        labelStyle: GoogleFonts.inter(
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
    return GoogleFonts.inter(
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
