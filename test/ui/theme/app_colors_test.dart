import 'package:budgetmane/ui/theme/app_colors.dart';
import 'package:budgetmane/ui/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// Copied by hand from the DESIGN.md frontmatter `colors:` block
// (ux-BudgetMane-2026-10-15). `-dark` values go in [designDark].
const designLight = <String, int>{
  'page-bg': 0xFFFFFEFD,
  'surface-base': 0xFFF7F4F0,
  'surface-raised': 0xFFFFFFFF,
  'surface-raised-2': 0xFFECE8E3,
  'border': 0xFFE0DBD5,
  'nav-bg': 0xF2FFFEFD,
  'ink-primary': 0xFF1A1713,
  'ink-secondary': 0xFF5F574F,
  'ink-tertiary': 0xFF8A8179,
  'muted-fill': 0xFFE9E4DE,
  'ember': 0xFF1A1713,
  'on-ember': 0xFFFFFFFF,
  'accent': 0xFF9E4E27,
  'brass': 0xFF8A6B41,
  'hp-healthy': 0xFF3D7A52,
  'hp-low': 0xFF9A6A12,
  'hp-debt': 0xFFC0392B,
  'hp-trail': 0xFFE8C9A0,
  'info': 0xFF3268A0,
  'debit': 0xFFB5401B,
  'debit-soft': 0xFFFBE9E0,
  'credit': 0xFF1D5F8A,
  'credit-soft': 0xFFDCEBF3,
  'review': 0xFF8A5A00,
  'review-soft': 0xFFF6E2B8,
  'on-review': 0xFFFFFFFF,
  'cat-food': 0xFFE05C13,
  'cat-groceries': 0xFF57943F,
  'cat-travel': 0xFF2E8BCA,
  'cat-bills': 0xFF9674C7,
  'cat-shopping': 0xFFE34D88,
  'cat-health': 0xFF2C9486,
  'cat-entertainment': 0xFFA2811C,
  'cat-transfers': 0xFF8B8471,
};

const designDark = <String, int>{
  'page-bg': 0xFF0A0908,
  'surface-base': 0xFF0A0A0A,
  'surface-raised': 0xFF1C1C1C,
  'surface-raised-2': 0xFF2B2B2B,
  'border': 0xFF3E3E3E,
  'nav-bg': 0xD90A0A0A,
  'ink-primary': 0xFFFFFFFF,
  'ink-secondary': 0xFF9A9A9A,
  'ink-tertiary': 0xFF666666,
  'muted-fill': 0xFF2A2A2A,
  'ember': 0xFFFFFFFF,
  'on-ember': 0xFF0A0A0A,
  'accent': 0xFFD9A184,
  'brass': 0xFFB98F72,
  'hp-healthy': 0xFF8FA377,
  'hp-low': 0xFFE0B15A,
  'hp-debt': 0xFFE5674C,
  'hp-trail': 0xFFF5E6C8,
  'info': 0xFF7FA8C9,
  'debit': 0xFFF38A63,
  'debit-soft': 0xFF3D1D12,
  'credit': 0xFF7CC0E8,
  'credit-soft': 0xFF14303F,
  'review': 0xFFF0B453,
  'review-soft': 0xFF3A2F1A,
  'on-review': 0xFF1A1713,
  'cat-food': 0xFFF08A52,
  'cat-groceries': 0xFF84C06C,
  'cat-travel': 0xFF6FB1DE,
  'cat-bills': 0xFFB39AD6,
  'cat-shopping': 0xFFEC86AE,
  'cat-health': 0xFF5FCFC0,
  'cat-entertainment': 0xFFE2C056,
  'cat-transfers': 0xFFA9A495,
};

/// The tokens DESIGN.md gives an `-amoled` value; the rest fall back to dark.
const designAmoled = <String, int>{
  'page-bg': 0xFF000000,
  'surface-base': 0xFF000000,
  'surface-raised': 0xFF111111,
  'surface-raised-2': 0xFF1E1E1E,
  'border': 0xFF2E2E2E,
  'muted-fill': 0xFF1A1A1A,
};

