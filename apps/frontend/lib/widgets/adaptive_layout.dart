import 'dart:math' as math;

import 'package:flutter/material.dart';

enum LayoutWidth {
  compact,
  medium,
  expanded;

  static LayoutWidth of(double width) => width < 600
      ? compact
      : width < 1024
      ? medium
      : expanded;
}

/// Constrains presentation without replacing the screen's state or controllers.
class AdaptiveContent extends StatelessWidget {
  static const listWidth = 1120.0;
  static const readerWidth = 960.0;
  static const formWidth = 800.0;

  final Widget child;
  final double maxWidth;
  const AdaptiveContent({
    super.key,
    required this.child,
    this.maxWidth = listWidth,
  });

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    bottom: false,
    child: Align(
      alignment: Alignment.topCenter,
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: SizedBox(width: double.infinity, child: child),
      ),
    ),
  );
}

bool splitReaderFits(double width, TextScaler scaler) {
  final scale = scaler.scale(14) / 14;
  return width >= 1024 &&
      width >= math.max(280, 280 * scale) + math.max(600, 600 * scale) + 40;
}

/// Stable children keep their controllers and selection while panels reflow.
class ReaderPanes extends StatelessWidget {
  final bool wide, showingLetter;
  final Widget list, letter;
  const ReaderPanes({
    super.key,
    required this.wide,
    required this.showingLetter,
    required this.list,
    required this.letter,
  });

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth;
      final listWidth = wide ? (width * .32).clamp(280.0, 420.0) : width;
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Offstage(
            offstage: !wide && showingLetter,
            child: SizedBox(width: listWidth, child: list),
          ),
          SizedBox(width: wide ? 1 : 0, child: const VerticalDivider(width: 1)),
          Offstage(
            offstage: !wide && !showingLetter,
            child: SizedBox(
              width: wide ? width - listWidth - 1 : width,
              child: AdaptiveContent(
                maxWidth: AdaptiveContent.readerWidth,
                child: letter,
              ),
            ),
          ),
        ],
      );
    },
  );
}
