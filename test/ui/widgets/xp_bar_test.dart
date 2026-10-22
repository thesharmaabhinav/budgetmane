import 'package:budgetmane/ui/theme/app_colors.dart';
import 'package:budgetmane/ui/theme/app_tokens.dart';
import 'package:budgetmane/ui/widgets/xp_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/budget_card_fixtures.dart';

void main() {
  const colors = AppColors.light;

  Future<void> pump(
    WidgetTester tester,
    int level,
    int into,
    int next, {
    bool disableAnimations = false,
  }) => tester.pumpWidget(
    budgetHarness(
      XpBar(level: level, xpIntoLevel: into, xpForNextLevel: next),
      disableAnimations: disableAnimations,
    ),
  );

  double fraction(WidgetTester tester) =>
      (tester.widget<CustomPaint>(find.byKey(XpBar.barKey)).painter!
              as XpBarPainter)
          .fraction;

  /// The fraction every 20ms until the 400ms animation ends.
  Future<List<double>> samples(WidgetTester tester) async {
    final out = <double>[];
    for (var t = 0; t < AppMotion.xpFill.inMilliseconds; t += 20) {
      await tester.pump(const Duration(milliseconds: 20));
      out.add(fraction(tester));
    }
    return out;
  }

  testWidgets('paints 400 / 800 as a half accent fill on muted-fill, 6px', (
    tester,
  ) async {
    await pump(tester, 8, 400, 800);
    expect(fraction(tester), closeTo(0.5, 1e-9));
    final size = tester.getSize(find.byKey(XpBar.barKey));
    expect(size.height, 6);
    expect(
      find.byKey(XpBar.barKey),
      paints
        ..rect(color: colors.mutedFill)
        ..rrect(
          color: colors.accent,
          rrect: RRect.fromRectAndRadius(
            Rect.fromLTWH(0, 0, size.width * 0.5, 6),
            const Radius.circular(3),
          ),
        ),
    );
  });

  testWidgets('0 XP into a level paints no fill', (tester) async {
    await pump(tester, 1, 0, 100);
    expect(fraction(tester), 0);
    expect(
      find.byKey(XpBar.barKey),
      paints
        ..rect(color: colors.mutedFill)
        ..everything((m, args) => m != #drawRRect),
    );
  });

  testWidgets('XP up animates 0.50 → 0.55 over 400ms, eased out', (
    tester,
  ) async {
    await pump(tester, 8, 400, 800);
    await pump(tester, 8, 440, 800);
    expect(fraction(tester), closeTo(0.5, 1e-9));
    await tester.pump(const Duration(milliseconds: 200));
    final mid = fraction(tester);
    // easeOut is past halfway at half the time.
    expect(mid, greaterThan(0.525));
    expect(mid, lessThan(0.55));
    await tester.pump(const Duration(milliseconds: 199));
    expect(fraction(tester), lessThan(0.55));
    await tester.pump(const Duration(milliseconds: 1));
    expect(fraction(tester), closeTo(0.55, 1e-9));
  });

  testWidgets('XP down animates back over 400ms too', (tester) async {
    await pump(tester, 8, 440, 800);
    await pump(tester, 8, 400, 800);
    await tester.pump(const Duration(milliseconds: 200));
    final mid = fraction(tester);
    expect(mid, lessThan(0.55));
    expect(mid, greaterThan(0.5));
    await tester.pump(const Duration(milliseconds: 200));
    expect(fraction(tester), closeTo(0.5, 1e-9));
  });

  testWidgets('a level up fills through full, then wraps to the new '
      'fraction', (tester) async {
    // 3550 (L8, 750 / 800) → 3650 (L9, 50 / 900).
    await pump(tester, 8, 750, 800);
    await pump(tester, 9, 50, 900);
    final seen = await samples(tester);
    final wrap = [
      for (var i = 1; i < seen.length; i++)
        if (seen[i] < seen[i - 1]) i,
    ];
    expect(wrap, hasLength(1), reason: '$seen');
    expect(seen[wrap.single - 1], greaterThan(0.95));
    expect(seen[wrap.single], lessThan(0.06));
    expect(seen.last, closeTo(50 / 900, 1e-9));
  });

  testWidgets('a correction down wraps back from empty to full', (
    tester,
  ) async {
    await pump(tester, 9, 50, 900);
    await pump(tester, 8, 750, 800);
    final seen = await samples(tester);
    final wrap = [
      for (var i = 1; i < seen.length; i++)
        if (seen[i] > seen[i - 1]) i,
    ];
    expect(wrap, hasLength(1), reason: '$seen');
    expect(seen[wrap.single], greaterThan(0.93));
    expect(seen.last, closeTo(0.9375, 1e-9));
  });

  testWidgets('a 3-level jump up wraps at most once', (tester) async {
    await pump(tester, 8, 400, 800);
    await pump(tester, 11, 550, 1100);
    final seen = await samples(tester);
    final wraps = [
      for (var i = 1; i < seen.length; i++)
        if (seen[i] < seen[i - 1]) i,
    ];
    expect(wraps.length, lessThanOrEqualTo(1), reason: '$seen');
    expect(seen.last, closeTo(0.5, 1e-9));
  });

  testWidgets('a 3-level jump down wraps at most once', (tester) async {
    await pump(tester, 11, 550, 1100);
    await pump(tester, 8, 400, 800);
    final seen = await samples(tester);
    final wraps = [
      for (var i = 1; i < seen.length; i++)
        if (seen[i] > seen[i - 1]) i,
    ];
    expect(wraps.length, lessThanOrEqualTo(1), reason: '$seen');
    expect(seen.last, closeTo(0.5, 1e-9));
  });

  testWidgets('a change mid-animation retargets from the shown position', (
    tester,
  ) async {
    await pump(tester, 8, 400, 800);
    await pump(tester, 8, 600, 800);
    await tester.pump(const Duration(milliseconds: 200));
    final shown = fraction(tester);
    expect(shown, greaterThan(0.5));
    expect(shown, lessThan(0.75));
    await pump(tester, 8, 200, 800);
    expect(fraction(tester), closeTo(shown, 1e-9));
    await tester.pump(const Duration(milliseconds: 100));
    expect(fraction(tester), lessThan(shown));
    await tester.pump(const Duration(milliseconds: 300));
    expect(fraction(tester), closeTo(0.25, 1e-9));
  });

  testWidgets('with animations disabled the bar jumps, up and across a level', (
    tester,
  ) async {
    await pump(tester, 8, 400, 800, disableAnimations: true);
    await pump(tester, 8, 440, 800, disableAnimations: true);
    expect(fraction(tester), closeTo(0.55, 1e-9));
    expect(tester.hasRunningAnimations, isFalse);
    await pump(tester, 9, 50, 900, disableAnimations: true);
    expect(fraction(tester), closeTo(50 / 900, 1e-9));
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('holds its 6px at a text scale of 2.0', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pump(tester, 10, 100, 1000);
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byKey(XpBar.barKey)).height, 6);
    expect(fraction(tester), closeTo(0.1, 1e-9));
  });
}
