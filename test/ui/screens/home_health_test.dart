import 'package:budgetmane/data/db/app_database.dart';
import 'package:budgetmane/domain/budget/model/budget.dart';
import 'package:budgetmane/domain/budget/model/budget_view.dart';
import 'package:budgetmane/domain/ledger/model/category.dart';
import 'package:budgetmane/domain/ledger/model/transaction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_direction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_origin.dart';
import 'package:budgetmane/domain/ledger/model/transaction_status.dart';
import 'package:budgetmane/domain/money/model/money.dart';
import 'package:budgetmane/l10n/app_localizations.dart';
import 'package:budgetmane/main.dart';
import 'package:budgetmane/state/budget/budget_repository_provider.dart';
import 'package:budgetmane/state/budget/budget_views_provider.dart';
import 'package:budgetmane/state/budget/budgets_provider.dart';
import 'package:budgetmane/state/categories/categories_provider.dart';
import 'package:budgetmane/state/clock_provider.dart';
import 'package:budgetmane/state/database_provider.dart';
import 'package:budgetmane/state/settings/settings_provider.dart';
import 'package:budgetmane/state/transactions/transactions_provider.dart';
import 'package:budgetmane/ui/screens/budget_detail/budget_detail_screen.dart';
import 'package:budgetmane/ui/screens/budget_sheet/budget_sheet.dart';
import 'package:budgetmane/ui/screens/budgets/budgets_screen.dart';
import 'package:budgetmane/ui/screens/home/health_card.dart';
import 'package:budgetmane/ui/screens/home/home_screen.dart';
import 'package:budgetmane/ui/screens/home/recent_slot.dart';
import 'package:budgetmane/ui/screens/home/totals_slot.dart';
import 'package:budgetmane/ui/shell/registrations.dart';
import 'package:budgetmane/ui/theme/app_colors.dart';
import 'package:budgetmane/ui/widgets/health_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/contrast.dart';
import '../../support/fixed_clock.dart';
import '../../support/onboarded.dart';
import '../../support/still_clock_tick.dart';
import '../../support/test_database.dart';
import '../shell/shell_harness.dart' show english;

int istMs(int y, int m, int d, [int h = 0, int min = 0]) =>
    localMs(ist, y, m, d, h, min);

