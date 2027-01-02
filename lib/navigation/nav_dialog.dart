import 'dart:ui';

import 'package:bitsdojo_window/bitsdojo_window.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

// Styles, matching the tooltip (sizes are multiplied by sss)
const _blur = 10.0;
const _background = Color.fromARGB(75, 0, 0, 0);
const _borderColor = Color.fromARGB(50, 255, 255, 255);
const _borderWidth = 1.5;
const _cornerRadius = 10.0;
const _padding = 22.0;
const _maxWidth = 420.0;

/// A frosted glass dialog. Use it inside showDialog.
class NavDialog extends StatelessWidget {
  const NavDialog({
    super.key,
    required this.sss,
    required this.title,
    required this.content,
    this.actions = const [],
    this.canClose = true,
  });

  final double sss;
  final String title;
  final Widget content;
  final List<Widget> actions; // your buttons, shown at the bottom right
  final bool canClose; // false: "back" is refused

  @override
  Widget build(BuildContext context) {
    final corners = BorderRadius.circular(_cornerRadius * sss);

    return PopScope(
      canPop: canClose,
      child: Stack(
        children: [
          MoveWindow(onDoubleTap: () {}),
          Dialog(
            backgroundColor: Colors.transparent,
            elevation: 0,
            insetPadding: EdgeInsets.all(50 * sss),
            child: ClipRRect(
              borderRadius: corners, // keeps the blur inside the box
              child: BackdropFilter(
                blendMode: BlendMode.src,
                filter: ImageFilter.blur(sigmaX: _blur, sigmaY: _blur),
                child: Container(
                  constraints: BoxConstraints(maxWidth: _maxWidth * sss),
                  padding: EdgeInsets.all(_padding * sss),
                  decoration: BoxDecoration(
                    color: _background,
                    borderRadius: corners,
                    border: Border.all(
                      color: _borderColor,
                      width: _borderWidth * sss,
                    ),
                  ),
                  child: buildBody(),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget buildBody() {
    return Column(
      mainAxisSize: MainAxisSize.min, // only as tall as needed
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: GoogleFonts.outfit(
            color: Colors.white,
            fontSize: 15 * sss,
            fontWeight: FontWeight.w600,
          ),
        ),
        SizedBox(height: 14 * sss),

        // Long content scrolls instead of overflowing.
        Flexible(
          child: SingleChildScrollView(
            child: DefaultTextStyle.merge(
              style: GoogleFonts.outfit(
                color: const Color.fromARGB(175, 255, 255, 255),
                fontSize: 12 * sss,
              ),
              child: content,
            ),
          ),
        ),

        if (actions.isNotEmpty) ...[
          SizedBox(height: 20 * sss),
          Align(
            alignment: Alignment.centerRight,
            child: Wrap(spacing: 10 * sss, children: actions),
          ),
        ],
      ],
    );
  }
}
