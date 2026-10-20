import 'dart:async';

import 'package:budgetmane/data/db/app_database.dart';
import 'package:budgetmane/domain/budget/model/budget.dart';
import 'package:budgetmane/domain/budget/model/budget_limit.dart';
import 'package:budgetmane/domain/budget/model/hp_band.dart';
import 'package:budgetmane/domain/budget/model/period_status.dart';
import 'package:budgetmane/domain/game/model/game_snapshot.dart';
import 'package:budgetmane/domain/ledger/model/transaction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_direction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_origin.dart';
import 'package:budgetmane/domain/ledger/model/transaction_status.dart';
import 'package:budgetmane/domain/money/model/money.dart';
import 'package:budgetmane/domain/settings/model/app_settings.dart';
import 'package:budgetmane/domain/time/model/time_range.dart';
import 'package:budgetmane/state/budget/budget_detail_provider.dart';
import 'package:budgetmane/state/budget/budget_repository_provider.dart';
import 'package:budgetmane/state/budget/budgets_provider.dart';
import 'package:budgetmane/state/categories/categories_provider.dart';
import 'package:budgetmane/state/clock_provider.dart';
import 'package:budgetmane/state/database_provider.dart';
import 'package:budgetmane/state/game_snapshot_provider.dart';
import 'package:budgetmane/state/settings/settings_provider.dart';
import 'package:budgetmane/state/time_change_provider.dart';
import 'package:budgetmane/state/transactions/transactions_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fixed_clock.dart';
import '../../support/test_database.dart';

