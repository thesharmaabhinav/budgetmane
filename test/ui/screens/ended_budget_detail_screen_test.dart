import 'package:budgetmane/data/db/app_database.dart';
import 'package:budgetmane/domain/budget/model/budget.dart';
import 'package:budgetmane/domain/game/model/game_snapshot.dart';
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
import 'package:budgetmane/state/game_snapshot_provider.dart';
import 'package:budgetmane/state/transactions/transactions_provider.dart';
import 'package:budgetmane/ui/screens/budget_detail/budget_detail_screen.dart';
import 'package:budgetmane/ui/screens/budget_detail/ended_budget_detail_screen.dart';
import 'package:budgetmane/ui/screens/budget_detail/past_periods_section.dart';
import 'package:budgetmane/ui/screens/budgets/budgets_screen.dart';
import 'package:budgetmane/ui/shell/registrations.dart';
import 'package:budgetmane/ui/widgets/buttons/secondary_button.dart';
import 'package:budgetmane/ui/widgets/status_chip.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../../support/fixed_clock.dart';
import '../../support/onboarded.dart';
import '../../support/still_clock_tick.dart';
import '../../support/test_database.dart';
import '../shell/shell_harness.dart' show english;

int istMs(int y, int m, int d, [int h = 0, int min = 0]) =>
    localMs(ist, y, m, d, h, min);

