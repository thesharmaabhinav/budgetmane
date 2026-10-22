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

  /// Damage: a hit's fill snap and HP label roll.
  static const Duration damageSnap = Duration(milliseconds: 120);

  /// Damage: how long the `hp-trail` holds the pre-hit width after the last
  /// hit starts.
  static const Duration damageTrailHold = Duration(milliseconds: 300);

  /// Damage: the trail draining to the new width.
  static const Duration damageTrailDrain = Duration(milliseconds: 600);
  static const Curve damageTrailDrainCurve = Curves.easeOut;

  /// Damage: a floating "−₹" number rising and fading.
  static const Duration damageNumber = Duration(milliseconds: 1200);

  /// Damage: the `hp-debt` flash over the bar.
  static const Duration damageFlash = Duration(milliseconds: 200);

  /// Damage: the card's horizontal shake, and its starting offset.
  static const Duration damageShake = Duration(milliseconds: 220);
  static const double damageShakeOffset = 5;

  /// Damage: the gap between the hits of a combo on one bar.
  static const Duration damageComboGap = Duration(milliseconds: 250);

  /// Damage: the gap between the starts of two bars' plays.
  static const Duration damageBarGap = Duration(milliseconds: 400);

  /// Damage: how long the static "−₹" total shows with animations off.
  static const Duration damageStaticNumber = Duration(milliseconds: 1500);

  /// Damage: the most bars playing at once.
  static const int damageMaxAnimating = 2;

  /// Damage: how long scan-only drops stay held after an SMS drain ends, so
  /// a batch landing just after it still merges into the drain's combo.
  static const Duration damageImportSettle = Duration(milliseconds: 150);

  /// The XP bar moving to a new value, in either direction.
  static const Duration xpFill = Duration(milliseconds: 400);
  static const Curve xpFillCurve = Curves.easeOut;

  /// The level badge's pulse when the level rises.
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