/// DESIGN.md token name to its [AppColors] field.
final tokens = <String, Color Function(AppColors)>{
  'page-bg': (c) => c.pageBg,
  'surface-base': (c) => c.surfaceBase,
  'surface-raised': (c) => c.surfaceRaised,
  'surface-raised-2': (c) => c.surfaceRaised2,
  'border': (c) => c.border,
  'nav-bg': (c) => c.navBg,
  'ink-primary': (c) => c.inkPrimary,
  'ink-secondary': (c) => c.inkSecondary,
  'ink-tertiary': (c) => c.inkTertiary,
  'muted-fill': (c) => c.mutedFill,
  'ember': (c) => c.ember,
  'on-ember': (c) => c.onEmber,
  'accent': (c) => c.accent,
  'brass': (c) => c.brass,
  'hp-healthy': (c) => c.hpHealthy,
  'hp-low': (c) => c.hpLow,
  'hp-debt': (c) => c.hpDebt,
  'hp-trail': (c) => c.hpTrail,
  'info': (c) => c.info,
  'debit': (c) => c.debit,
  'debit-soft': (c) => c.debitSoft,
  'credit': (c) => c.credit,
  'credit-soft': (c) => c.creditSoft,
  'review': (c) => c.review,
  'review-soft': (c) => c.reviewSoft,
  'on-review': (c) => c.onReview,
  'cat-food': (c) => c.catFood,
  'cat-groceries': (c) => c.catGroceries,
  'cat-travel': (c) => c.catTravel,
  'cat-bills': (c) => c.catBills,
  'cat-shopping': (c) => c.catShopping,
  'cat-health': (c) => c.catHealth,
  'cat-entertainment': (c) => c.catEntertainment,
  'cat-transfers': (c) => c.catTransfers,
};

void expectPalette(AppColors colors, Map<String, int> table) {
  for (final MapEntry(:key, :value) in table.entries) {
    expect(
      tokens[key]!(colors).toARGB32(),
      value,
      reason: '$key should be 0x${value.toRadixString(16).toUpperCase()}',
    );
  }
}

void main() {
  test('the tables and the field map cover the same tokens', () {
    expect(designLight.keys.toSet(), tokens.keys.toSet());
    expect(designDark.keys.toSet(), tokens.keys.toSet());
  });

  test('light palette matches DESIGN.md', () {
    expectPalette(AppColors.light, designLight);
  });

  test('dark palette matches DESIGN.md -dark values', () {
    expectPalette(AppColors.dark, designDark);
  });

  test('AMOLED uses -amoled values and falls back to dark otherwise', () {
    expectPalette(AppColors.amoled, {...designDark, ...designAmoled});
    for (final token in ['nav-bg', 'ink-primary', 'on-ember', 'accent']) {
      expect(
        tokens[token]!(AppColors.amoled),
        tokens[token]!(AppColors.dark),
        reason: token,
      );
    }
  });

  test('emberShadow is GymMane\'s, with AMOLED matching dark', () {
    expect(AppColors.light.emberShadow, const Color(0x1F1A1713));
    expect(AppColors.dark.emberShadow, const Color(0x80000000));
    expect(AppColors.amoled.emberShadow, const Color(0x80000000));
  });

  test('copyWith replaces one field and keeps the rest', () {
    final copy = AppColors.light.copyWith(accent: const Color(0xFF000001));
    expect(copy.accent, const Color(0xFF000001));
    expectPalette(copy, {...designLight}..remove('accent'));
    expect(copy.emberShadow, AppColors.light.emberShadow);
  });

  test('lerp hits both ends and blends between them', () {
    expectPalette(AppColors.light.lerp(AppColors.dark, 0), designLight);
    expectPalette(AppColors.light.lerp(AppColors.dark, 1), designDark);
    final mid = AppColors.light.lerp(AppColors.dark, 0.5);
    expect(
      mid.pageBg,
      Color.lerp(AppColors.light.pageBg, AppColors.dark.pageBg, 0.5),
    );
    expect(AppColors.light.lerp(null, 0.5), same(AppColors.light));
  });

  testWidgets('context.colors reads the extension from the theme', (
    tester,
  ) async {
    late AppColors read;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.amoled,
        home: Builder(
          builder: (context) {
            read = context.colors;
            return const SizedBox();
          },
        ),
      ),
    );
    expect(read, same(AppColors.amoled));
  });
}
