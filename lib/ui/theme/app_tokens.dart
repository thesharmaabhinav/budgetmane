import 'package:flutter/animation.dart';

/// DESIGN.md spacing scale and layout constants, in logical pixels.
abstract final class AppSpacing {
  static const double s1 = 4;
  static const double s2 = 8;
  static const double s3 = 12;
  static const double s4 = 16;
  static const double s5 = 20;
  static const double s6 = 24;
  static const double s7 = 32;

  /// Screen side margins.
  static const double marginMobile = 20;

  /// Bottom space kept free so the nav pill never covers the last row.
  static const double navClearance = 96;

  /// Bottom space on screens with the FAB.
  static const double fabClearance = 168;

  /// Minimum size of every tappable element.
  static const double touchMin = 48;
}

/// DESIGN.md corner radii.
abstract final class AppRadius {
  /// Chart bars only.
  static const double xs = 3;
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 20;

  /// Cards and sheets.
  static const double xl = 28;

  /// Pills: buttons, FAB, chips and bars.
  static const double full = 9999;
}

/// Motion durations and curves.
abstract final class AppMotion {
  static const Duration press = Duration(milliseconds: 100);

  static const Duration sheetEnter = Duration(milliseconds: 300);
  static const Curve sheetEnterCurve = Curves.decelerate;

  static const Duration sheetExit = Duration(milliseconds: 200);

  /// Accelerate: the mirror of [Curves.decelerate], t squared.
  static const Curve sheetExitCurve = FlippedCurve(Curves.decelerate);

  /// A swiped row snapping open or closed.
  static const Duration reveal = Duration(milliseconds: 200);
  static const Curve revealCurve = Curves.easeOut;

  /// The one-time swipe hint: the row slides partly open and back.
  static const Duration swipeHint = Duration(milliseconds: 600);

  static const Duration hpFill = Duration(milliseconds: 600);
  static const Curve hpFillCurve = Curves.easeOut;

  static const Duration xpFill = Duration(milliseconds: 400);
  static const Duration levelUp = Duration(milliseconds: 900);
}

/// The only icon sizes DESIGN.md allows.
enum AppIconSize {
  small(20),
  medium(24),
  large(32);

  const AppIconSize(this.value);

  final double value;
}
