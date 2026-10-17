import 'package:budgetmane/ui/theme/app_tokens.dart';
import 'package:flutter/animation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('spacing matches DESIGN.md', () {
    expect(
      [
        AppSpacing.s1,
        AppSpacing.s2,
        AppSpacing.s3,
        AppSpacing.s4,
        AppSpacing.s5,
        AppSpacing.s6,
        AppSpacing.s7,
      ],
      [4, 8, 12, 16, 20, 24, 32],
    );
    expect(AppSpacing.marginMobile, 20);
    expect(AppSpacing.navClearance, 96);
    expect(AppSpacing.fabClearance, 168);
    expect(AppSpacing.touchMin, 48);
  });

  test('radii match DESIGN.md', () {
    expect(
      [
        AppRadius.xs,
        AppRadius.sm,
        AppRadius.md,
        AppRadius.lg,
        AppRadius.xl,
        AppRadius.full,
      ],
      [3, 12, 16, 20, 28, 9999],
    );
  });

  test('motion durations and curves', () {
    expect(AppMotion.press, const Duration(milliseconds: 100));
    expect(AppMotion.sheetEnter, const Duration(milliseconds: 300));
    expect(AppMotion.sheetEnterCurve, Curves.decelerate);
    expect(AppMotion.sheetExit, const Duration(milliseconds: 200));
    expect(AppMotion.hpFill, const Duration(milliseconds: 600));
    expect(AppMotion.hpFillCurve, Curves.easeOut);
    expect(AppMotion.xpFill, const Duration(milliseconds: 400));
    expect(AppMotion.levelUp, const Duration(milliseconds: 900));
  });

  test('the exit curve accelerates (t squared)', () {
    for (final t in [0.0, 0.25, 0.5, 0.75, 1.0]) {
      expect(AppMotion.sheetExitCurve.transform(t), closeTo(t * t, 1e-9));
    }
  });

  test('icon sizes are exactly 20, 24 and 32', () {
    expect(AppIconSize.values.map((s) => s.value), [20, 24, 32]);
  });
}
