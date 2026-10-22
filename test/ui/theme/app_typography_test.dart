import 'package:budgetmane/ui/theme/app_typography.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // name: (style, size, weight, line height, letter spacing), per DESIGN.md.
  final scale = <String, (TextStyle, double, FontWeight, double?, double?)>{
    'display': (AppTypography.display, 34, FontWeight.w800, 1.0, null),
    'title': (AppTypography.title, 22, FontWeight.w800, 1.1, null),
    'headline': (AppTypography.headline, 17, FontWeight.w700, 1.15, null),
    'body': (AppTypography.body, 16, FontWeight.w400, 1.45, null),
    'meta': (AppTypography.meta, 13, FontWeight.w500, 1.35, null),
    'label-caps': (AppTypography.labelCaps, 12, FontWeight.w700, null, 1.2),
    'money-hero': (AppTypography.moneyHero, 28, FontWeight.w800, null, null),
    'money-row': (AppTypography.moneyRow, 16, FontWeight.w700, null, null),
    'nav-label': (AppTypography.navLabel, 12, FontWeight.w700, null, null),
  };

  test('the nine styles match DESIGN.md', () {
    expect(scale, hasLength(9));
    for (final MapEntry(key: name, value: spec) in scale.entries) {
      final (style, size, weight, height, tracking) = spec;
      expect(style.fontFamily, 'Nunito', reason: name);
      expect(style.fontSize, size, reason: name);
      expect(style.fontWeight, weight, reason: name);
      expect(style.height, height, reason: name);
      expect(style.letterSpacing, tracking, reason: name);
    }
  });

  test('only the two money styles carry tabular figures', () {
    for (final MapEntry(key: name, value: spec) in scale.entries) {
      final tabular =
          spec.$1.fontFeatures?.contains(const FontFeature.tabularFigures()) ??
          false;
      expect(tabular, name.startsWith('money-'), reason: name);
    }
  });

  test('raw is the system monospace font, without tabular figures', () {
    expect(AppTypography.raw.fontFamily, 'monospace');
    expect(AppTypography.raw.fontSize, 13);
    expect(AppTypography.raw.fontFeatures, isNull);
  });

  test('the d/f/s helpers keep GymMane defaults', () {
    final d = AppTypography.d(30);
    expect(
      (d.fontFamily, d.fontSize, d.fontWeight, d.height),
      ('Nunito', 30.0, FontWeight.w700, 1.0),
    );
    final f = AppTypography.f(18, color: const Color(0xFF123456));
    expect(
      (f.fontWeight, f.height, f.color),
      (FontWeight.w700, 1.15, const Color(0xFF123456)),
    );
    final s = AppTypography.s(14, letterSpacing: 0.5);
    expect(
      (s.fontWeight, s.height, s.letterSpacing),
      (FontWeight.w400, 1.35, 0.5),
    );
  });
}
