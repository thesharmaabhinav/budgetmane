import 'package:budgetmane/domain/budget/model/budget_card_data.dart';
import 'package:budgetmane/l10n/app_localizations.dart';
import 'package:budgetmane/ui/theme/app_colors.dart';
import 'package:budgetmane/ui/theme/app_tokens.dart';
import 'package:budgetmane/ui/widgets/budget_card.dart';
import 'package:budgetmane/ui/widgets/health_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../support/budget_card_fixtures.dart';
import '../shell/shell_harness.dart' show english;

void main() {
  late AppLocalizations l10n;

  setUpAll(() async => l10n = await english());

  Future<void> pump(WidgetTester tester, BudgetCardData data) =>
      tester.pumpWidget(budgetHarness(BudgetCard(data: data)));

  String period(WidgetTester tester) =>
      tester.widget<Text>(find.byKey(BudgetCard.periodKey)).data!;

  testWidgets('a surface-raised card at rounded.xl with padding spacing.5 '
      'around the health bar', (tester) async {
    await pump(tester, foodCard(spent: 4800));
    final box = tester.widget<DecoratedBox>(
      find
          .descendant(
            of: find.byType(BudgetCard),
            matching: find.byType(DecoratedBox),
          )
          .first,
    );
    final decoration = box.decoration as BoxDecoration;
    expect(decoration.color, AppColors.light.surfaceRaised);
    expect(decoration.borderRadius, BorderRadius.circular(AppRadius.xl));
    expect(find.byType(HealthBar), findsOneWidget);
    final card = tester.getRect(find.byType(BudgetCard));
    final bar = tester.getRect(find.byType(HealthBar));
    expect(bar.left - card.left, AppSpacing.s5);
    expect(bar.top - card.top, AppSpacing.s5);
  });

  testWidgets('12 local dates left reads "12 days left"', (tester) async {
    await pump(tester, foodCard(daysLeft: 12));
    expect(period(tester), l10n.budgetDaysLeft(12));
    expect(period(tester), '12 days left');
  });

  testWidgets('the last date reads "Last day"', (tester) async {
    await pump(tester, foodCard(daysLeft: 1));
    expect(period(tester), l10n.budgetLastDay);
    expect(period(tester), 'Last day');
  });

  testWidgets('a streak of 3 shows a Fire icon with 3', (tester) async {
    final handle = tester.ensureSemantics();
    await pump(tester, foodCard(streak: 3));
    expect(find.byKey(BudgetCard.streakKey), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(BudgetCard.streakKey),
        matching: find.byIcon(PhosphorIconsRegular.fire),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(BudgetCard.streakKey),
        matching: find.text('3'),
      ),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel(l10n.budgetStreakSemantics(3)),
      findsOneWidget,
    );
    handle.dispose();
  });

  testWidgets('no streak shows no flame', (tester) async {
    await pump(tester, foodCard());
    expect(find.byKey(BudgetCard.streakKey), findsNothing);
    expect(find.byIcon(PhosphorIconsRegular.fire), findsNothing);
  });

  testWidgets('carry on shows the carry icon with a label; off shows none', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pump(tester, foodCard(carry: true));
    final icon = tester.widget<Icon>(find.byKey(BudgetCard.carryKey));
    expect(icon.icon, PhosphorIconsRegular.arrowBendDownRight);
    expect(icon.semanticLabel, l10n.budgetCarryOnSemantics);
    expect(find.bySemanticsLabel(l10n.budgetCarryOnSemantics), findsOneWidget);

    await pump(tester, foodCard());
    expect(find.byKey(BudgetCard.carryKey), findsNothing);
    handle.dispose();
  });

  testWidgets('holds at a text scale of 2.0 with every extra', (tester) async {
    tester.view.devicePixelRatio = 3;
    tester.view.physicalSize = const Size(360 * 3, 740 * 3);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pump(
      tester,
      foodCard(carried: 8000, daysLeft: 12, streak: 12, carry: true),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('with onTap the card is one button node with a tap action and '
      'one merged label', (tester) async {
    final handle = tester.ensureSemantics();
    var taps = 0;
    await tester.pumpWidget(
      budgetHarness(
        BudgetCard(data: foodCard(spent: 4800, streak: 3), onTap: () => taps++),
      ),
    );
    final node = tester.getSemantics(
      find.descendant(
        of: find.byType(BudgetCard),
        matching: find.byType(InkWell),
      ),
    );
    final data = node.getSemanticsData();
    expect(node.flagsCollection.isButton, isTrue);
    expect(data.hasAction(SemanticsAction.tap), isTrue);
    expect(data.label, startsWith('Food budget'));
    expect(data.label, contains(l10n.budgetDaysLeft(12)));
    expect(data.label, contains(l10n.budgetStreakSemantics(3)));
    // The streak is part of the card's label, not a node of its own.
    expect(find.bySemanticsLabel(l10n.budgetStreakSemantics(3)), findsNothing);

    await tester.tap(find.byType(BudgetCard));
    expect(taps, 1);
    handle.dispose();
  });

  testWidgets('without onTap the card is not a button', (tester) async {
    final handle = tester.ensureSemantics();
    await pump(tester, foodCard(spent: 4800));
    expect(find.byType(InkWell), findsNothing);
    handle.dispose();
  });
}
