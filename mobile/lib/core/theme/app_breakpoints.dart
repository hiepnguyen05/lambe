import 'package:flutter/material.dart';

/// Responsive breakpoints and layout sizing helpers shared across mobile screens.
class AppBreakpoints {
  AppBreakpoints._();

  static const double compactMaxWidth = 360;
  static const double tabletMinWidth = 600;

  static bool isCompactWidth(double width) => width < compactMaxWidth;
  static bool isTabletWidth(double width) => width >= tabletMinWidth;

  static bool isCompact(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final largeText = MediaQuery.textScalerOf(context).scale(16) > 21;
    return isCompactWidth(width) || largeText;
  }

  static bool isTablet(BuildContext context) =>
      isTabletWidth(MediaQuery.sizeOf(context).width);

  static double maxContentWidth(double width) =>
      isTabletWidth(width) ? 720 : 540;

  static double horizontalPadding(double width) {
    if (isCompactWidth(width)) return 12;
    if (isTabletWidth(width)) return 24;
    return 16;
  }

  static int categoryColumns(double width, {bool largeText = false}) {
    if (isCompactWidth(width) || largeText) return 2;
    return 4;
  }

  static int listColumns(double width) => isTabletWidth(width) ? 2 : 1;
}
