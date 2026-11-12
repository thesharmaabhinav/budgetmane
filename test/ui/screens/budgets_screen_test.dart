import 'package:budgetmane/data/db/app_database.dart';
import 'package:budgetmane/domain/ledger/model/transaction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_direction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_origin.dart';
import 'package:budgetmane/domain/ledger/model/transaction_status.dart';
import 'package:budgetmane/domain/money/model/money.dart';
import 'package:budgetmane/l10n/app_localizations.dart';
import 'package:budgetmane/main.dart';
import 'package:budgetmane/domain/budget/model/budget_view.dart';
import 'package:budgetmane/state/budget/budget_repository_provider.dart';
import 'package:budgetmane/state/budget/budget_views_provider.dart';
import 'package:budgetmane/state/settings/settings_provider.dart';
import 'package:budgetmane/state/categories/categories_provider.dart';
import 'package:budgetmane/state/clock_provider.dart';
import 'package:budgetmane/state/database_provider.dart';
import 'package:budgetmane/state/transactions/transactions_provider.dart';
import 'package:budgetmane/ui/screens/budget_detail/ended_budget_detail_screen.dart';
import 'package:budgetmane/ui/screens/budget_sheet/budget_sheet.dart';
import 'package:budgetmane/ui/screens/budgets/budgets_screen.dart';
import 'package:budgetmane/ui/screens/settings/currency_sheet.dart';
import 'package:budgetmane/ui/shell/nav_pill.dart';
import 'package:budgetmane/ui/shell/registrations.dart';
import 'package:budgetmane/ui/widgets/budget_card.dart';
import 'package:budgetmane/ui/widgets/health_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../support/fixed_clock.dart';
import '../../support/onboarded.dart';
import '../../support/still_clock_tick.dart';
import '../../support/test_database.dart';
import '../shell/shell_harness.dart' show english;

int istMs(int y, int m, int d, [int h = 0, int min = 0]) =>
    localMs(ist, y, m, d, h, min);

