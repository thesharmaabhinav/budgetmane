import 'package:budgetmane/domain/budget/model/budget_card_data.dart';
import 'package:budgetmane/domain/budget/model/hp_band.dart';
import 'package:budgetmane/l10n/app_localizations.dart';
import 'package:budgetmane/ui/theme/app_colors.dart';
import 'package:budgetmane/ui/theme/app_tokens.dart';
import 'package:budgetmane/ui/theme/app_typography.dart';
import 'package:budgetmane/ui/widgets/health_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/budget_card_fixtures.dart';
import '../shell/shell_harness.dart' show english;

void main() {
  late AppLocalizations l10n;
  const colors = AppColors.light;

  setUpAll(() async => l10n = await english());

  Future<void> pump(
    WidgetTester tester,
    BudgetCardData data, {
    bool disableAnimations = false,
  }) => tester.pumpWidget(
    budgetHarness(HealthBar(data: data), disableAnimations: disableAnimations),
  );

  HealthBarPainter painter(WidgetTester tester) =>
      tester.widget<CustomPaint>(find.byKey(HealthBar.barKey)).painter!
          as HealthBarPainter;

  String label(WidgetTester tester) =>
      tester.widget<Text>(find.byKey(HealthBar.labelKey)).data!;

  double barWidth(WidgetTester tester) =>
      tester.getSize(find.byKey(HealthBar.barKey)).width;

  testWidgets('Food 4800 of 8000 spent: "₹3,200 / ₹8,000" at 40%', (
    tester,
  ) async {
    await pump(tester, foodCard(spent: 4800));
    expect(label(tester), l10n.budgetHpLabel('₹3,200', '₹8,000'));
    expect(label(tester), '₹3,200 / ₹8,000');
    final p = painter(tester);
    expect(p.ratio, closeTo(0.4, 1e-9));
    expect(p.fillShare, closeTo(0.4, 1e-9));
    expect(p.ghostShare, 0);
    expect(p.band, HpBand.healthy);
    expect(p.fillColor, colors.hpHealthy);
    expect(find.text('Food'), findsOneWidget);
    expect(find.byKey(HealthBar.coversAllKey), findsNothing);

    final style = tester.widget<Text>(find.byKey(HealthBar.labelKey)).style!;
    expect(style.fontSize, AppTypography.moneyRow.fontSize);
    expect(style.fontFeatures, AppTypography.moneyRow.fontFeatures);
    expect(tester.getSize(find.byKey(HealthBar.barKey)).height, 14);
  });

  testWidgets('a low bar fills in hp-low', (tester) async {
    await pump(tester, foodCard(spent: 5000));
    expect(label(tester), '₹3,000 / ₹8,000');
    expect(painter(tester).fillColor, colors.hpLow);
    expect(painter(tester).fillShare, closeTo(0.375, 1e-9));
  });

  testWidgets('Travel untouched fills the whole bar', (tester) async {
    await pump(tester, foodCard(limit: 5000));
    expect(label(tester), '₹5,000 / ₹5,000');
    expect(painter(tester).fillShare, 1);
    expect(painter(tester).fillColor, colors.hpHealthy);
  });

  testWidgets('debt: 6200 of 5000 is a 24% red segment, "−₹1,200 debt"', (
    tester,
  ) async {
    await pump(tester, foodCard(limit: 5000, spent: 6200));
    expect(label(tester), l10n.budgetDebtLabel('₹1,200'));
    expect(label(tester), '−₹1,200 debt');
    final p = painter(tester);
    expect(p.fillShare, closeTo(0.24, 1e-9));
    expect(p.fillColor, colors.hpDebt);
    final width = barWidth(tester);
    expect(
      find.byKey(HealthBar.barKey),
      paints
        ..rect(color: colors.mutedFill)
        ..rect(color: colors.hpDebt.withValues(alpha: HealthBar.debtTintAlpha))
        ..rrect(
          color: colors.hpDebt,
          rrect: RRect.fromRectAndRadius(
            Rect.fromLTWH(0, 0, width * 0.24, 14),
            const Radius.circular(7),
          ),
        ),
    );
  });

  testWidgets('debt deeper than the bar caps at the full width', (
    tester,
  ) async {
    await pump(tester, foodCard(limit: 1000, spent: 5000));
    expect(painter(tester).fillShare, 1);
  });

  testWidgets('carry ghost: the right 12.5% is hatched, the fill takes the '
      'rest', (tester) async {
    await pump(tester, foodCard(carried: 1000));
    expect(label(tester), '₹7,000 / ₹7,000');
    final p = painter(tester);
    expect(p.ghostShare, closeTo(0.125, 1e-9));
    expect(p.fillShare, closeTo(0.875, 1e-9));
    final width = barWidth(tester);
    expect(
      find.byKey(HealthBar.barKey),
      paints
        ..rect(color: colors.mutedFill)
        ..line()
        ..rrect(
          color: colors.hpHealthy,
          rrect: RRect.fromRectAndRadius(
            Rect.fromLTWH(0, 0, width * 0.875, 14),
            const Radius.circular(7),
          ),
        ),
    );
  });

  testWidgets('max HP 0 with no spend: all ghost and the covers-all note', (
    tester,
  ) async {
    await pump(tester, foodCard(carried: 8000));
    final p = painter(tester);
    expect(p.ghostShare, 1);
    expect(p.fillShare, 0);
    expect(label(tester), '₹0 / ₹0');
    expect(find.text(l10n.budgetCarryCoversAll), findsOneWidget);
  });

  testWidgets('max HP 0 with 300 spent: the debt rendering wins', (
    tester,
  ) async {
    await pump(tester, foodCard(carried: 9000, spent: 300));
    final p = painter(tester);
    expect(label(tester), '−₹300 debt');
    expect(p.ghostShare, 0);
    expect(p.fillShare, 1);
    expect(p.fillColor, colors.hpDebt);
    expect(find.byKey(HealthBar.coversAllKey), findsNothing);
  });

  group('semantics', () {
    testWidgets('reads HP, max HP, percent and band', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, foodCard(spent: 5000));
      expect(
        find.bySemanticsLabel(
          'Food budget, ₹3,000 of ₹8,000 left, 37 percent, low',
        ),
        findsOneWidget,
      );
      // 0.396 rounds down, so the number never sounds like the next band.
      await pump(tester, foodCard(limit: 10000, spent: 6040));
      expect(
        find.bySemanticsLabel(
          'Food budget, ₹3,960 of ₹10,000 left, 39 percent, low',
        ),
        findsOneWidget,
      );
      await pump(tester, foodCard(spent: 4800));
      expect(
        find.bySemanticsLabel(
          'Food budget, ₹3,200 of ₹8,000 left, 40 percent, healthy',
        ),
        findsOneWidget,
      );
      handle.dispose();
    });

    testWidgets('reads the debt', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, foodCard(limit: 5000, spent: 6200));
      expect(
        find.bySemanticsLabel('Food budget, ₹1,200 in debt'),
        findsOneWidget,
      );
      handle.dispose();
    });

    testWidgets('a partial carry ghost reads the carried amount', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pump(tester, foodCard(carried: 1000));
      expect(
        find.bySemanticsLabel(
          l10n.budgetSemanticsWithNote(
            'Food budget, ₹7,000 of ₹7,000 left, 100 percent, healthy',
            l10n.budgetCarriedSemantics('₹1,000'),
          ),
        ),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel(
          'Food budget, ₹7,000 of ₹7,000 left, 100 percent, healthy. '
          '₹1,000 carried from last period',
        ),
        findsOneWidget,
      );
      handle.dispose();
    });

    testWidgets('max HP 0 with no spend reads the covers-all note', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pump(tester, foodCard(carried: 8000));
      expect(
        find.bySemanticsLabel(
          'Food budget, ₹0 of ₹0 left, 0 percent, low. '
          '${l10n.budgetCarryCoversAll}',
        ),
        findsOneWidget,
      );
      handle.dispose();
    });
  });

  group('motion', () {
    testWidgets('an increase animates over hpFill', (tester) async {
      await pump(tester, foodCard(spent: 6400));
      expect(painter(tester).ratio, closeTo(0.2, 1e-9));

      await pump(tester, foodCard(spent: 1600));
      await tester.pump();
      expect(painter(tester).ratio, closeTo(0.2, 1e-9));
      await tester.pump(AppMotion.hpFill ~/ 2);
      final mid = painter(tester).ratio;
      expect(mid, greaterThan(0.2));
      expect(mid, lessThan(0.8));
      // ease-out is past the linear midpoint halfway through.
      expect(mid, greaterThan(0.5));
      await tester.pump(AppMotion.hpFill ~/ 2);
      expect(painter(tester).ratio, closeTo(0.8, 1e-9));
      // The label shows the new value at once.
      expect(label(tester), '₹6,400 / ₹8,000');
    });

    testWidgets('a decrease jumps', (tester) async {
      await pump(tester, foodCard(spent: 1600));
      await pump(tester, foodCard(spent: 6400));
      expect(painter(tester).ratio, closeTo(0.2, 1e-9));
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('a decrease mid-increase jumps to the new value', (
      tester,
    ) async {
      await pump(tester, foodCard(spent: 6400));
      await pump(tester, foodCard(spent: 1600));
      await tester.pump(AppMotion.hpFill ~/ 3);
      await pump(tester, foodCard(spent: 7200));
      expect(painter(tester).ratio, closeTo(0.1, 1e-9));
      await tester.pumpAndSettle();
      expect(painter(tester).ratio, closeTo(0.1, 1e-9));
    });

    testWidgets('with animations disabled an increase jumps', (tester) async {
      await pump(tester, foodCard(spent: 6400), disableAnimations: true);
      await pump(tester, foodCard(spent: 1600), disableAnimations: true);
      expect(painter(tester).ratio, closeTo(0.8, 1e-9));
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('rising out of debt animates through zero', (tester) async {
      await pump(tester, foodCard(limit: 5000, spent: 6000));
      expect(painter(tester).ratio, closeTo(-0.2, 1e-9));
      await pump(tester, foodCard(limit: 5000, spent: 1000));
      await tester.pump(AppMotion.hpFill ~/ 10);
      expect(painter(tester).ratio, greaterThan(-0.2));
      await tester.pumpAndSettle();
      expect(painter(tester).ratio, closeTo(0.8, 1e-9));
      expect(painter(tester).fillColor, colors.hpHealthy);
    });
  });

  testWidgets('holds at a text scale of 2.0 on a small phone', (tester) async {
    tester.view.devicePixelRatio = 3;
    tester.view.physicalSize = const Size(360 * 3, 740 * 3);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pump(tester, foodCard(carried: 8000));
    expect(tester.takeException(), isNull);
    await pump(tester, foodCard(limit: 5000, spent: 6200));
    expect(tester.takeException(), isNull);
  });
}
