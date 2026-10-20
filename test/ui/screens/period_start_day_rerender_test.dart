import 'package:budgetmane/data/db/app_database.dart';
import 'package:budgetmane/domain/budget/model/budget.dart';
import 'package:budgetmane/domain/ledger/model/transaction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_direction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_origin.dart';
import 'package:budgetmane/domain/ledger/model/transaction_status.dart';
import 'package:budgetmane/domain/money/model/money.dart';
import 'package:budgetmane/l10n/app_localizations.dart';
import 'package:budgetmane/main.dart';
import 'package:budgetmane/state/budget/budget_repository_provider.dart';
import 'package:budgetmane/state/categories/categories_provider.dart';
import 'package:budgetmane/state/clock_provider.dart';
import 'package:budgetmane/state/database_provider.dart';
import 'package:budgetmane/state/settings/settings_provider.dart';
import 'package:budgetmane/state/transactions/transactions_provider.dart';
import 'package:budgetmane/ui/screens/budget_detail/budget_detail_screen.dart';
import 'package:budgetmane/ui/screens/budgets/budgets_screen.dart';
import 'package:budgetmane/ui/shell/registrations.dart';
import 'package:budgetmane/ui/widgets/budget_card.dart';
import 'package:budgetmane/ui/widgets/status_chip.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fixed_clock.dart';
import '../../support/onboarded.dart';
import '../../support/still_clock_tick.dart';
import '../../support/test_database.dart';
import '../shell/shell_harness.dart' show english;

int istMs(int y, int m, int d, [int h = 0, int min = 0]) =>
    localMs(ist, y, m, d, h, min);

Money inr(int rupees) => Money(rupees * 100, 'INR');

/// Story 2.10: after a `periodStartDay` change the Budgets card and Budget
/// detail render the re-derived values on the next frame. The scenario and
/// its values are the story spec's (see `period_start_day_rederive_test`).
void main() {
  // 2026-10-16 09:00 IST.
  final now = istMs(2026, 10, 16, 9);
  late AppLocalizations l10n;
  late AppDatabase db;
  late MutableClock clock;
  late ProviderContainer container;
  late Budget food;

  setUpAll(() async {
    l10n = await english();
    WidgetController.hitTestWarningShouldBeFatal = true;
  });

  setUp(() async {
    db = openTestDatabase();
    clock = MutableClock(now, offsetAt: fixedZone(ist));
    container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        clockProvider.overrideWithValue(clock),
        stillClockTickOverride(),
      ],
    );
    await container.read(categoryRepositoryProvider).seedIfEmpty();
    await markOnboarded(container);
    final foodId = (await db.select(db.categories).get())
        .singleWhere((c) => c.slug == 'food')
        .id;

    clock.now = istMs(2026, 7, 1, 8);
    food = await container
        .read(budgetRepositoryProvider)
        .create(categoryId: foodId, limit: inr(8000), carryPenalty: true);
    clock.now = now;

    final debits = <(int, int)>[
      (istMs(2026, 7, 20, 10), 2000),
      (istMs(2026, 8, 10, 10), 4500),
      (istMs(2026, 8, 25, 10), 4500),
      (istMs(2026, 9, 20, 10), 3000),
      (istMs(2026, 10, 12, 10), 6000),
      (istMs(2026, 10, 15, 12), 500),
    ];
    for (final (i, (at, rupees)) in debits.indexed) {
      await container
          .read(transactionRepositoryProvider)
          .restore(
            Transaction(
              id: 'debit-$i',
              direction: TransactionDirection.debit,
              amount: inr(rupees),
              merchant: 'Shop $i',
              categoryId: foodId,
              occurredAt: at,
              createdAt: at,
              origin: TransactionOrigin.manual,
              status: TransactionStatus.manual,
            ),
          );
    }
  });

  tearDown(() async {
    container.dispose();
    await db.close();
  });

  void useTallView(WidgetTester tester) {
    tester.view.devicePixelRatio = 2;
    tester.view.physicalSize = const Size(400 * 2, 1800 * 2);
    addTearDown(tester.view.reset);
  }

  /// Lets drift's watch streams deliver, then settles.
  Future<void> settle(WidgetTester tester) async {
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
  }

  Future<void> setDay(WidgetTester tester, int day) async {
    await tester.runAsync(
      () => container.read(settingsProvider.notifier).setPeriodStartDay(day),
    );
    await settle(tester);
  }

  String textOf(WidgetTester tester, Key key) =>
      tester.widget<Text>(find.byKey(key)).data!;

  Finder cardText(String text) =>
      find.descendant(of: find.byType(BudgetCard), matching: find.text(text));

  Finder chip(int startUtcMs, String label) => find.descendant(
    of: find.byKey(BudgetDetailScreen.pastRowKey(startUtcMs)),
    matching: find.descendant(
      of: find.byType(StatusChip),
      matching: find.text(label),
    ),
  );

  testWidgets('the Budgets card and Budget detail follow 1 → 15', (
    tester,
  ) async {
    useTallView(tester);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: BudgetManeApp(registrations: buildRegistrations()),
      ),
    );
    await settle(tester);
    await tester.tap(find.text(l10n.budgetTab));
    await tester.pumpAndSettle();

    expect(cardText('₹1,500 / ₹8,000'), findsOneWidget);
    await setDay(tester, 15);
    expect(cardText('₹1,500 / ₹8,000'), findsNothing);
    expect(cardText('₹6,500 / ₹7,000'), findsOneWidget);

    await setDay(tester, 1);
    expect(cardText('₹1,500 / ₹8,000'), findsOneWidget);
    await tester.tap(find.byKey(BudgetsScreen.cardKey(food.id)));
    await settle(tester);
    expect(textOf(tester, BudgetDetailScreen.heroKey), '₹1,500');
    expect(textOf(tester, BudgetDetailScreen.periodKey), 'HP · Oct 1 – Oct 31');
    expect(
      textOf(tester, BudgetDetailScreen.streakKey),
      '1 period survived in a row',
    );
    expect(find.byKey(BudgetDetailScreen.carriedKey), findsNothing);
    expect(chip(istMs(2026, 9, 1), 'Survived'), findsOneWidget);
    expect(chip(istMs(2026, 8, 1), 'Debt'), findsOneWidget);
    expect(chip(istMs(2026, 7, 1, 8), 'Partial'), findsOneWidget);

    await setDay(tester, 15);
    expect(textOf(tester, BudgetDetailScreen.heroKey), '₹6,500');
    expect(
      textOf(tester, BudgetDetailScreen.periodKey),
      'HP · Oct 15 – Nov 14',
    );
    expect(
      textOf(tester, BudgetDetailScreen.streakKey),
      '2 periods survived in a row',
    );
    expect(
      textOf(tester, BudgetDetailScreen.carriedKey),
      '₹1,000 carried from Sep 15 – Oct 14.',
    );
    expect(
      find.byKey(BudgetDetailScreen.pastRowKey(istMs(2026, 9, 1))),
      findsNothing,
    );
    expect(chip(istMs(2026, 9, 15), 'In grace'), findsOneWidget);
    expect(chip(istMs(2026, 8, 15), 'Survived'), findsOneWidget);
    expect(chip(istMs(2026, 7, 15), 'Survived'), findsOneWidget);
    expect(chip(istMs(2026, 7, 1, 8), 'Partial'), findsOneWidget);
  });
}