void main() {
  // 2026-10-20 09:00 IST: 12 local dates left in October.
  final now = istMs(2026, 10, 20, 9);
  late AppLocalizations l10n;
  late AppDatabase db;
  late MutableClock clock;
  late ProviderContainer container;
  late Map<String, String> ids;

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
    ids = {for (final c in await db.select(db.categories).get()) c.slug: c.id};
  });

  tearDown(() async {
    container.dispose();
    await db.close();
  });

  /// A tall phone, so the whole sheet fits above the nav pill.
  void useTallView(WidgetTester tester) {
    tester.view.devicePixelRatio = 2;
    tester.view.physicalSize = const Size(400 * 2, 1400 * 2);
    addTearDown(tester.view.reset);
  }

  /// Starts a budget on [slug] early in October, so October spends count.
  Future<void> budget(
    WidgetTester tester,
    String slug,
    int limitRupees, {
    bool carry = false,
  }) => tester.runAsync(() async {
    final previous = clock.now;
    clock.now = istMs(2026, 10, 1, 8);
    try {
      await container
          .read(budgetRepositoryProvider)
          .create(
            categoryId: ids[slug]!,
            limit: Money(limitRupees * 100, 'INR'),
            carryPenalty: carry,
          );
    } finally {
      clock.now = previous;
    }
  });

  /// Ends the active budget on [slug] at [on].
  Future<String> endBudget(WidgetTester tester, String slug, int on) => tester
      .runAsync(() async {
        final row = (await db.select(db.budgets).get()).singleWhere(
          (b) => b.categoryId == ids[slug] && b.endedAt == null,
        );
        final previous = clock.now;
        clock.now = on;
        try {
          await container.read(budgetRepositoryProvider).end(row.id);
        } finally {
          clock.now = previous;
        }
        return row.id;
      })
      .then((id) => id!);

  var txCount = 0;
  Future<void> spend(WidgetTester tester, String slug, int rupees) =>
      tester.runAsync(
        () => container
            .read(transactionRepositoryProvider)
            .restore(
              Transaction(
                id: 'tx-${txCount++}',
                direction: TransactionDirection.debit,
                amount: Money(rupees * 100, 'INR'),
                merchant: 'Shop',
                categoryId: ids[slug]!,
                occurredAt: istMs(2026, 10, 19, 12),
                createdAt: istMs(2026, 10, 19, 12),
                origin: TransactionOrigin.manual,
                status: TransactionStatus.manual,
              ),
            ),
      );

  Future<void> openBudgets(WidgetTester tester) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: BudgetManeApp(registrations: buildRegistrations()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.budgetTab));
    await tester.pumpAndSettle();
  }

  /// Lets drift's watch streams deliver, then settles.
  Future<void> settle(WidgetTester tester) async {
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
  }

  Future<void> tapInSheet(WidgetTester tester, Finder finder) async {
    await tester.pumpAndSettle();
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> openSheet(WidgetTester tester) async {
    await tester.ensureVisible(find.byKey(BudgetsScreen.newKey));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(BudgetsScreen.newKey));
    await tester.pumpAndSettle();
    expect(find.byType(BudgetSheet), findsOneWidget);
  }

  Future<void> save(WidgetTester tester) async {
    await tapInSheet(tester, find.byKey(BudgetSheet.saveKey));
    await settle(tester);
  }

  Finder inPill(Finder f) =>
      find.descendant(of: find.byType(NavPill), matching: f);

  Finder cardText(String text) =>
      find.descendant(of: find.byType(BudgetCard), matching: find.text(text));

  testWidgets('the pill shows Budgets between Home and You; it opens the '
      'Budgets screen', (tester) async {
    useTallView(tester);
    await openBudgets(tester);
    final home = tester.getCenter(inPill(find.text(l10n.appTabHome))).dx;
    final budgets = tester.getCenter(inPill(find.text(l10n.budgetTab))).dx;
    final you = tester.getCenter(inPill(find.text(l10n.appTabYou))).dx;
    expect(home, lessThan(budgets));
    expect(budgets, lessThan(you));
    expect(inPill(find.byIcon(PhosphorIconsFill.heart)), findsOneWidget);
    expect(find.byType(BudgetsScreen), findsOneWidget);
    expect(find.text(l10n.budgetTitle), findsWidgets);

    await tester.tap(find.text(l10n.appTabHome));
    await tester.pumpAndSettle();
    expect(inPill(find.byIcon(PhosphorIconsRegular.heart)), findsOneWidget);
  });

  testWidgets('a failing source shows budgetLoadFailed', (tester) async {
    useTallView(tester);
    final failing = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        clockProvider.overrideWithValue(clock),
        stillClockTickOverride(),
        budgetViewsProvider.overrideWithValue(
          AsyncError<List<BudgetView>>(StateError('boom'), StackTrace.empty),
        ),
      ],
    );
    addTearDown(failing.dispose);
    // setUp already stored onboardingDone in this database.
    await tester.runAsync(() => failing.read(settingsProvider.notifier).load());
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: failing,
        child: BudgetManeApp(registrations: buildRegistrations()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.budgetTab));
    await settle(tester);
    expect(find.byKey(BudgetsScreen.errorKey), findsOneWidget);
    expect(find.text(l10n.budgetLoadFailed), findsOneWidget);
    expect(find.byType(BudgetCard), findsNothing);
    expect(find.text(l10n.budgetEmpty), findsNothing);
    // Unmount before the container goes, as the tree holds it.
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('no budgets: the empty prompt and an enabled New budget', (
    tester,
  ) async {
    useTallView(tester);
    await openBudgets(tester);
    expect(find.text(l10n.budgetEmpty), findsOneWidget);
    expect(find.byType(BudgetCard), findsNothing);
    final button = tester.widget<FilledButton>(
      find.descendant(
        of: find.byKey(BudgetsScreen.newKey),
        matching: find.byType(FilledButton),
      ),
    );
    expect(button.onPressed, isNotNull);
    expect(find.byKey(BudgetsScreen.allBudgetedKey), findsNothing);
  });

  testWidgets('no ended budgets: no "Ended budgets" header (matrix)', (
    tester,
  ) async {
    useTallView(tester);
    await budget(tester, 'food', 8000);
    await openBudgets(tester);
    await settle(tester);
    expect(find.byType(BudgetCard), findsOneWidget);
    expect(find.byKey(BudgetsScreen.endedHeaderKey), findsNothing);
    expect(find.text(l10n.budgetEndedTitle.toUpperCase()), findsNothing);
  });

  testWidgets('ended budgets list newest first after New budget, each one '
      'button with its dates; a tap opens the read-only detail', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    useTallView(tester);
    await budget(tester, 'food', 8000);
    await budget(tester, 'travel', 5000);
    await budget(tester, 'groceries', 3000);
    final travel = await endBudget(tester, 'travel', istMs(2026, 10, 10, 12));
    final food = await endBudget(tester, 'food', now);
    await openBudgets(tester);
    await settle(tester);

    expect(find.byType(BudgetCard), findsOneWidget);
    final header = find.byKey(BudgetsScreen.endedHeaderKey);
    expect(header, findsOneWidget);
    expect(find.text(l10n.budgetEndedTitle.toUpperCase()), findsOneWidget);
    final newButton = tester.getTopLeft(find.byKey(BudgetsScreen.newKey));
    expect(tester.getTopLeft(header).dy, greaterThan(newButton.dy));

    final foodRow = find.byKey(BudgetsScreen.endedRowKey(food));
    final travelRow = find.byKey(BudgetsScreen.endedRowKey(travel));
    expect(
      tester.getTopLeft(foodRow).dy,
      lessThan(tester.getTopLeft(travelRow).dy),
    );
    expect(
      find.descendant(of: foodRow, matching: find.text('Food & dining')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: foodRow, matching: find.text('Oct 1 – Oct 20')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: travelRow, matching: find.text('Oct 1 – Oct 10')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: foodRow,
        matching: find.byIcon(PhosphorIconsRegular.caretRight),
      ),
      findsOneWidget,
    );
    expect(
      tester.getSemantics(foodRow),
      isSemantics(
        label: 'Food & dining\nOct 1 – Oct 20',
        isButton: true,
        hasTapAction: true,
      ),
    );

    await tester.tap(foodRow);
    await settle(tester);
    expect(find.byType(EndedBudgetDetailScreen), findsOneWidget);
    handle.dispose();
  });

  testWidgets('Food 8000 with 4800 spent and Travel 5000 list by name, then '
      'New budget', (tester) async {
    useTallView(tester);
    await budget(tester, 'travel', 5000);
    await budget(tester, 'food', 8000);
    await spend(tester, 'food', 4800);
    await openBudgets(tester);
    await settle(tester);

    expect(find.byType(BudgetCard), findsNWidgets(2));
    expect(find.text(l10n.budgetEmpty), findsNothing);
    expect(cardText('₹3,200 / ₹8,000'), findsOneWidget);
    expect(cardText('₹5,000 / ₹5,000'), findsOneWidget);
    expect(cardText('12 days left'), findsNWidgets(2));
    final food = tester.getTopLeft(find.text('Food & dining')).dy;
    final travel = tester.getTopLeft(find.text('Travel')).dy;
    final button = tester.getTopLeft(find.byKey(BudgetsScreen.newKey)).dy;
    expect(food, lessThan(travel));
    expect(travel, lessThan(button));
  });

  testWidgets('a debit in the category updates the bar live', (tester) async {
    useTallView(tester);
    await budget(tester, 'food', 8000);
    await openBudgets(tester);
    await settle(tester);
    expect(cardText('₹8,000 / ₹8,000'), findsOneWidget);

    await spend(tester, 'food', 450);
    await settle(tester);
    expect(cardText('₹7,550 / ₹8,000'), findsOneWidget);
  });

  testWidgets('every category budgeted: New budget is disabled with the '
      'notice', (tester) async {
    useTallView(tester);
    // Taller still, so all nine budget cards and the New button are built.
    tester.view.physicalSize = const Size(400 * 2, 2000 * 2);
    for (final slug in ids.keys) {
      await budget(tester, slug, 100);
    }
    await openBudgets(tester);
    await settle(tester);
    final button = tester.widget<FilledButton>(
      find.descendant(
        of: find.byKey(BudgetsScreen.newKey),
        matching: find.byType(FilledButton),
      ),
    );
    expect(button.onPressed, isNull);
    await tester.ensureVisible(find.byKey(BudgetsScreen.allBudgetedKey));
    expect(find.text(l10n.budgetAllBudgeted), findsOneWidget);
  });

  testWidgets('create Food in INR at 8000 with carry: the sheet closes and '
      'the card shows ₹8,000 / ₹8,000 with the carry icon', (tester) async {
    useTallView(tester);
    await openBudgets(tester);
    await openSheet(tester);

    final currency = tester.widget<Semantics>(
      find
          .descendant(
            of: find.byKey(BudgetSheet.currencyKey),
            matching: find.byType(Semantics),
          )
          .first,
    );
    expect(
      currency.properties.label,
      l10n.budgetCurrencySemantics('INR', l10n.settingsCurrencyName('INR')),
    );
    expect(find.text(l10n.budgetCarryHint), findsOneWidget);
    final toggle = tester.widget<Switch>(
      find.descendant(
        of: find.byKey(BudgetSheet.carryKey),
        matching: find.byType(Switch),
      ),
    );
    expect(toggle.value, isFalse);

    await tapInSheet(tester, find.byKey(BudgetSheet.categoryKey(ids['food']!)));
    await tester.enterText(find.byKey(BudgetSheet.limitFieldKey), '8000');
    await tapInSheet(tester, find.byKey(BudgetSheet.carryKey));
    await save(tester);

    expect(find.byType(BudgetSheet), findsNothing);
    expect(find.byType(BudgetCard), findsOneWidget);
    expect(cardText('₹8,000 / ₹8,000'), findsOneWidget);
    expect(find.byKey(BudgetCard.carryKey), findsOneWidget);
    final rows = await db.select(db.budgets).get();
    expect(rows.single.categoryId, ids['food']);
    expect(rows.single.currency, 'INR');
    expect(rows.single.carryPenalty, isTrue);
    final limit = (await db.select(db.budgetLimits).get()).single;
    expect(limit.limitMinor, 800000);
  });

  testWidgets('the currency can be changed from the default', (tester) async {
    useTallView(tester);
    await openBudgets(tester);
    await openSheet(tester);
    await tapInSheet(tester, find.byKey(BudgetSheet.currencyKey));
    expect(find.byType(CurrencySheet), findsOneWidget);
    await tester.enterText(
      find.descendant(
        of: find.byType(CurrencySheet),
        matching: find.byType(TextField),
      ),
      'USD',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(CurrencySheet.codeKey('USD')));
    await tester.pumpAndSettle();
    expect(find.byType(CurrencySheet), findsNothing);

    await tapInSheet(
      tester,
      find.byKey(BudgetSheet.categoryKey(ids['travel']!)),
    );
    await tester.enterText(find.byKey(BudgetSheet.limitFieldKey), '12.50');
    await save(tester);

    expect(find.byType(BudgetSheet), findsNothing);
    expect(cardText('\$12.50 / \$12.50'), findsOneWidget);
    final limit = (await db.select(db.budgetLimits).get()).single;
    expect((limit.limitMinor, limit.currency), (1250, 'USD'));
  });

  testWidgets('a bad limit shows inline under the field; the sheet stays', (
    tester,
  ) async {
    useTallView(tester);
    await openBudgets(tester);
    await openSheet(tester);
    await tapInSheet(tester, find.byKey(BudgetSheet.categoryKey(ids['food']!)));

    for (final (text, message) in [
      ('', l10n.budgetLimitInvalid),
      ('0', l10n.budgetLimitInvalid),
      ('12.345', l10n.budgetLimitTooManyDecimals('INR', 2)),
    ]) {
      await tester.enterText(find.byKey(BudgetSheet.limitFieldKey), text);
      await save(tester);
      expect(find.byType(BudgetSheet), findsOneWidget, reason: text);
      expect(
        find.descendant(
          of: find.byKey(BudgetSheet.limitFieldKey),
          matching: find.text(message),
        ),
        findsOneWidget,
        reason: text,
      );
    }
    expect(await db.select(db.budgets).get(), isEmpty);
  });

  testWidgets('saving without a category shows "Pick a category."', (
    tester,
  ) async {
    useTallView(tester);
    await openBudgets(tester);
    await openSheet(tester);
    await tester.enterText(find.byKey(BudgetSheet.limitFieldKey), '8000');
    await save(tester);
    expect(find.byType(BudgetSheet), findsOneWidget);
    expect(find.byKey(BudgetSheet.categoryErrorKey), findsOneWidget);
    expect(find.text(l10n.budgetCategoryEmpty), findsOneWidget);

    await tapInSheet(tester, find.byKey(BudgetSheet.categoryKey(ids['food']!)));
    expect(find.byKey(BudgetSheet.categoryErrorKey), findsNothing);
    expect(await db.select(db.budgets).get(), isEmpty);
  });

  testWidgets('a storage failure shows inline; the sheet stays', (
    tester,
  ) async {
    useTallView(tester);
    await openBudgets(tester);
    await tester.runAsync(
      () => db.customStatement(
        'CREATE TEMP TRIGGER fail_budgets BEFORE INSERT ON budgets '
        "BEGIN SELECT RAISE(ABORT, 'write refused'); END;",
      ),
    );
    await openSheet(tester);
    await tapInSheet(tester, find.byKey(BudgetSheet.categoryKey(ids['food']!)));
    await tester.enterText(find.byKey(BudgetSheet.limitFieldKey), '8000');
    await save(tester);

    expect(find.byType(BudgetSheet), findsOneWidget);
    expect(find.byKey(BudgetSheet.saveFailedKey), findsOneWidget);
    expect(find.text(l10n.budgetSaveFailed), findsOneWidget);
    expect(await db.select(db.budgets).get(), isEmpty);
  });

  testWidgets('the picker offers neither a budgeted nor an archived '
      'category', (tester) async {
    useTallView(tester);
    await budget(tester, 'food', 8000);
    await tester.runAsync(
      () => container
          .read(categoryRepositoryProvider)
          .archive(ids['shopping']!, now),
    );
    await openBudgets(tester);
    await settle(tester);
    await openSheet(tester);
    expect(find.byKey(BudgetSheet.categoryKey(ids['food']!)), findsNothing);
    expect(find.byKey(BudgetSheet.categoryKey(ids['shopping']!)), findsNothing);
    expect(find.byKey(BudgetSheet.categoryKey(ids['travel']!)), findsOneWidget);
  });

  group('at a text scale of 2.0', () {
    setUp(() {
      TestWidgetsFlutterBinding
              .instance
              .platformDispatcher
              .textScaleFactorTestValue =
          2.0;
    });
    tearDown(() {
      TestWidgetsFlutterBinding.instance.platformDispatcher
          .clearTextScaleFactorTestValue();
    });

    /// A small phone: 360 x 740 dp.
    void usePhone(WidgetTester tester) {
      tester.view.devicePixelRatio = 3;
      tester.view.physicalSize = const Size(360 * 3, 740 * 3);
      addTearDown(tester.view.reset);
    }

    Future<void> checkGuidelines(WidgetTester tester) async {
      expect(tester.takeException(), isNull);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));
    }

    testWidgets('the Budgets tab with cards passes', (tester) async {
      final handle = tester.ensureSemantics();
      usePhone(tester);
      await budget(tester, 'food', 8000, carry: true);
      await budget(tester, 'travel', 5000);
      await spend(tester, 'travel', 6200);
      await openBudgets(tester);
      await settle(tester);
      expect(find.byType(HealthBar), findsNWidgets(2));
      await checkGuidelines(tester);
      await tester.drag(find.byType(BudgetsScreen), const Offset(0, -2000));
      await tester.pumpAndSettle();
      await checkGuidelines(tester);
      handle.dispose();
    });

    testWidgets('the Budgets tab with ended rows passes', (tester) async {
      final handle = tester.ensureSemantics();
      usePhone(tester);
      await budget(tester, 'food', 8000);
      await budget(tester, 'travel', 5000);
      await endBudget(tester, 'food', now);
      await endBudget(tester, 'travel', now);
      await openBudgets(tester);
      await settle(tester);
      await checkGuidelines(tester);
      await tester.drag(find.byType(BudgetsScreen), const Offset(0, -2000));
      await tester.pumpAndSettle();
      expect(find.byKey(BudgetsScreen.endedHeaderKey), findsOneWidget);
      await checkGuidelines(tester);
      handle.dispose();
    });

    testWidgets('the sheet with every error passes and does not overflow', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      usePhone(tester);
      await openBudgets(tester);
      await openSheet(tester);
      await tester.enterText(find.byKey(BudgetSheet.limitFieldKey), '1.234');
      await save(tester);
      expect(find.byKey(BudgetSheet.categoryErrorKey), findsOneWidget);
      await checkGuidelines(tester);
      await tester.drag(
        find.byType(BudgetSheet),
        const Offset(0, -3000),
        warnIfMissed: false,
      );
      await tester.pumpAndSettle();
      await checkGuidelines(tester);
      handle.dispose();
    });
  });
}
