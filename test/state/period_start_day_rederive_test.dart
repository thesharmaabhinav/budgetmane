import 'dart:async';

import 'package:budgetmane/data/db/app_database.dart';
import 'package:budgetmane/domain/budget/model/budget.dart';
import 'package:budgetmane/domain/budget/model/budget_view.dart';
import 'package:budgetmane/domain/budget/model/past_period.dart';
import 'package:budgetmane/domain/budget/model/period_status.dart';
import 'package:budgetmane/domain/ledger/model/period_totals.dart';
import 'package:budgetmane/domain/ledger/model/transaction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_direction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_origin.dart';
import 'package:budgetmane/domain/ledger/model/transaction_status.dart';
import 'package:budgetmane/domain/money/model/money.dart';
import 'package:budgetmane/domain/settings/model/app_settings.dart';
import 'package:budgetmane/domain/time/model/time_range.dart';
import 'package:budgetmane/state/budget/budget_detail_provider.dart';
import 'package:budgetmane/state/budget/budget_repository_provider.dart';
import 'package:budgetmane/state/budget/budget_views_provider.dart';
import 'package:budgetmane/state/categories/categories_provider.dart';
import 'package:budgetmane/state/clock_provider.dart';
import 'package:budgetmane/state/database_provider.dart';
import 'package:budgetmane/state/ledger/ledger_provider.dart';
import 'package:budgetmane/state/settings/settings_provider.dart';
import 'package:budgetmane/state/time_change_provider.dart';
import 'package:budgetmane/state/transactions/transactions_provider.dart';
import 'package:drift/drift.dart' show TableUpdate;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:flutter_test/flutter_test.dart';

import '../support/fixed_clock.dart';
import '../support/test_database.dart';

int istMs(int y, int m, int d, [int h = 0, int min = 0]) =>
    localMs(ist, y, m, d, h, min);

Money inr(int rupees) => Money(rupees * 100, 'INR');

