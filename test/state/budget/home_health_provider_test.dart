import 'dart:async';

import 'package:budgetmane/data/db/app_database.dart';
import 'package:budgetmane/domain/budget/model/budget.dart';
import 'package:budgetmane/domain/budget/model/budget_view.dart';
import 'package:budgetmane/domain/budget/model/home_health_data.dart';
import 'package:budgetmane/domain/budget/model/hp_band.dart';
import 'package:budgetmane/domain/ledger/model/transaction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_direction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_origin.dart';
import 'package:budgetmane/domain/ledger/model/transaction_status.dart';
import 'package:budgetmane/domain/money/model/money.dart';
import 'package:budgetmane/state/budget/budget_repository_provider.dart';
import 'package:budgetmane/state/budget/budget_views_provider.dart';
import 'package:budgetmane/state/budget/home_health_provider.dart';
import 'package:budgetmane/state/categories/categories_provider.dart';
import 'package:budgetmane/state/clock_provider.dart';
import 'package:budgetmane/state/database_provider.dart';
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

  // 2026-10-20 09:00 IST.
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

  /// The first [HomeHealthData] that passes [where].
  Future<HomeHealthData> health([bool Function(HomeHealthData)? where]) {
    final done = Completer<HomeHealthData>();
    final sub = container.listen<AsyncValue<HomeHealthData>>(
      homeHealthProvider,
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

  /// Starts a budget on [slug] early in October, so October spends count.
  Future<Budget> budget(String slug, int limitRupees) async {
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
  }

  var txCount = 0;
  Future<void> spend(String slug, int rupees) => container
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
      );

  test('two budgets: 70%, healthy, Food then Travel', () async {
    await budget('travel', 5000);
    await budget('food', 8000);
    await spend('food', 4800);
    final h = await health((h) => h.bars.length == 2 && h.overall! < 1);
    expect(h.overall, closeTo(0.7, 1e-9));
    expect(h.band, HpBand.healthy);
    expect(h.percent, 70);
    expect([for (final b in h.bars) b.category.slug], ['food', 'travel']);
  });

  test('a mean in debt: 0%, debt', () async {
    await budget('food', 1000);
    await budget('travel', 1000);
    await spend('food', 1500); // -0.5
    await spend('travel', 800); // 0.2
    final h = await health((h) => h.overall != null && h.overall! < 0);
    expect(h.overall, closeTo(-0.15, 1e-9));
    expect(h.band, HpBand.debt);
    expect(h.percent, 0);
    expect(h.bars, hasLength(2));
  });

  test('no budgets: overall, band and percent are null', () async {
    final h = await health();
    expect(h.overall, isNull);
    expect(h.band, isNull);
    expect(h.percent, isNull);
    expect(h.bars, isEmpty);
  });

  test('an ended budget leaves the mean and the bars', () async {
    await budget('food', 8000);
    final travel = await budget('travel', 5000);
    await spend('food', 4800);
    await health((h) => h.bars.length == 2 && h.percent == 70);

    await container.read(budgetRepositoryProvider).end(travel.id);
    final h = await health((h) => h.bars.length == 1);
    expect(h.overall, closeTo(0.4, 1e-9));
    expect(h.percent, 40);
    expect(h.band, HpBand.healthy);
    expect(h.bars.single.category.slug, 'food');
  });

  test('ending the last budget gives the empty state', () async {
    final food = await budget('food', 8000);
    await health((h) => h.bars.length == 1);
    await container.read(budgetRepositoryProvider).end(food.id);
    final h = await health((h) => h.overall == null);
    expect(h.bars, isEmpty);
  });

  test('an erroring source passes through', () async {
    for (final failing in [
      ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(clock),
          timeChangeProvider.overrideWithValue(timeChanges.stream),
          overallHealthProvider.overrideWithValue(
            AsyncError<double?>(StateError('boom'), StackTrace.empty),
          ),
        ],
      ),
      ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(clock),
          timeChangeProvider.overrideWithValue(timeChanges.stream),
          budgetViewsProvider.overrideWithValue(
            AsyncError<List<BudgetView>>(StateError('boom'), StackTrace.empty),
          ),
        ],
      ),
    ]) {
      addTearDown(failing.dispose);
      await failing.read(settingsProvider.notifier).load();
      final done = Completer<Object>();
      final sub = failing.listen<AsyncValue<HomeHealthData>>(
        homeHealthProvider,
        (_, next) {
          if (next.hasError && !done.isCompleted) done.complete(next.error!);
        },
        fireImmediately: true,
      );
      addTearDown(sub.close);
      expect(
        await done.future.timeout(const Duration(seconds: 5)),
        isA<StateError>(),
      );
    }
  });

  test('stays loading until both sources have a value', () {
    final loading = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        clockProvider.overrideWithValue(clock),
        timeChangeProvider.overrideWithValue(timeChanges.stream),
        overallHealthProvider.overrideWithValue(const AsyncData(0.5)),
        budgetViewsProvider.overrideWithValue(const AsyncLoading()),
      ],
    );
    addTearDown(loading.dispose);
    expect(loading.read(homeHealthProvider), isA<AsyncLoading>());
  });
}
