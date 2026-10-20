import 'dart:async';

import 'package:budgetmane/data/db/app_database.dart';
import 'package:budgetmane/data/errors/budget_errors.dart';
import 'package:budgetmane/data/errors/data_error.dart';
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
import 'package:budgetmane/state/budget/budgets_provider.dart';
import 'package:budgetmane/state/categories/categories_provider.dart';
import 'package:budgetmane/state/clock_provider.dart';
import 'package:budgetmane/state/database_provider.dart';
import 'package:budgetmane/state/game_snapshot_provider.dart';
import 'package:budgetmane/state/transactions/transactions_provider.dart';
import 'package:budgetmane/ui/screens/all_transactions/all_transactions_screen.dart';
import 'package:budgetmane/ui/screens/budget_detail/budget_detail_screen.dart';
import 'package:budgetmane/ui/screens/budgets/budgets_screen.dart';
import 'package:budgetmane/ui/screens/home/health_card.dart';
import 'package:budgetmane/ui/screens/home/home_screen.dart';
import 'package:budgetmane/ui/screens/home/recent_slot.dart';
import 'package:budgetmane/ui/screens/transaction_sheet/transaction_sheet.dart';
import 'package:budgetmane/ui/shell/registrations.dart';
import 'package:budgetmane/ui/theme/app_colors.dart';
import 'package:budgetmane/ui/widgets/status_chip.dart';
import 'package:budgetmane/ui/widgets/transaction_row.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../../support/contrast.dart';
import '../../support/fixed_clock.dart';
import '../../support/onboarded.dart';
import '../../support/still_clock_tick.dart';
import '../../support/test_database.dart';
import '../shell/shell_harness.dart' show english;

int istMs(int y, int m, int d, [int h = 0, int min = 0]) =>
    localMs(ist, y, m, d, h, min);

/// A [BudgetsNotifier] whose carry save always fails in storage.
class _FailingCarry extends BudgetsNotifier {
  @override
  Future<Budget> setCarryPenalty(String budgetId, bool carryPenalty) async =>
      throw DataError(BudgetEnded(budgetId));
}

Completer<void> _carryGate = Completer<void>();
int _carryCalls = 0;

