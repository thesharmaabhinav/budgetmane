import 'package:budgetmane/domain/ledger/model/category_seed.dart';
import 'package:budgetmane/ui/theme/app_colors.dart';
import 'package:budgetmane/ui/theme/category_palette.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/contrast.dart';

List<Color> lightSurfaces() => [
  AppColors.light.pageBg,
  AppColors.light.surfaceBase,
  AppColors.light.surfaceRaised,
  AppColors.light.surfaceRaised2,
];

List<Color> darkSurfaces() => [
  for (final c in [AppColors.dark, AppColors.amoled]) ...[
    c.pageBg,
    c.surfaceBase,
    c.surfaceRaised,
    c.surfaceRaised2,
  ],
];

double minContrast(Color color, List<Color> surfaces) => surfaces
    .map((s) => contrastRatio(color, s))
    .reduce((a, b) => a < b ? a : b);

void main() {
  test('seed is keyed by the eight slugs and matches the cat-* tokens', () {
    expect(CategoryPalette.seed.keys, [
      'food',
      'groceries',
      'travel',
      'bills',
      'shopping',
      'health',
      'entertainment',
      'transfers',
    ]);
    Map<String, Color> tokens(AppColors c) => {
      'food': c.catFood,
      'groceries': c.catGroceries,
      'travel': c.catTravel,
      'bills': c.catBills,
      'shopping': c.catShopping,
      'health': c.catHealth,
      'entertainment': c.catEntertainment,
      'transfers': c.catTransfers,
    };
    for (final MapEntry(:key, :value) in CategoryPalette.seed.entries) {
      expect(value.light, tokens(AppColors.light)[key], reason: key);
      expect(value.dark, tokens(AppColors.dark)[key], reason: key);
      expect(value.dark, tokens(AppColors.amoled)[key], reason: key);
    }
  });

  test('extra swatches are the spec Decision (1) pairs, in order', () {
    const expected = [
      (0xFFD2404C, 0xFFF07A82), // rose
      (0xFFB26A2E, 0xFFE0A06A), // amber
      (0xFF7C8A1E, 0xFFBCCB5A), // olive
      (0xFF2E9466, 0xFF6FD3A2), // emerald
      (0xFF1B8FA8, 0xFF5CC8DE), // cyan
      (0xFF5B6CD1, 0xFF98A4EC), // indigo
      (0xFFB054B8, 0xFFD894DD), // plum
      (0xFF6E7F8E, 0xFFA3B1BD), // slate
    ];
    expect(CategoryPalette.extraSwatches, [
      for (final (light, dark) in expected)
        CategoryColor(Color(light), Color(dark)),
    ]);
  });

  test('extra swatch contrast matches the measurements in the spec', () {
    const measured = [
      (3.76, 5.27),
      (3.45, 6.34),
      (3.12, 7.98),
      (3.11, 7.76),
      (3.11, 7.26),
      (3.82, 5.97),
      (3.58, 6.20),
      (3.38, 6.46),
    ];
    for (var i = 0; i < measured.length; i++) {
      final swatch = CategoryPalette.extraSwatches[i];
      expect(
        minContrast(swatch.light, lightSurfaces()),
        closeTo(measured[i].$1, 0.01),
        reason: 'swatch $i light',
      );
      expect(
        minContrast(swatch.dark, darkSurfaces()),
        closeTo(measured[i].$2, 0.01),
        reason: 'swatch $i dark',
      );
    }
  });

  test('every light cat-* and swatch reaches 3:1 on all light surfaces', () {
    final colors = [
      for (final c in CategoryPalette.seed.values) c.light,
      for (final c in CategoryPalette.extraSwatches) c.light,
    ];
    for (final color in colors) {
      for (final surface in lightSurfaces()) {
        expect(
          contrastRatio(color, surface),
          greaterThanOrEqualTo(3.0),
          reason: '$color on $surface',
        );
      }
    }
  });

  test('resolve picks light or dark by brightness', () {
    const c = CategoryColor(Color(0xFF111111), Color(0xFFEEEEEE));
    expect(c.resolve(Brightness.light), const Color(0xFF111111));
    expect(c.resolve(Brightness.dark), const Color(0xFFEEEEEE));
  });

  test('the contrast helper matches known WCAG values', () {
    expect(
      contrastRatio(const Color(0xFF000000), const Color(0xFFFFFFFF)),
      closeTo(21, 1e-9),
    );
    expect(
      contrastRatio(const Color(0xFF777777), const Color(0xFFFFFFFF)),
      closeTo(4.48, 0.01),
    );
  });

  test('tokens lists the sixteen cat-* tokens and each resolves', () {
    expect(CategoryPalette.tokens, hasLength(16));
    expect(CategoryPalette.tokens.toSet(), hasLength(16));
    for (final slug in CategoryPalette.seed.keys) {
      expect(CategoryPalette.resolve('cat-$slug'), CategoryPalette.seed[slug]);
    }
    for (var i = 0; i < CategoryPalette.extraNames.length; i++) {
      final token = 'cat-${CategoryPalette.extraNames[i]}';
      expect(CategoryPalette.tokens, contains(token));
      expect(CategoryPalette.resolve(token), CategoryPalette.extraSwatches[i]);
    }
    expect(CategoryPalette.extraNames.first, 'rose');
    expect(CategoryPalette.extraNames.last, 'slate');
  });

  test('an unknown token resolves to the transfers color', () {
    for (final token in ['', 'rose', 'cat-', 'cat-mauve', 'food']) {
      expect(
        CategoryPalette.resolve(token),
        CategoryPalette.seed['transfers'],
        reason: token,
      );
      expect(CategoryPalette.effectiveToken(token), 'cat-transfers');
    }
    expect(CategoryPalette.effectiveToken('cat-plum'), 'cat-plum');
  });

  test('every seed token resolves to itself, in the picker', () {
    for (final seed in kCategorySeeds) {
      expect(
        CategoryPalette.effectiveToken(seed.colorToken),
        seed.colorToken,
        reason: seed.slug,
      );
      expect(CategoryPalette.tokens, contains(seed.colorToken));
    }
    expect(
      CategoryPalette.resolve(
        kCategorySeeds.firstWhere((s) => s.slug == kInvestmentsSlug).colorToken,
      ),
      CategoryPalette.extraSwatches[CategoryPalette.extraNames.indexOf(
        'emerald',
      )],
    );
  });
}