void main() {
  // 2026-10-20 09:00 IST, period start day 1.
  final now = istMs(2026, 10, 20, 9);
  final september = istMs(2026, 9, 1);
  final october = istMs(2026, 10, 1);
  late AppLocalizations l10n;
  late AppDatabase db;
  late MutableClock clock;
  late ProviderContainer container;
  late Map<String, String> ids;

  setUpAll(() async {
    l10n = await english();
    WidgetController.hitTestWarningShouldBeFatal = true;
  });

  Future<void> start([List<Override> extra = const []]) async {
    db = openTestDatabase();
    clock = MutableClock(now, offsetAt: fixedZone(ist));
    container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        clockProvider.overrideWithValue(clock),
        stillClockTickOverride(),
        ...extra,
      ],
    );
    await container.read(categoryRepositoryProvider).seedIfEmpty();
    await markOnboarded(container);
    ids = {for (final c in await db.select(db.categories).get()) c.slug: c.id};
  }

  setUp(start);

  tearDown(() async {
    container.dispose();
    await db.close();
  });

  void useTallView(WidgetTester tester) {
    tester.view.devicePixelRatio = 2;
    tester.view.physicalSize = const Size(400 * 2, 1800 * 2);
    addTearDown(tester.view.reset);
  }

  /// Starts the Food INR budget of ₹8,000 on 2026-09-01 and, when [end],
  /// ends it now.
  Future<Budget> food(WidgetTester tester, {bool end = true}) => tester
      .runAsync(() async {
        final repository = container.read(budgetRepositoryProvider);
        final previous = clock.now;
        clock.now = september;
        final Budget b;
        try {
          b = await repository.create(
            categoryId: ids['food']!,
            limit: Money(800000, 'INR'),
            carryPenalty: true,
          );
        } finally {
          clock.now = previous;
        }
        await container
            .read(transactionRepositoryProvider)
            .restore(
              Transaction(
                id: 'tx-sep',
                direction: TransactionDirection.debit,
                amount: Money(250000, 'INR'),
                merchant: 'Shop',
                categoryId: ids['food']!,
                occurredAt: istMs(2026, 9, 15, 12),
                createdAt: istMs(2026, 9, 15, 12),
                origin: TransactionOrigin.manual,
                status: TransactionStatus.manual,
              ),
            );
        return end ? await repository.end(b.id) : b;
      })
      .then((b) => b!);

  Future<void> settle(WidgetTester tester) async {
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
  }

  Future<void> openBudgets(WidgetTester tester) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: BudgetManeApp(registrations: buildRegistrations()),
      ),
    );
    await settle(tester);
    await tester.tap(find.text(l10n.budgetTab));
    await tester.pumpAndSettle();
  }

  /// Pushes the ended detail of [budgetId] onto the Budgets tab.
  Future<void> push(WidgetTester tester, String budgetId) async {
    Navigator.of(tester.element(find.byType(BudgetsScreen)))
        .push(EndedBudgetDetailScreen.route(budgetId));
    await settle(tester);
    expect(find.byType(EndedBudgetDetailScreen), findsOneWidget);
  }

  Finder inRow(int startUtcMs, Finder f) => find.descendant(
    of: find.byKey(PastPeriodsSection.rowKey(startUtcMs)),
    matching: f,
  );

  Finder chipText(int startUtcMs, String label) => inRow(
    startUtcMs,
    find.descendant(of: find.byType(StatusChip), matching: find.text(label)),
  );

  testWidgets('from the ended row: "Ended Oct 20", the final period in grace '
      'and September; no actions, carry switch or not-counted list (matrix: '
      'ended detail)', (tester) async {
    useTallView(tester);
    final b = await food(tester);
    await openBudgets(tester);
    await tester.tap(find.byKey(BudgetsScreen.endedRowKey(b.id)));
    await settle(tester);

    expect(find.byType(EndedBudgetDetailScreen), findsOneWidget);
    expect(find.text('Food & dining'), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(EndedBudgetDetailScreen.endedOnKey)).data,
      'Ended Oct 20',
    );
    expect(inRow(october, find.text('Oct 1 – Oct 20')), findsOneWidget);
    expect(chipText(october, l10n.budgetStatusInGrace), findsOneWidget);
    expect(inRow(september, find.text('Sep 1 – Sep 30')), findsOneWidget);
    expect(
      inRow(september, find.text('Limit ₹8,000 · ₹2,500 spent')),
      findsOneWidget,
    );

    expect(find.text(l10n.budgetEditLimit), findsNothing);
    expect(find.byKey(BudgetDetailScreen.editLimitKey), findsNothing);
    expect(find.byKey(BudgetDetailScreen.resetKey), findsNothing);
    expect(find.byKey(BudgetDetailScreen.endKey), findsNothing);
    expect(find.byType(SecondaryButton), findsNothing);
    expect(find.byType(Switch), findsNothing);
    expect(find.text(l10n.budgetNotCounted.toUpperCase()), findsNothing);
    expect(find.byType(TextButton), findsNothing);

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.byType(EndedBudgetDetailScreen), findsNothing);
    expect(find.byType(BudgetsScreen).hitTestable(), findsOneWidget);
  });

  testWidgets('a missing or an active budget shows budgetDetailUnavailable', (
    tester,
  ) async {
    useTallView(tester);
    final active = await food(tester, end: false);
    await openBudgets(tester);
    await push(tester, 'nope');
    expect(find.byKey(EndedBudgetDetailScreen.unavailableKey), findsOneWidget);
    expect(find.text(l10n.budgetDetailUnavailable), findsOneWidget);
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    await push(tester, active.id);
    expect(find.byKey(EndedBudgetDetailScreen.unavailableKey), findsOneWidget);
    expect(find.byType(PastPeriodsSection), findsNothing);
  });

  testWidgets('a failing snapshot shows budgetLoadFailed', (tester) async {
    container.dispose();
    await db.close();
    await start([
      gameSnapshotProvider.overrideWithValue(
        AsyncError<GameSnapshot>(StateError('boom'), StackTrace.empty),
      ),
    ]);
    useTallView(tester);
    await openBudgets(tester);
    await push(tester, 'any');
    expect(find.byKey(EndedBudgetDetailScreen.errorKey), findsOneWidget);
    expect(find.text(l10n.budgetLoadFailed), findsWidgets);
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

    testWidgets('the ended detail holds', (tester) async {
      final handle = tester.ensureSemantics();
      tester.view.devicePixelRatio = 3;
      tester.view.physicalSize = const Size(360 * 3, 740 * 3);
      addTearDown(tester.view.reset);
      final b = await food(tester);
      await openBudgets(tester);
      await push(tester, b.id);
      expect(tester.takeException(), isNull);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      handle.dispose();
    });
  });
}
