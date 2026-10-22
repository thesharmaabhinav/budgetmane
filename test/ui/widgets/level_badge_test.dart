import 'package:budgetmane/ui/theme/app_colors.dart';
import 'package:budgetmane/ui/theme/app_typography.dart';
import 'package:budgetmane/ui/widgets/level_badge.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/budget_card_fixtures.dart';

void main() {
  const colors = AppColors.light;

  Future<void> pump(
    WidgetTester tester,
    int level, {
    bool disableAnimations = false,
  }) => tester.pumpWidget(
    budgetHarness(
      Align(
        alignment: Alignment.topLeft,
        child: LevelBadge(level: level),
      ),
      disableAnimations: disableAnimations,
    ),
  );

  double scale(WidgetTester tester) =>
      tester.state<LevelBadgeState>(find.byType(LevelBadge)).scale;

  Size circle(WidgetTester tester) =>
      tester.getSize(find.byKey(LevelBadge.circleKey));

  testWidgets('shows the level in display on an ember circle, 56px', (
    tester,
  ) async {
    await pump(tester, 8);
    final text = tester.widget<Text>(find.text('8'));
    expect(text.style!.fontSize, AppTypography.display.fontSize);
    expect(text.style!.color, colors.onEmber);
    final box = tester.widget<DecoratedBox>(
      find.descendant(
        of: find.byKey(LevelBadge.circleKey),
        matching: find.byType(DecoratedBox),
      ),
    );
    final decoration = box.decoration as BoxDecoration;
    expect(decoration.color, colors.ember);
    expect(decoration.shape, BoxShape.circle);
    expect(circle(tester), const Size.square(LevelBadge.minDiameter));
  });

  testWidgets('formats large levels with grouping', (tester) async {
    await pump(tester, 1200);
    expect(find.text('1,200'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('no pulse on first build', (tester) async {
    await pump(tester, 8);
    expect(scale(tester), 1);
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('a level up pulses 1.0 → 1.15 → 1.0 over 900ms', (tester) async {
    await pump(tester, 8);
    await pump(tester, 9);
    expect(find.text('9'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 225));
    final rising = scale(tester);
    expect(rising, greaterThan(1));
    expect(rising, lessThan(1.15));
    await tester.pump(const Duration(milliseconds: 225));
    expect(scale(tester), closeTo(1.15, 1e-6));
    await tester.pump(const Duration(milliseconds: 225));
    final falling = scale(tester);
    expect(falling, greaterThan(1));
    expect(falling, lessThan(1.15));
    await tester.pump(const Duration(milliseconds: 224));
    expect(scale(tester), greaterThan(1));
    await tester.pump(const Duration(milliseconds: 1));
    expect(scale(tester), 1);
  });

  testWidgets('no pulse on a level drop', (tester) async {
    await pump(tester, 9);
    await pump(tester, 8);
    expect(find.text('8'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 300));
    expect(scale(tester), 1);
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('no pulse with animations disabled', (tester) async {
    await pump(tester, 8, disableAnimations: true);
    await pump(tester, 9, disableAnimations: true);
    await tester.pump(const Duration(milliseconds: 300));
    expect(scale(tester), 1);
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('grows with the text at a text scale of 2.0', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pump(tester, 88);
    expect(tester.takeException(), isNull);
    final size = circle(tester);
    expect(size.width, size.height);
    expect(size.width, greaterThan(LevelBadge.minDiameter));
    final text = tester.getRect(find.text('88'));
    final rect = tester.getRect(find.byKey(LevelBadge.circleKey));
    expect(rect.contains(text.topLeft), isTrue);
    expect(rect.contains(text.bottomRight - const Offset(1, 1)), isTrue);
  });
}
