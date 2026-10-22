// The d/f/s helpers are ported from GymMane's lib/theme/app_theme.dart,
// GPLv3. See CREDITS.md.
import 'package:flutter/painting.dart';

/// DESIGN.md's type scale, all bundled Nunito. Colors come from the theme.
abstract final class AppTypography {
  static const String family = 'Nunito';

  static const List<FontFeature> _tabular = [FontFeature.tabularFigures()];

  /// Level number and the overall-health figure.
  static const TextStyle display = TextStyle(
    fontFamily: family,
    fontSize: 34,
    fontWeight: FontWeight.w800,
    height: 1.0,
  );

  static const TextStyle title = TextStyle(
    fontFamily: family,
    fontSize: 22,
    fontWeight: FontWeight.w800,
    height: 1.1,
  );

  static const TextStyle headline = TextStyle(
    fontFamily: family,
    fontSize: 17,
    fontWeight: FontWeight.w700,
    height: 1.15,
  );

  static const TextStyle body = TextStyle(
    fontFamily: family,
    fontSize: 16,
    fontWeight: FontWeight.w400,
    height: 1.45,
  );

  static const TextStyle meta = TextStyle(
    fontFamily: family,
    fontSize: 13,
    fontWeight: FontWeight.w500,
    height: 1.35,
  );

  /// Section labels ("THIS PERIOD").
  static const TextStyle labelCaps = TextStyle(
    fontFamily: family,
    fontSize: 12,
    fontWeight: FontWeight.w700,
    letterSpacing: 1.2,
  );

  /// HP on budget detail and Insights totals.
  static const TextStyle moneyHero = TextStyle(
    fontFamily: family,
    fontSize: 28,
    fontWeight: FontWeight.w800,
    fontFeatures: _tabular,
  );

  /// Amounts in rows and the health-bar label.
  static const TextStyle moneyRow = TextStyle(
    fontFamily: family,
    fontSize: 16,
    fontWeight: FontWeight.w700,
    fontFeatures: _tabular,
  );

  static const TextStyle navLabel = TextStyle(
    fontFamily: family,
    fontSize: 12,
    fontWeight: FontWeight.w700,
  );

  /// The raw SMS text: the system monospace font, so nothing is bundled.
  /// The one style outside Nunito.
  static const TextStyle raw = TextStyle(
    fontFamily: 'monospace',
    fontSize: 13,
    fontWeight: FontWeight.w400,
    height: 1.4,
  );

  /// Display text (GymMane `d`).
  static TextStyle d(
    double size, {
    FontWeight weight = FontWeight.w700,
    Color? color,
    double? letterSpacing,
    double height = 1.0,
  }) => TextStyle(
    fontFamily: family,
    fontSize: size,
    fontWeight: weight,
    color: color,
    letterSpacing: letterSpacing,
    height: height,
  );

  /// Rounded headings (GymMane `f`).
  static TextStyle f(
    double size, {
    FontWeight weight = FontWeight.w700,
    Color? color,
    double? letterSpacing,
    double height = 1.15,
  }) => TextStyle(
    fontFamily: family,
    fontSize: size,
    fontWeight: weight,
    color: color,
    letterSpacing: letterSpacing,
    height: height,
  );

  /// Body text (GymMane `s`).
  static TextStyle s(
    double size, {
    FontWeight weight = FontWeight.w400,
    Color? color,
    double? letterSpacing,
    double height = 1.35,
  }) => TextStyle(
    fontFamily: family,
    fontSize: size,
    fontWeight: weight,
    color: color,
    letterSpacing: letterSpacing,
    height: height,
  );
}