void main() {
  // 2026-10-20 09:00 IST.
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

  /// A tall phone, so the card, totals and recent rows all fit.
  void useTallView(WidgetTester tester) {
    tester.view.devicePixelRatio = 2;
    tester.view.physicalSize = const Size(400 * 2, 1600 * 2);
    addTearDown(tester.view.reset);
  }

  /// Starts a budget on [slug] early in October, so October spends count.
  Future<Budget> budget(WidgetTester tester, String slug, int limitRupees) =>
      tester
          .runAsync(() async {
            final previous = clock.now;
            clock.now = istMs(2026, 10, 1, 8);
            try {
              return await container
                  .read(budgetRepositoryProvider)
                  .create(
                    categoryId: ids[slug]!,
                    limit: Money(limitRupees * 100, 'INR'),
                    carryPenalty: false,
                  );
            } finally {
              clock.now = previous;
            }
          })
          .then((b) => b!);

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

  /// Lets drift's watch streams deliver, then settles.
  Future<void> settle(WidgetTester tester) async {
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
  }

  Future<void> openHome(WidgetTester tester, [ProviderContainer? c]) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: c ?? container,
        child: BudgetManeApp(registrations: buildRegistrations()),
      ),
    );
    await settle(tester);
  }

  Text textOf(WidgetTester tester, Key key) =>
      tester.widget<Text>(find.byKey(key));

  Finder barOf(String budgetId) => find.byKey(HealthCard.barKey(budgetId));

  testWidgets('two budgets: 70% in hpHealthy, Healthy, Food then Travel; '
      'the card sits above the totals and recent slots', (tester) async {
    useTallView(tester);
    final travel = await budget(tester, 'travel', 5000);
    final food = await budget(tester, 'food', 8000);
    await spend(tester, 'food', 4800);
    await openHome(tester);

    final percent = textOf(tester, HealthCard.percentKey);
    expect(percent.data, '70%');
    expect(percent.style!.color, AppColors.light.hpHealthy);
    final band = textOf(tester, HealthCard.bandKey);
    expect(band.data, 'Healthy');
    expect(band.style!.color, AppColors.light.inkSecondary);
    expect(find.text(l10n.budgetOverallTitle.toUpperCase()), findsOneWidget);

    expect(find.byType(HealthBar), findsNWidgets(2));
    final foodY = tester.getTopLeft(barOf(food.id)).dy;
    final travelY = tester.getTopLeft(barOf(travel.id)).dy;
    expect(foodY, lessThan(travelY));

    final cardBottom = tester.getBottomLeft(find.byType(HealthCard)).dy;
    final totalsTop = tester.getTopLeft(find.byKey(TotalsSlot.debitsKey)).dy;
    expect(cardBottom, lessThanOrEqualTo(totalsTop));
    expect(find.byType(TotalsSlot), findsOneWidget);
    expect(find.byType(RecentSlot), findsOneWidget);
    expect(find.text('−₹4,800'), findsWidgets);
  });

  testWidgets('one budget at 0.25: 25% in hpLow, Low', (tester) async {
    useTallView(tester);
    await budget(tester, 'food', 1000);
    await spend(tester, 'food', 750);
    await openHome(tester);
    final percent = textOf(tester, HealthCard.percentKey);
    expect(percent.data, '25%');
    expect(percent.style!.color, AppColors.light.hpLow);
    expect(textOf(tester, HealthCard.bandKey).data, 'Low');
  });

  testWidgets('a mean of -0.15: 0% in hpDebt, Debt, read as one header', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    useTallView(tester);
    await budget(tester, 'food', 1000);
    await budget(tester, 'travel', 1000);
    await spend(tester, 'food', 1500);
    await spend(tester, 'travel', 800);
    await openHome(tester);
    final percent = textOf(tester, HealthCard.percentKey);
    expect(percent.data, '0%');
    expect(percent.style!.color, AppColors.light.hpDebt);
    expect(textOf(tester, HealthCard.bandKey).data, 'Debt');
    expect(
      find.bySemanticsLabel('Overall health, 0 percent, in debt'),
      findsOneWidget,
    );
    final node = tester.getSemantics(
      find.bySemanticsLabel('Overall health, 0 percent, in debt'),
    );
    expect(node.flagsCollection.isHeader, isTrue);
    handle.dispose();
  });

  testWidgets('a mean of 0.396 floors to 39%, Low', (tester) async {
    useTallView(tester);
    await budget(tester, 'food', 1000);
    await spend(tester, 'food', 604);
    await openHome(tester);
    expect(textOf(tester, HealthCard.percentKey).data, '39%');
    expect(textOf(tester, HealthCard.bandKey).data, 'Low');
  });

  testWidgets('no budgets: the empty prompt and an enabled New budget that '
      'opens the Budget sheet; totals and recent still show', (tester) async {
    useTallView(tester);
    await spend(tester, 'food', 450);
    await openHome(tester);
    expect(find.byKey(HealthCard.emptyKey), findsOneWidget);
    expect(find.text(l10n.budgetEmpty), findsOneWidget);
    expect(find.byKey(HealthCard.percentKey), findsNothing);
    expect(find.byType(HealthBar), findsNothing);
    expect(find.byKey(TotalsSlot.debitsKey), findsOneWidget);
    expect(find.byType(RecentSlot), findsOneWidget);

    final button = tester.widget<FilledButton>(
      find.descendant(
        of: find.byKey(HealthCard.newKey),
        matching: find.byType(FilledButton),
      ),
    );
    expect(button.onPressed, isNotNull);
    await tester.tap(find.byKey(HealthCard.newKey));
    await tester.pumpAndSettle();
    expect(find.byType(BudgetSheet), findsOneWidget);
  });

  testWidgets('no free category, or still loading: New budget is disabled', (
    tester,
  ) async {
    useTallView(tester);
    for (final free in <AsyncValue<List<Category>>>[
      const AsyncData([]),
      const AsyncLoading(),
    ]) {
      final c = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(clock),
          stillClockTickOverride(),
          budgetableCategoriesProvider.overrideWithValue(free),
        ],
      );
      await tester.runAsync(() => c.read(settingsProvider.notifier).load());
      await openHome(tester, c);
      expect(find.byKey(HealthCard.emptyKey), findsOneWidget, reason: '$free');
      final button = tester.widget<FilledButton>(
        find.descendant(
          of: find.byKey(HealthCard.newKey),
          matching: find.byType(FilledButton),
        ),
      );
      expect(button.onPressed, isNull, reason: '$free');
      // Unmount before the container goes, as the tree holds it.
      await tester.pumpWidget(const SizedBox());
      c.dispose();
    }
  });

  testWidgets('ending Travel leaves 40% and only the Food bar; ending Food '
      'leaves the empty state', (tester) async {
    useTallView(tester);
    final food = await budget(tester, 'food', 8000);
    final travel = await budget(tester, 'travel', 5000);
    await spend(tester, 'food', 4800);
    await openHome(tester);
    expect(textOf(tester, HealthCard.percentKey).data, '70%');

    await tester.runAsync(
      () => container.read(budgetRepositoryProvider).end(travel.id),
    );
    await settle(tester);
    expect(textOf(tester, HealthCard.percentKey).data, '40%');
    expect(textOf(tester, HealthCard.bandKey).data, 'Healthy');
    expect(find.byType(HealthBar), findsOneWidget);
    expect(barOf(food.id), findsOneWidget);
    expect(barOf(travel.id), findsNothing);

    await tester.runAsync(
      () => container.read(budgetRepositoryProvider).end(food.id),
    );
    await settle(tester);
    expect(find.byKey(HealthCard.emptyKey), findsOneWidget);
    expect(find.byKey(HealthCard.percentKey), findsNothing);
    expect(find.byType(HealthBar), findsNothing);
  });

  testWidgets('tapping the Food bar pushes its detail on the Home tab; back '
      'returns to Home', (tester) async {
    final handle = tester.ensureSemantics();
    useTallView(tester);
    final food = await budget(tester, 'food', 8000);
    await openHome(tester);

    final node = tester.getSemantics(barOf(food.id));
    expect(node.flagsCollection.isButton, isTrue);
    expect(node.getSemanticsData().label, startsWith('Food & dining budget'));
    expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);

    await tester.tap(barOf(food.id));
    await tester.pumpAndSettle();
    expect(find.byType(BudgetDetailScreen).hitTestable(), findsOneWidget);
    expect(find.byType(BudgetsScreen).hitTestable(), findsNothing);
    expect(find.byType(HomeScreen).hitTestable(), findsNothing);
    // Pushed onto the Home tab's own navigator.
    expect(
      Navigator.of(tester.element(find.byType(BudgetDetailScreen))),
      same(
        Navigator.of(
          tester.element(find.byType(HomeScreen, skipOffstage: false)),
        ),
      ),
    );

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.byType(BudgetDetailScreen), findsNothing);
    expect(find.byType(HomeScreen).hitTestable(), findsOneWidget);
    handle.dispose();
  });

  testWidgets('while loading the card shows nothing', (tester) async {
    useTallView(tester);
    final loading = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        clockProvider.overrideWithValue(clock),
        stillClockTickOverride(),
        budgetViewsProvider.overrideWithValue(const AsyncLoading()),
        overallHealthProvider.overrideWithValue(const AsyncLoading()),
      ],
    );
    addTearDown(loading.dispose);
    await tester.runAsync(() => loading.read(settingsProvider.notifier).load());
    await openHome(tester, loading);
    expect(find.byKey(HealthCard.emptyKey), findsNothing);
    expect(find.byKey(HealthCard.errorKey), findsNothing);
    expect(find.byKey(HealthCard.percentKey), findsNothing);
    expect(find.byType(HealthBar), findsNothing);
    // Unmount before the container goes, as the tree holds it.
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a failing snapshot shows budgetLoadFailed; totals still show', (
    tester,
  ) async {
    useTallView(tester);
    await spend(tester, 'food', 450);
    final failing = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        clockProvider.overrideWithValue(clock),
        stillClockTickOverride(),
        budgetViewsProvider.overrideWithValue(
          AsyncError<List<BudgetView>>(StateError('boom'), StackTrace.empty),
        ),
        overallHealthProvider.overrideWithValue(
          AsyncError<double?>(StateError('boom'), StackTrace.empty),
        ),
      ],
    );
    addTearDown(failing.dispose);
    await tester.runAsync(() => failing.read(settingsProvider.notifier).load());
    await openHome(tester, failing);
    expect(find.byKey(HealthCard.errorKey), findsOneWidget);
    expect(find.text(l10n.budgetLoadFailed), findsOneWidget);
    expect(find.byKey(HealthCard.emptyKey), findsNothing);
    expect(find.byKey(TotalsSlot.debitsKey), findsOneWidget);
    // Unmount before the container goes, as the tree holds it.
    await tester.pumpWidget(const SizedBox());
  });

  test('the percent reaches 3:1 and the band label 4.5:1 on surfaceRaised '
      'in every theme', () {
    for (final colors in [AppColors.light, AppColors.dark, AppColors.amoled]) {
      for (final hp in [colors.hpHealthy, colors.hpLow, colors.hpDebt]) {
        expect(
          contrastRatio(hp, colors.surfaceRaised),
          greaterThanOrEqualTo(3),
        );
      }
      expect(
        contrastRatio(colors.inkSecondary, colors.surfaceRaised),
        greaterThanOrEqualTo(4.5),
      );
    }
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

    testWidgets('two budgets: no overflow, and the header wraps', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      usePhone(tester);
      await budget(tester, 'food', 8000);
      await budget(tester, 'travel', 5000);
      await spend(tester, 'food', 4800);
      await openHome(tester);
      expect(find.byType(HealthBar), findsNWidgets(2));
      await checkGuidelines(tester);
      // At 200% the percent and the band label still fit side by side or
      // wrap; either way the band label stays inside the card.
      final card = tester.getRect(find.byType(HealthCard));
      final band = tester.getRect(find.byKey(HealthCard.bandKey));
      expect(card.contains(band.topLeft), isTrue);
      expect(card.contains(band.bottomRight), isTrue);
      await tester.drag(find.byType(HomeScreen), const Offset(0, -2000));
      await tester.pumpAndSettle();
      await checkGuidelines(tester);
      handle.dispose();
    });

    testWidgets('the empty state passes', (tester) async {
      final handle = tester.ensureSemantics();
      usePhone(tester);
      await openHome(tester);
      expect(find.byKey(HealthCard.emptyKey), findsOneWidget);
      await checkGuidelines(tester);
      handle.dispose();
    });
  });
}