/// A [BudgetsNotifier] whose carry save waits on [_carryGate], then reports
/// success without writing, so the snapshot lags until the test writes.
/// Counts calls in [_carryCalls].
class _GatedCarry extends BudgetsNotifier {
  @override
  Future<Budget> setCarryPenalty(String budgetId, bool carryPenalty) async {
    _carryCalls++;
    await _carryGate.future;
    return Budget(
      id: budgetId,
      categoryId: 'food',
      currency: 'INR',
      carryPenalty: carryPenalty,
      startedAt: 0,
    );
  }
}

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

  /// A tall phone, so every section fits.
  void useTallView(WidgetTester tester) {
    tester.view.devicePixelRatio = 2;
    tester.view.physicalSize = const Size(400 * 2, 1800 * 2);
    addTearDown(tester.view.reset);
  }

  /// Starts a budget on [slug] at [on] (default early in October).
  Future<Budget> budget(
    WidgetTester tester,
    String slug,
    int limitRupees, {
    bool carry = false,
    int? on,
  }) => tester
      .runAsync(() async {
        final previous = clock.now;
        clock.now = on ?? istMs(2026, 10, 1, 8);
        try {
          return await container
              .read(budgetRepositoryProvider)
              .create(
                categoryId: ids[slug]!,
                limit: Money(limitRupees * 100, 'INR'),
                carryPenalty: carry,
              );
        } finally {
          clock.now = previous;
        }
      })
      .then((b) => b!);

  var txCount = 0;
  Future<Transaction> spend(
    WidgetTester tester,
    String slug,
    Money amount, {
    Money? converted,
    int? on,
    String merchant = 'Shop',
  }) async {
    final t = Transaction(
      id: 'tx-${txCount++}',
      direction: TransactionDirection.debit,
      amount: amount,
      converted: converted,
      merchant: merchant,
      categoryId: ids[slug]!,
      occurredAt: on ?? istMs(2026, 10, 19, 12),
      createdAt: on ?? istMs(2026, 10, 19, 12),
      origin: TransactionOrigin.manual,
      status: TransactionStatus.manual,
    );
    await tester.runAsync(
      () => container.read(transactionRepositoryProvider).restore(t),
    );
    return t;
  }

  Money inr(int rupees) => Money(rupees * 100, 'INR');
  Money usd(int dollars) => Money(dollars * 100, 'USD');

  /// Lets drift's watch streams deliver, then settles.
  Future<void> settle(WidgetTester tester) async {
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
  }

  Future<void> openApp(WidgetTester tester) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: BudgetManeApp(registrations: buildRegistrations()),
      ),
    );
    await settle(tester);
  }

  Future<void> openBudgets(WidgetTester tester) async {
    await openApp(tester);
    await tester.tap(find.text(l10n.budgetTab));
    await tester.pumpAndSettle();
  }

  /// Opens the app and the detail of [b] from its Budgets card.
  Future<void> openDetail(WidgetTester tester, Budget b) async {
    await openBudgets(tester);
    await tester.tap(find.byKey(BudgetsScreen.cardKey(b.id)));
    await settle(tester);
    expect(find.byType(BudgetDetailScreen), findsOneWidget);
  }

  String textOf(WidgetTester tester, Key key) =>
      tester.widget<Text>(find.byKey(key)).data!;

  Finder inRow(int startUtcMs, Finder f) => find.descendant(
    of: find.byKey(BudgetDetailScreen.pastRowKey(startUtcMs)),
    matching: f,
  );

  Finder chipText(int startUtcMs, String label) => inRow(
    startUtcMs,
    find.descendant(of: find.byType(StatusChip), matching: find.text(label)),
  );

  final september = istMs(2026, 9, 1);

  testWidgets('open from Budgets: pushed on the Budgets tab with the header; '
      'back returns to Budgets', (tester) async {
    useTallView(tester);
    final food = await budget(tester, 'food', 8000);
    await spend(tester, 'food', inr(4800));
    await openDetail(tester, food);

    expect(find.byType(BudgetDetailScreen).hitTestable(), findsOneWidget);
    expect(find.byType(BudgetsScreen).hitTestable(), findsNothing);
    expect(
      Navigator.of(tester.element(find.byType(BudgetDetailScreen))),
      same(
        Navigator.of(
          tester.element(find.byType(BudgetsScreen, skipOffstage: false)),
        ),
      ),
    );
    expect(find.text('Food & dining'), findsWidgets);
    expect(textOf(tester, BudgetDetailScreen.periodKey), 'HP · Oct 1 – Oct 31');
    final hero = tester.widget<Text>(find.byKey(BudgetDetailScreen.heroKey));
    expect(hero.data, '₹3,200');
    expect(hero.style!.color, AppColors.light.inkPrimary);
    expect(
      textOf(tester, BudgetDetailScreen.summaryKey),
      'left of ₹8,000 · 12 days left',
    );
    expect(textOf(tester, BudgetDetailScreen.bandKey), 'Healthy');
    expect(textOf(tester, BudgetDetailScreen.streakKey), 'No streak yet');
    expect(find.byKey(BudgetDetailScreen.carriedKey), findsNothing);
    expect(find.byKey(BudgetDetailScreen.pastEmptyKey), findsOneWidget);
    expect(find.text('No past periods yet.'), findsOneWidget);
    expect(find.byKey(BudgetDetailScreen.notCountedKey), findsNothing);

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.byType(BudgetDetailScreen), findsNothing);
    expect(find.byType(BudgetsScreen).hitTestable(), findsOneWidget);
  });

  testWidgets('open from Home: pushed on the Home tab', (tester) async {
    useTallView(tester);
    final food = await budget(tester, 'food', 8000);
    await openApp(tester);
    await tester.tap(find.byKey(HealthCard.barKey(food.id)));
    await settle(tester);
    expect(find.byType(BudgetDetailScreen).hitTestable(), findsOneWidget);
    expect(find.byType(BudgetsScreen), findsNothing);
    expect(
      Navigator.of(tester.element(find.byType(BudgetDetailScreen))),
      same(
        Navigator.of(
          tester.element(find.byType(HomeScreen, skipOffstage: false)),
        ),
      ),
    );
  });

  testWidgets('debt header: "−₹1,200", the debt summary and "Debt"', (
    tester,
  ) async {
    useTallView(tester);
    final food = await budget(tester, 'food', 5000);
    await spend(tester, 'food', inr(6200));
    await openDetail(tester, food);
    expect(textOf(tester, BudgetDetailScreen.heroKey), '−₹1,200');
    expect(
      textOf(tester, BudgetDetailScreen.summaryKey),
      'in debt · max HP ₹5,000 · 12 days left',
    );
    expect(textOf(tester, BudgetDetailScreen.bandKey), 'Debt');
  });

  testWidgets('carry shown, then toggled off: the carried line goes and max '
      'HP returns to the limit', (tester) async {
    useTallView(tester);
    final food = await budget(tester, 'food', 8000, carry: true, on: september);
    await spend(tester, 'food', inr(9200), on: istMs(2026, 9, 15, 12));
    await openDetail(tester, food);

    expect(
      textOf(tester, BudgetDetailScreen.carriedKey),
      '₹1,200 carried from Sep 1 – Sep 30.',
    );
    final toggle = find.byKey(BudgetDetailScreen.carrySwitchKey);
    expect(tester.widget<Switch>(toggle).value, isTrue);
    expect(
      textOf(tester, BudgetDetailScreen.summaryKey),
      'left of ₹6,800 · 12 days left',
    );
    expect(find.text(l10n.budgetCarryHint), findsOneWidget);

    await tester.tap(toggle);
    await settle(tester);
    await settle(tester);
    expect(tester.widget<Switch>(toggle).value, isFalse);
    expect(find.byKey(BudgetDetailScreen.carriedKey), findsNothing);
    expect(
      textOf(tester, BudgetDetailScreen.summaryKey),
      'left of ₹8,000 · 12 days left',
    );
    expect(find.byKey(BudgetDetailScreen.carryErrorKey), findsNothing);
    final stored = await tester.runAsync(
      () => (db.select(
        db.budgets,
      )..where((b) => b.id.equals(food.id))).getSingle(),
    );
    expect(stored!.carryPenalty, isFalse);
  });

  testWidgets('while a carry save is pending the switch is disabled and shows '
      'the new value, which never flips back', (tester) async {
    container.dispose();
    await db.close();
    _carryGate = Completer<void>();
    _carryCalls = 0;
    await start([budgetsProvider.overrideWith(_GatedCarry.new)]);
    useTallView(tester);
    final food = await budget(tester, 'food', 8000);
    await openDetail(tester, food);
    final toggle = find.byKey(BudgetDetailScreen.carrySwitchKey);
    Switch shown() => tester.widget<Switch>(toggle);

    await tester.tap(toggle);
    await tester.pump();
    expect(_carryCalls, 1);
    expect(shown().onChanged, isNull);
    expect(shown().value, isTrue);
    await tester.tap(toggle, warnIfMissed: false);
    await tester.pump();
    expect(_carryCalls, 1);

    _carryGate.complete();
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump();
      expect(shown().value, isTrue, reason: 'frame $i');
    }
    // The save has reported success but the snapshot still says off: the
    // switch keeps the requested value and stays disabled.
    await settle(tester);
    expect(shown().value, isTrue);
    expect(shown().onChanged, isNull);

    // Once the snapshot reports it, the switch is enabled again.
    await tester.runAsync(
      () => container
          .read(budgetRepositoryProvider)
          .setCarryPenalty(food.id, true),
    );
    await settle(tester);
    expect(shown().value, isTrue);
    expect(shown().onChanged, isNotNull);
    expect(find.byKey(BudgetDetailScreen.carryErrorKey), findsNothing);
  });

  testWidgets('a failed carry save shows budgetCarrySaveFailed', (
    tester,
  ) async {
    container.dispose();
    await db.close();
    await start([budgetsProvider.overrideWith(_FailingCarry.new)]);
    useTallView(tester);
    final food = await budget(tester, 'food', 8000);
    await openDetail(tester, food);
    await tester.tap(find.byKey(BudgetDetailScreen.carrySwitchKey));
    await settle(tester);
    expect(
      textOf(tester, BudgetDetailScreen.carryErrorKey),
      l10n.budgetCarrySaveFailed,
    );
    expect(
      tester
          .widget<Switch>(find.byKey(BudgetDetailScreen.carrySwitchKey))
          .value,
      isFalse,
    );
  });

  testWidgets('survived: the September row, its meta and a Survived chip; '
      'the streak is 1', (tester) async {
    useTallView(tester);
    final food = await budget(tester, 'food', 8000, on: september);
    await spend(tester, 'food', inr(7420), on: istMs(2026, 9, 15, 12));
    await openDetail(tester, food);
    expect(inRow(september, find.text('Sep 1 – Sep 30')), findsOneWidget);
    expect(
      inRow(september, find.text('Limit ₹8,000 · ₹7,420 spent')),
      findsOneWidget,
    );
    expect(chipText(september, 'Survived'), findsOneWidget);
    expect(
      textOf(tester, BudgetDetailScreen.streakKey),
      '1 period survived in a row',
    );
  });

  testWidgets('a September over its limit gets a Debt chip', (tester) async {
    useTallView(tester);
    final food = await budget(tester, 'food', 8000, on: september);
    await spend(tester, 'food', inr(9000), on: istMs(2026, 9, 15, 12));
    await openDetail(tester, food);
    expect(chipText(september, 'Debt'), findsOneWidget);
  });

  testWidgets('a budget started 10 Sep gets a Partial chip', (tester) async {
    useTallView(tester);
    final started = istMs(2026, 9, 10);
    final food = await budget(tester, 'food', 8000, on: started);
    await spend(tester, 'food', inr(1000), on: istMs(2026, 9, 15, 12));
    await openDetail(tester, food);
    expect(inRow(started, find.text('Sep 10 – Sep 30')), findsOneWidget);
    expect(chipText(started, 'Partial'), findsOneWidget);
  });

  testWidgets('a reset on 20 Sep: the 1–20 Sep part is Partial', (
    tester,
  ) async {
    useTallView(tester);
    final food = await budget(tester, 'food', 8000, on: september);
    await tester.runAsync(() async {
      clock.now = istMs(2026, 9, 20, 12);
      try {
        await container.read(budgetRepositoryProvider).reset(food.id);
      } finally {
        clock.now = now;
      }
    });
    await openDetail(tester, food);
    expect(inRow(september, find.text('Sep 1 – Sep 20')), findsOneWidget);
    expect(chipText(september, 'Partial'), findsOneWidget);
    final afterReset = istMs(2026, 9, 20, 12);
    expect(inRow(afterReset, find.text('Sep 20 – Sep 30')), findsOneWidget);
    // Newest first.
    expect(
      tester
          .getTopLeft(find.byKey(BudgetDetailScreen.pastRowKey(afterReset)))
          .dy,
      lessThan(
        tester
            .getTopLeft(find.byKey(BudgetDetailScreen.pastRowKey(september)))
            .dy,
      ),
    );
  });

  testWidgets('on 2 Oct, the September just closed is In grace', (
    tester,
  ) async {
    useTallView(tester);
    clock.now = istMs(2026, 10, 2, 10);
    final food = await budget(tester, 'food', 8000, on: september);
    await openDetail(tester, food);
    expect(chipText(september, 'In grace'), findsOneWidget);
  });

  testWidgets('not counted: a USD Food debit is listed with the Needs rate '
      'chip and deals no damage; a converted one counts', (tester) async {
    useTallView(tester);
    final food = await budget(tester, 'food', 8000);
    final foreign = await spend(tester, 'food', usd(12), merchant: 'Cafe');
    final converted = await spend(
      tester,
      'food',
      usd(20),
      converted: inr(1700),
      merchant: 'Diner',
      on: istMs(2026, 10, 18, 12),
    );
    await openDetail(tester, food);

    expect(find.byKey(BudgetDetailScreen.notCountedKey), findsOneWidget);
    expect(find.text('NOT COUNTED YET'), findsOneWidget);
    final row = find.byKey(BudgetDetailScreen.notCountedRowKey(foreign.id));
    expect(row, findsOneWidget);
    expect(
      find.descendant(
        of: row,
        matching: find.byKey(TransactionTile.needsRateKey),
      ),
      findsOneWidget,
    );
    expect(
      find.byKey(BudgetDetailScreen.notCountedRowKey(converted.id)),
      findsNothing,
    );
    // Only the converted row counts: 8,000 - 1,700.
    expect(textOf(tester, BudgetDetailScreen.heroKey), '₹6,300');

    // A tap opens the edit sheet.
    await tester.ensureVisible(row);
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(find.byType(TransactionSheet), findsOneWidget);
  });

  testWidgets('deleting a not-counted row from its sheet shows the deleted '
      'snackbar', (tester) async {
    useTallView(tester);
    final food = await budget(tester, 'food', 8000);
    final foreign = await spend(tester, 'food', usd(12), merchant: 'Cafe');
    await openDetail(tester, food);
    final row = find.byKey(BudgetDetailScreen.notCountedRowKey(foreign.id));
    await tester.ensureVisible(row);
    await tester.tap(row);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(TransactionSheet.deleteKey));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(TransactionSheet.deleteKey));
    await settle(tester);
    expect(find.byType(TransactionSheet), findsNothing);
    expect(find.text(l10n.ledgerDeleted), findsOneWidget);
    expect(row, findsNothing);
    expect(find.byKey(BudgetDetailScreen.notCountedKey), findsNothing);
  });

  testWidgets('unavailable once the budget is ended while open', (
    tester,
  ) async {
    useTallView(tester);
    final food = await budget(tester, 'food', 8000);
    await openDetail(tester, food);
    expect(find.byKey(BudgetDetailScreen.heroKey), findsOneWidget);
    await tester.runAsync(
      () => container.read(budgetRepositoryProvider).end(food.id),
    );
    await settle(tester);
    expect(find.byKey(BudgetDetailScreen.unavailableKey), findsOneWidget);
    expect(find.text(l10n.budgetDetailUnavailable), findsOneWidget);
    expect(find.byKey(BudgetDetailScreen.heroKey), findsNothing);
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
    await openApp(tester);
    Navigator.of(tester.element(find.byType(HomeScreen)))
        .push(BudgetDetailScreen.route('any'));
    await tester.pumpAndSettle();
    expect(find.byKey(BudgetDetailScreen.errorKey), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(BudgetDetailScreen),
        matching: find.text(l10n.budgetLoadFailed),
      ),
      findsOneWidget,
    );
    // Unmount before the container goes, as the tree holds it.
    await tester.pumpWidget(const SizedBox());
  });

  group('the Needs rate chip on other lists', () {
    const hint = 'Needs a rate to count toward your INR budget.';

    testWidgets('Home recent and All transactions show it, and TalkBack '
        'ends with the hint', (tester) async {
      final handle = tester.ensureSemantics();
      useTallView(tester);
      await budget(tester, 'food', 8000);
      final foreign = await spend(tester, 'food', usd(12), merchant: 'Cafe');
      final local = await spend(tester, 'food', inr(450), merchant: 'Dhaba');
      await openApp(tester);

      final recent = find.byKey(RecentSlot.rowKey(foreign.id));
      expect(
        find.descendant(
          of: recent,
          matching: find.byKey(TransactionTile.needsRateKey),
        ),
        findsOneWidget,
      );
      expect(find.text(l10n.budgetNeedsRate), findsOneWidget);
      expect(
        tester.getSemantics(recent).getSemanticsData().label,
        endsWith(hint),
      );
      expect(
        find.descendant(
          of: find.byKey(RecentSlot.rowKey(local.id)),
          matching: find.byKey(TransactionTile.needsRateKey),
        ),
        findsNothing,
      );

      await tester.tap(find.byKey(RecentSlot.seeAllKey));
      await settle(tester);
      final all = find.byKey(AllTransactionsScreen.rowKey(foreign.id));
      expect(
        find.descendant(
          of: all,
          matching: find.byKey(TransactionTile.needsRateKey),
        ),
        findsOneWidget,
      );
      expect(tester.getSemantics(all).getSemanticsData().label, endsWith(hint));
      handle.dispose();
    });

    testWidgets('a USD row in a category with no active budget has no chip', (
      tester,
    ) async {
      useTallView(tester);
      await budget(tester, 'food', 8000);
      final foreign = await spend(tester, 'travel', usd(50));
      await openApp(tester);
      expect(find.byKey(RecentSlot.rowKey(foreign.id)), findsOneWidget);
      expect(find.byKey(TransactionTile.needsRateKey), findsNothing);
    });
  });

  test('the Needs rate chip reaches 4.5:1 in every theme', () {
    for (final colors in [AppColors.light, AppColors.dark, AppColors.amoled]) {
      expect(
        contrastRatio(colors.review, colors.reviewSoft),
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

    testWidgets('every section: no overflow, tap targets and contrast hold', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      tester.view.devicePixelRatio = 3;
      tester.view.physicalSize = const Size(360 * 3, 740 * 3);
      addTearDown(tester.view.reset);
      final food = await budget(
        tester,
        'food',
        8000,
        carry: true,
        on: september,
      );
      await spend(tester, 'food', inr(9200), on: istMs(2026, 9, 15, 12));
      await spend(tester, 'food', usd(12), merchant: 'A very long cafe name');
      await openDetail(tester, food);

      Future<void> check() async {
        expect(tester.takeException(), isNull);
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(textContrastGuideline));
      }

      expect(find.byKey(BudgetDetailScreen.heroKey), findsOneWidget);
      await check();
      for (var i = 0; i < 4; i++) {
        await tester.drag(
          find.byType(BudgetDetailScreen),
          const Offset(0, -500),
        );
        await tester.pumpAndSettle();
        await check();
      }
      expect(find.byKey(BudgetDetailScreen.notCountedKey), findsOneWidget);
      handle.dispose();
    });
  });
}