/// Story 2.10 (FR38): a `periodStartDay` change re-derives every period, HP,
/// carry, past period, `periodStreak` and Home total, and writes only the
/// `settings` rows. Every expected value is hand-calculated in the story
/// spec's Implementation Notes.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // 2026-10-16 09:00 IST: Sep 15 – Oct 15 (day 15) is still in grace until
  // Oct 18, while Sep 1 – Oct 1 (day 1) is final.
  final now = istMs(2026, 10, 16, 9);
  late AppDatabase db;
  late MutableClock clock;
  late StreamController<void> timeChanges;
  late ProviderContainer container;
  late Budget food;

  /// The first settled value of [provider] (data, not reloading) that
  /// passes [where].
  Future<T> first<T>(
    ProviderListenable<AsyncValue<T>> provider, [
    bool Function(T)? where,
  ]) {
    final done = Completer<T>();
    final sub = container.listen<AsyncValue<T>>(provider, (_, next) {
      if (next.hasError && !done.isCompleted) {
        done.completeError(next.error!, next.stackTrace);
      }
      if (!next.hasValue || next.isLoading || done.isCompleted) return;
      final value = next.requireValue;
      if (where == null || where(value)) done.complete(value);
    }, fireImmediately: true);
    return done.future
        .timeout(const Duration(seconds: 5))
        .whenComplete(sub.close);
  }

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
    // An onboarded install has every settings row stored.
    await container.read(settingsRepositoryProvider).save(AppSettings());
    await container.read(settingsProvider.notifier).load();
    final foodId = (await db.select(db.categories).get())
        .singleWhere((c) => c.slug == 'food')
        .id;

    // Food INR, ₹8,000, carry on, started 2026-07-01 08:00.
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
    await timeChanges.close();
    await db.close();
  });

  Future<BudgetView> viewFor(int day) async => (await first(
    budgetViewsProvider,
    (views) =>
        container.read(settingsProvider).periodStartDay == day &&
        views.single.netSpend != null,
  )).single;

  Future<BudgetDetail> detailFor(int day) async => (await first<BudgetDetail?>(
    budgetDetailProvider(food.id),
    (d) => d != null && container.read(settingsProvider).periodStartDay == day,
  ))!;

  Future<PeriodTotals> totals() async =>
      (await first<PeriodTotals?>(periodTotalsProvider, (t) => t != null))!;

  PastPeriod past(
    TimeRange period, {
    required int net,
    required int hp,
    required PeriodStatus status,
  }) => PastPeriod(
    period: period,
    limit: inr(8000),
    netSpend: inr(net),
    hp: inr(hp),
    status: status,
  );

  Future<void> expectDayOne() async {
    final view = await viewFor(1);
    expect(view.period, TimeRange(istMs(2026, 10, 1), istMs(2026, 11, 1)));
    expect(view.limit, inr(8000));
    expect(view.carried, inr(0));
    expect(view.maxHp, inr(8000));
    expect(view.netSpend, inr(6500));
    expect(view.hp, inr(1500));
    expect(view.periodStreak, 1);

    final detail = await detailFor(1);
    expect(detail.carriedFrom, isNull);
    expect(detail.past.map((item) => item.period), [
      past(
        TimeRange(istMs(2026, 9, 1), istMs(2026, 10, 1)),
        net: 3000,
        hp: 4000,
        status: PeriodStatus.survived,
      ),
      past(
        TimeRange(istMs(2026, 8, 1), istMs(2026, 9, 1)),
        net: 9000,
        hp: -1000,
        status: PeriodStatus.debt,
      ),
      past(
        TimeRange(istMs(2026, 7, 1, 8), istMs(2026, 8, 1)),
        net: 2000,
        hp: 6000,
        status: PeriodStatus.partial,
      ),
    ]);

    expect((await totals()).debits, [inr(6500)]);
  }

  Future<void> expectDayFifteen() async {
    final view = await viewFor(15);
    expect(view.period, TimeRange(istMs(2026, 10, 15), istMs(2026, 11, 15)));
    expect(view.limit, inr(8000));
    expect(view.carried, inr(1000));
    expect(view.maxHp, inr(7000));
    expect(view.netSpend, inr(500));
    expect(view.hp, inr(6500));
    expect(view.periodStreak, 2);

    final detail = await detailFor(15);
    expect(detail.carriedFrom?.first, DateTime(2026, 9, 15));
    expect(detail.carriedFrom?.last, DateTime(2026, 10, 14));
    expect(detail.past.map((item) => item.period), [
      past(
        TimeRange(istMs(2026, 9, 15), istMs(2026, 10, 15)),
        net: 9000,
        hp: -1000,
        status: PeriodStatus.inGrace,
      ),
      past(
        TimeRange(istMs(2026, 8, 15), istMs(2026, 9, 15)),
        net: 4500,
        hp: 3500,
        status: PeriodStatus.survived,
      ),
      past(
        TimeRange(istMs(2026, 7, 15), istMs(2026, 8, 15)),
        net: 6500,
        hp: 1500,
        status: PeriodStatus.survived,
      ),
      past(
        TimeRange(istMs(2026, 7, 1, 8), istMs(2026, 7, 15)),
        net: 0,
        hp: 8000,
        status: PeriodStatus.partial,
      ),
    ]);

    expect((await totals()).debits, [inr(500)]);
  }

  test('1 → 15 → 1 re-derives periods, HP, carry, past periods, streak and '
      'totals to the hand-calculated values', () async {
    await expectDayOne();

    await container.read(settingsProvider.notifier).setPeriodStartDay(15);
    await expectDayFifteen();

    await container.read(settingsProvider.notifier).setPeriodStartDay(1);
    await expectDayOne();
  });

  test('the change writes only the settings rows', () async {
    await expectDayOne();

    Future<List<Object>> rows() async => [
      ...await db.select(db.budgets).get(),
      ...await db.select(db.budgetLimits).get(),
      ...await db.select(db.budgetResets).get(),
      ...await db.select(db.transactions).get(),
      ...await db.select(db.categories).get(),
      ...await db.select(db.senderRules).get(),
      ...await db.select(db.awardUnlocks).get(),
    ];
    Future<Map<String, String>> settingsRows() async => {
      for (final s in await db.select(db.settings).get()) s.key: s.valueJson,
    };

    final rowsBefore = await rows();
    final settingsBefore = await settingsRows();
    final touched = <String>{};
    final sub = db.tableUpdates().listen(
      (updates) => touched.addAll(updates.map((TableUpdate u) => u.table)),
    );
    addTearDown(sub.cancel);

    await container.read(settingsProvider.notifier).setPeriodStartDay(15);
    await expectDayFifteen();

    expect(touched, {'settings'});
    expect(await rows(), rowsBefore);
    final settingsAfter = await settingsRows();
    expect(settingsAfter.keys, unorderedEquals(settingsBefore.keys));
    expect(
      {
        for (final key in settingsAfter.keys)
          if (settingsAfter[key] != settingsBefore[key]) key,
      },
      {'periodStartDay'},
    );
    expect(settingsAfter['periodStartDay'], '15');

    touched.clear();
    await container.read(settingsProvider.notifier).setPeriodStartDay(1);
    await expectDayOne();
    expect(touched, {'settings'});
    expect(await rows(), rowsBefore);
    expect(await settingsRows(), settingsBefore);
  });
}