int istMs(int y, int m, int d, [int h = 0, int min = 0]) =>
    localMs(ist, y, m, d, h, min);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // 2026-10-20 09:00 IST: 12 local dates left in October.
  final now = istMs(2026, 10, 20, 9);
  late AppDatabase db;
  late MutableClock clock;
  late StreamController<void> timeChanges;
  late ProviderContainer container;
  late Map<String, String> ids;

  setUp(() async {
    db = openTestDatabase();
    clock = MutableClock(now, offsetAt: fixedZone(ist));
    timeChanges = StreamController<void>.broadcast();
    container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        clockProvider.overrideWithValue(clock),
        timeChangeProvider.overrideWithValue(timeChanges.stream),
      ],
    );
    await container.read(categoryRepositoryProvider).seedIfEmpty();
    await container.read(settingsProvider.notifier).load();
    ids = {for (final c in await db.select(db.categories).get()) c.slug: c.id};
  });

  tearDown(() async {
    container.dispose();
    await timeChanges.close();
    await db.close();
  });

  /// The first loaded value of the detail of [budgetId] that passes [where].
  Future<BudgetDetail?> detailOf(
    String budgetId, [
    bool Function(BudgetDetail?)? where,
  ]) {
    final done = Completer<BudgetDetail?>();
    final sub = container.listen<AsyncValue<BudgetDetail?>>(
      budgetDetailProvider(budgetId),
      (_, next) {
        if (next.hasError && !done.isCompleted) {
          done.completeError(next.error!, next.stackTrace);
        }
        if (!next.hasValue || done.isCompleted) return;
        final value = next.requireValue;
        if (where == null || where(value)) done.complete(value);
      },
      fireImmediately: true,
    );
    return done.future
        .timeout(const Duration(seconds: 5))
        .whenComplete(sub.close);
  }

  Future<Budget> create(
    String slug,
    int limitRupees, {
    bool carry = false,
    int? on,
  }) async {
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
  }

  var txCount = 0;
  Future<Transaction> restore(
    String slug,
    Money amount, {
    Money? converted,
    int? on,
    TransactionStatus status = TransactionStatus.manual,
  }) async {
    final t = Transaction(
      id: 'tx-${txCount++}',
      direction: TransactionDirection.debit,
      amount: amount,
      converted: converted,
      merchant: 'Shop',
      categoryId: ids[slug]!,
      occurredAt: on ?? istMs(2026, 10, 19, 12),
      createdAt: on ?? istMs(2026, 10, 19, 12),
      origin: TransactionOrigin.manual,
      status: status,
    );
    await container.read(transactionRepositoryProvider).restore(t);
    return t;
  }

  Money inr(int rupees) => Money(rupees * 100, 'INR');
  Money usd(int dollars) => Money(dollars * 100, 'USD');

  test('the card, the current period dates and no past periods for a budget '
      'that started this period', () async {
    final food = await create('food', 8000);
    await restore('food', inr(4800));
    final detail = (await detailOf(
      food.id,
      (d) => d?.card.view.netSpend == inr(4800),
    ))!;
    expect(detail.card.view.hp, inr(3200));
    expect(detail.card.view.maxHp, inr(8000));
    expect(detail.card.category.slug, 'food');
    expect(detail.card.daysLeft, 12);
    expect(detail.card.band, HpBand.healthy);
    expect(
      detail.periodDates,
      LocalDates(DateTime(2026, 10, 1), DateTime(2026, 10, 31)),
    );
    expect(detail.carriedFrom, isNull);
    expect(detail.past, isEmpty);
    expect(detail.notCounted, isEmpty);
  });

  test('carriedFrom is the previous period\'s dates when debt carries; past '
      'periods list it', () async {
    final food = await create('food', 8000, carry: true, on: istMs(2026, 9, 1));
    await restore('food', inr(9200), on: istMs(2026, 9, 15, 12));
    final detail = (await detailOf(
      food.id,
      (d) => (d?.card.view.carried?.amountMinor ?? 0) > 0,
    ))!;
    expect(detail.card.view.carried, inr(1200));
    expect(detail.card.view.maxHp, inr(6800));
    expect(
      detail.carriedFrom,
      LocalDates(DateTime(2026, 9, 1), DateTime(2026, 9, 30)),
    );
    final september = detail.past.single;
    expect(
      september.period.period,
      TimeRange(istMs(2026, 9, 1), istMs(2026, 10, 1)),
    );
    expect(
      september.dates,
      LocalDates(DateTime(2026, 9, 1), DateTime(2026, 9, 30)),
    );
    expect(september.period.limit, inr(8000));
    expect(september.period.netSpend, inr(9200));
    expect(september.period.hp, inr(-1200));
    expect(september.period.status, PeriodStatus.debt);

    // Carry off: nothing is carried and max HP returns to the limit.
    await container
        .read(budgetsProvider.notifier)
        .setCarryPenalty(food.id, false);
    final off = (await detailOf(
      food.id,
      (d) => d?.card.view.budget.carryPenalty == false,
    ))!;
    expect(off.carriedFrom, isNull);
    expect(off.card.view.maxHp, inr(8000));
  });

  test('not counted: rows in the budget\'s category and life with no amount '
      'in its currency, newest first', () async {
    final food = await create('food', 8000);
    final older = await restore('food', usd(30), on: istMs(2026, 10, 5, 12));
    final newer = await restore('food', usd(12), on: istMs(2026, 10, 18, 12));
    // Converted to INR: it counts.
    await restore('food', usd(20), converted: inr(1700));
    // Before the budget started.
    await restore('food', usd(40), on: istMs(2026, 9, 20, 12));
    // In INR.
    await restore('food', inr(100));
    // Another category, with no budget.
    await restore('travel', usd(50));
    // Review rows never count, so they are not in the snapshot.
    await restore('food', usd(60), status: TransactionStatus.review);

    final detail = (await detailOf(
      food.id,
      (d) => d != null && d.notCounted.length == 2,
    ))!;
    expect(
      [for (final i in detail.notCounted) i.transaction.id],
      [newer.id, older.id],
    );
    expect(detail.notCounted.first.localOccurredAt.day, 18);
    // The converted row and the INR row count; the USD rows deal nothing.
    expect(detail.card.view.netSpend, inr(1800));
  });

  test('is null for a missing budget and once the budget is ended', () async {
    expect(await detailOf('nope'), isNull);
    final food = await create('food', 8000);
    expect(await detailOf(food.id, (d) => d != null), isNotNull);
    await container.read(budgetRepositoryProvider).end(food.id);
    expect(await detailOf(food.id, (d) => d == null), isNull);
  });

  test('a failing snapshot is an error', () async {
    final failing = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        clockProvider.overrideWithValue(clock),
        timeChangeProvider.overrideWithValue(timeChanges.stream),
        gameSnapshotProvider.overrideWithValue(
          AsyncError<GameSnapshot>(StateError('boom'), StackTrace.empty),
        ),
      ],
    );
    addTearDown(failing.dispose);
    final sub = failing.listen<AsyncValue<BudgetDetail?>>(
      budgetDetailProvider('any'),
      (_, _) {},
      fireImmediately: true,
    );
    addTearDown(sub.close);
    final value = sub.read();
    expect(value.hasError, isTrue);
    expect(value.error, isA<StateError>());
  });

  test(
    'a rule that throws (no limit for a closed period) is an error',
    () async {
      final budget = Budget(
        id: 'b',
        categoryId: ids['food']!,
        currency: 'INR',
        carryPenalty: false,
        startedAt: istMs(2026, 9, 1),
      );
      final october = TimeRange(istMs(2026, 10, 1), istMs(2026, 11, 1));
      final snapshot = GameSnapshot(
        transactions: const [],
        budgets: [budget],
        // Only October has a limit, so September has none.
        limits: [
          BudgetLimit(
            budgetId: 'b',
            limit: inr(8000),
            effectiveFrom: istMs(2026, 10, 1),
            budgetCurrency: 'INR',
          ),
        ],
        resets: const [],
        periods: {'b': october},
        settings: AppSettings(),
        nowUtcMs: now,
        clock: clock,
      );
      final throwing = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(clock),
          timeChangeProvider.overrideWithValue(timeChanges.stream),
          gameSnapshotProvider.overrideWithValue(AsyncData(snapshot)),
        ],
      );
      addTearDown(throwing.dispose);
      final done = Completer<AsyncValue<BudgetDetail?>>();
      final sub = throwing.listen<AsyncValue<BudgetDetail?>>(
        budgetDetailProvider('b'),
        (_, next) {
          if (!next.isLoading && !done.isCompleted) done.complete(next);
        },
        fireImmediately: true,
      );
      addTearDown(sub.close);
      final value = await done.future.timeout(const Duration(seconds: 5));
      expect(value, isA<AsyncError<BudgetDetail?>>());
      expect(value.error, isA<StateError>());
    },
  );
}
