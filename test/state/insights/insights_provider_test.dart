import 'package:budgetmane/data/db/app_database.dart';
import 'package:budgetmane/data/repositories/category_repository.dart';
import 'package:budgetmane/domain/ledger/model/category.dart';
import 'package:budgetmane/domain/errors/model/money_overflow_error.dart';
import 'package:budgetmane/domain/ledger/model/category_breakdown.dart';
import 'package:budgetmane/domain/ledger/model/period_totals.dart';
import 'package:budgetmane/domain/ledger/model/transaction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_direction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_origin.dart';
import 'package:budgetmane/domain/ledger/model/transaction_status.dart';
import 'package:budgetmane/domain/money/model/money.dart';
import 'package:budgetmane/domain/time/model/range_kind.dart';
import 'package:budgetmane/domain/time/model/time_range.dart';
import 'package:budgetmane/state/budget/budget_detail_provider.dart';
import 'package:budgetmane/state/budget/budget_repository_provider.dart';
import 'package:budgetmane/state/categories/categories_provider.dart';
import 'package:budgetmane/state/clock_provider.dart';
import 'package:budgetmane/state/clock_tick_provider.dart';
import 'package:budgetmane/state/database_provider.dart';
import 'package:budgetmane/state/insights/insights_provider.dart';
import 'package:budgetmane/state/settings/settings_provider.dart';
import 'package:budgetmane/state/time_change_provider.dart';
import 'package:budgetmane/state/transactions/transactions_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uuid/uuid.dart';

import '../../support/fixed_clock.dart';
import '../../support/still_clock_tick.dart';
import '../../support/test_database.dart';

void main() {
  // The real tick listens for app lifecycle changes.
  TestWidgetsFlutterBinding.ensureInitialized();

  // Sunday 2026-10-18 14:35 IST.
  final oct18 = localMs(ist, 2026, 10, 18, 14, 35);
  late AppDatabase db;
  late ProviderContainer container;
  late Map<String, String> ids;

  /// Opens a database and container at [now], or on [movable] with the real
  /// [clockTickProvider] (its time-change stream silenced).
  Future<void> open(
    int now, {
    int periodStartDay = 15,
    MutableClock? movable,
    bool failCategories = false,
  }) async {
    db = openTestDatabase();
    container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        if (failCategories)
          categoryRepositoryProvider.overrideWith(
            (ref) => _FailingCategoryRepository(ref.watch(databaseProvider)),
          ),
        if (movable == null) ...[
          stillClockTickOverride(),
          clockProvider.overrideWithValue(
            FixedClock(now, offsetAt: fixedZone(ist)),
          ),
        ] else ...[
          clockProvider.overrideWithValue(movable),
          timeChangeProvider.overrideWithValue(const Stream<void>.empty()),
        ],
      ],
    );
    await container.read(categoryRepositoryProvider).seedIfEmpty();
    await container.read(settingsProvider.notifier).load();
    await container
        .read(settingsProvider.notifier)
        .setPeriodStartDay(periodStartDay);
    ids = {for (final c in await db.select(db.categories).get()) c.slug: c.id};
  }

  tearDown(() async {
    container.dispose();
    await db.close();
  });

  var n = 0;
  Future<void> put(
    Money amount, {
    required int at,
    TransactionDirection direction = TransactionDirection.debit,
    TransactionStatus status = TransactionStatus.manual,
    String slug = 'food',
  }) {
    final id = 'tx${n++}';
    return container
        .read(transactionRepositoryProvider)
        .restore(
          Transaction(
            id: id,
            direction: direction,
            amount: amount,
            merchant: 'Shop $id',
            categoryId: ids[slug]!,
            occurredAt: at,
            createdAt: at,
            origin: status == TransactionStatus.manual
                ? TransactionOrigin.manual
                : TransactionOrigin.sms,
            status: status,
            sourceHash: status == TransactionStatus.manual ? null : id,
          ),
        );
  }

  Future<InsightsTotals> read(RangeKind kind) async {
    final sub = container.listen(insightsTotalsProvider(kind), (_, _) {});
    addTearDown(sub.close);
    await pumpEventQueue();
    return sub.read().requireValue;
  }

  int at(int year, int month, int day) => localMs(ist, year, month, day, 9);

  test(
    'the range defaults to Month (the budget period) and can switch',
    () async {
      await open(oct18);
      final c = container;
      expect(c.read(insightsRangeProvider), RangeKind.period);
      c.read(insightsRangeProvider.notifier).select(RangeKind.week);
      expect(c.read(insightsRangeProvider), RangeKind.week);
      c.read(insightsRangeProvider.notifier).select(RangeKind.year);
      expect(c.read(insightsRangeProvider), RangeKind.year);
    },
  );

  test(
    'Month on 2026-10-18 with periodStartDay 15 is Oct 15 – Nov 14',
    () async {
      await open(oct18);
      final t = await read(RangeKind.period);
      expect(t.kind, RangeKind.period);
      expect(
        t.dates,
        LocalDates(DateTime(2026, 10, 15), DateTime(2026, 11, 14)),
      );
      expect(t.crossesYear, isFalse);
      expect(t.totals.isEmpty, isTrue);
    },
  );

  test('Month on 2026-12-20 crosses the year', () async {
    await open(localMs(ist, 2026, 12, 20, 10));
    final t = await read(RangeKind.period);
    expect(t.dates, LocalDates(DateTime(2026, 12, 15), DateTime(2027, 1, 14)));
    expect(t.crossesYear, isTrue);
  });

  test('Week is Monday to Sunday and counts only rows in it', () async {
    await open(oct18);
    await put(Money(100, 'INR'), at: at(2026, 10, 12));
    await put(Money(200, 'INR'), at: at(2026, 10, 18));
    await put(Money(400, 'INR'), at: at(2026, 10, 11));
    final t = await read(RangeKind.week);
    expect(t.dates, LocalDates(DateTime(2026, 10, 12), DateTime(2026, 10, 18)));
    expect(t.crossesYear, isFalse);
    expect(t.totals, PeriodTotals(debits: [Money(300, 'INR')]));
  });

  test('Year is Jan 1 – Dec 31 and excludes last year', () async {
    await open(oct18);
    await put(Money(100, 'INR'), at: at(2026, 1, 1));
    await put(Money(200, 'INR'), at: at(2026, 12, 31));
    await put(Money(400, 'INR'), at: at(2025, 12, 31));
    final t = await read(RangeKind.year);
    expect(t.dates, LocalDates(DateTime(2026, 1, 1), DateTime(2026, 12, 31)));
    expect(t.crossesYear, isFalse);
    expect(t.totals, PeriodTotals(debits: [Money(300, 'INR')]));
  });

  test('totals are per currency and direction, counted rows only', () async {
    await open(oct18);
    await put(Money(45000, 'INR'), at: at(2026, 10, 16));
    await put(Money(30000, 'INR'), at: at(2026, 10, 18));
    await put(Money(1299, 'USD'), at: at(2026, 10, 17));
    await put(
      Money(200000, 'INR'),
      at: at(2026, 10, 18),
      direction: TransactionDirection.credit,
    );
    await put(
      Money(999, 'INR'),
      at: at(2026, 10, 18),
      status: TransactionStatus.review,
    );
    await put(
      Money(888, 'INR'),
      at: at(2026, 10, 18),
      status: TransactionStatus.ignored,
    );
    // Before this period (it starts on the 15th).
    await put(Money(777, 'INR'), at: at(2026, 10, 14));
    final t = await read(RangeKind.period);
    expect(
      t.totals,
      PeriodTotals(
        debits: [Money(75000, 'INR'), Money(1299, 'USD')],
        credits: [Money(200000, 'INR')],
      ),
    );
  });

  test('only review and ignored rows give empty totals', () async {
    await open(oct18);
    await put(
      Money(999, 'INR'),
      at: at(2026, 10, 18),
      status: TransactionStatus.review,
    );
    await put(
      Money(888, 'INR'),
      at: at(2026, 10, 18),
      status: TransactionStatus.ignored,
    );
    for (final kind in RangeKind.values) {
      expect((await read(kind)).totals.isEmpty, isTrue, reason: '$kind');
    }
  });

  test('a new row re-derives the totals', () async {
    await open(oct18);
    final sub = container.listen(
      insightsTotalsProvider(RangeKind.period),
      (_, _) {},
    );
    addTearDown(sub.close);
    await pumpEventQueue();
    expect(sub.read().requireValue.totals.isEmpty, isTrue);
    await put(Money(500, 'INR'), at: at(2026, 10, 18));
    await pumpEventQueue();
    expect(
      sub.read().requireValue.totals,
      PeriodTotals(debits: [Money(500, 'INR')]),
    );
  });

  test(
    'Month follows the snapshot now: a reset after a missed midnight '
    'rolls it, and a debit after the reset is in its total (CAP-3)',
    () async {
      // The tick is read on the evening before the period start day, and the
      // clock passes midnight without the tick moving.
      final clock = MutableClock(
        localMs(ist, 2026, 10, 14, 23),
        offsetAt: fixedZone(ist),
      );
      await open(oct18, movable: clock);
      final food = await container
          .read(budgetRepositoryProvider)
          .create(
            categoryId: ids['food']!,
            limit: Money(800000, 'INR'),
            carryPenalty: false,
          );
      final sub = container.listen(
        insightsTotalsProvider(RangeKind.period),
        (_, _) {},
      );
      addTearDown(sub.close);
      await pumpEventQueue();
      expect(
        sub.read().requireValue.dates,
        LocalDates(DateTime(2026, 9, 15), DateTime(2026, 10, 14)),
      );

      clock.now = localMs(ist, 2026, 10, 15, 0, 30);
      await container.read(budgetRepositoryProvider).reset(food.id);
      await put(Money(500, 'INR'), at: localMs(ist, 2026, 10, 15, 0, 31));
      await pumpEventQueue();
      expect(
        sub.read().requireValue.dates,
        LocalDates(DateTime(2026, 10, 15), DateTime(2026, 11, 14)),
      );
      expect(
        sub.read().requireValue.totals,
        PeriodTotals(debits: [Money(500, 'INR')]),
      );
    },
  );

  test('the midnight tick rolls Week from Sunday to the next Monday', () async {
    final clock = MutableClock(oct18, offsetAt: fixedZone(ist));
    await open(oct18, movable: clock);
    final sub = container.listen(
      insightsTotalsProvider(RangeKind.week),
      (_, _) {},
    );
    addTearDown(sub.close);
    await pumpEventQueue();
    expect(
      sub.read().requireValue.dates,
      LocalDates(DateTime(2026, 10, 12), DateTime(2026, 10, 18)),
    );

    clock.now = localMs(ist, 2026, 10, 19);
    container.read(clockTickProvider.notifier).refresh();
    await pumpEventQueue();
    expect(
      sub.read().requireValue.dates,
      LocalDates(DateTime(2026, 10, 19), DateTime(2026, 10, 25)),
    );
  });

  test('a new default currency leads the lists and a new period start day '
      'moves Month, while listening', () async {
    await open(oct18);
    await put(Money(100, 'INR'), at: at(2026, 10, 16));
    await put(Money(100, 'USD'), at: at(2026, 10, 16));
    final sub = container.listen(
      insightsTotalsProvider(RangeKind.period),
      (_, _) {},
    );
    addTearDown(sub.close);
    await pumpEventQueue();
    expect(
      [for (final m in sub.read().requireValue.totals.debits) m.currency],
      ['INR', 'USD'],
    );
    expect(
      [for (final b in sub.read().requireValue.breakdowns) b.currency],
      ['INR', 'USD'],
    );

    await container.read(settingsProvider.notifier).setDefaultCurrency('USD');
    await pumpEventQueue();
    expect(
      [for (final m in sub.read().requireValue.totals.debits) m.currency],
      ['USD', 'INR'],
    );
    expect(
      [for (final b in sub.read().requireValue.breakdowns) b.currency],
      ['USD', 'INR'],
    );

    await container.read(settingsProvider.notifier).setPeriodStartDay(1);
    await pumpEventQueue();
    expect(
      sub.read().requireValue.dates,
      LocalDates(DateTime(2026, 10, 1), DateTime(2026, 10, 31)),
    );
  });

  test('carries the range and the category breakdowns', () async {
    await open(oct18);
    await put(Money(485000, 'INR'), at: at(2026, 10, 16));
    await put(Money(900000, 'INR'), at: at(2026, 10, 16), slug: 'bills');
    await put(Money(1299, 'USD'), at: at(2026, 10, 17), slug: 'travel');
    await put(
      Money(5000000, 'INR'),
      at: at(2026, 10, 18),
      direction: TransactionDirection.credit,
      slug: 'shopping',
    );
    await put(
      Money(999, 'INR'),
      at: at(2026, 10, 18),
      status: TransactionStatus.review,
      slug: 'travel',
    );
    final t = await read(RangeKind.period);
    expect(
      t.range,
      TimeRange(localMs(ist, 2026, 10, 15), localMs(ist, 2026, 11, 15)),
    );
    final cats = {
      for (final c in container.read(categoriesProvider).requireValue)
        c.slug: c,
    };
    expect(t.breakdowns, [
      CategoryBreakdown(TransactionDirection.debit, 'INR', [
        CategoryTotal(cats['bills']!, Money(900000, 'INR')),
        CategoryTotal(cats['food']!, Money(485000, 'INR')),
      ]),
      CategoryBreakdown(TransactionDirection.debit, 'USD', [
        CategoryTotal(cats['travel']!, Money(1299, 'USD')),
      ]),
      CategoryBreakdown(TransactionDirection.credit, 'INR', [
        CategoryTotal(cats['shopping']!, Money(5000000, 'INR')),
      ]),
    ]);
  });

  test('renaming a category re-derives the breakdowns', () async {
    await open(oct18);
    await put(Money(500, 'INR'), at: at(2026, 10, 18));
    final sub = container.listen(
      insightsTotalsProvider(RangeKind.period),
      (_, _) {},
    );
    addTearDown(sub.close);
    await pumpEventQueue();
    expect(
      sub.read().requireValue.breakdowns.single.totals.single.category.name,
      'Food & dining',
    );
    await container
        .read(categoriesProvider.notifier)
        .rename(
          ids['food']!,
          name: 'Eating out',
          iconKey: 'forkKnife',
          colorToken: 'cat-food',
        );
    await pumpEventQueue();
    expect(
      sub.read().requireValue.breakdowns.single.totals.single.category.name,
      'Eating out',
    );
  });

  test('a category archived after its rows were added still appears in the '
      'breakdowns', () async {
    await open(oct18);
    await put(Money(500, 'INR'), at: at(2026, 10, 18), slug: 'travel');
    final sub = container.listen(
      insightsTotalsProvider(RangeKind.period),
      (_, _) {},
    );
    addTearDown(sub.close);
    await pumpEventQueue();
    await container.read(categoriesProvider.notifier).archive(ids['travel']!);
    await pumpEventQueue();
    final total = sub.read().requireValue.breakdowns.single.totals.single;
    expect(total.category.id, ids['travel']);
    expect(total.category.isArchived, isTrue);
    expect(total.total, Money(500, 'INR'));
  });

  test('a categories error is the provider error', () async {
    await open(oct18, failCategories: true);
    await put(Money(500, 'INR'), at: at(2026, 10, 18));
    final sub = container.listen(
      insightsTotalsProvider(RangeKind.period),
      (_, _) {},
    );
    addTearDown(sub.close);
    await pumpEventQueue();
    expect(sub.read(), isA<AsyncError<InsightsTotals>>());
    expect(sub.read().error, same(_categoriesFailure));
  });

  test('an overflowing total surfaces as an error, not retried', () async {
    const max = 0x7FFFFFFFFFFFFFFF;
    await open(oct18);
    await put(Money(max, 'INR'), at: at(2026, 10, 16));
    await put(Money(1, 'INR'), at: at(2026, 10, 17));
    final sub = container.listen(
      insightsTotalsProvider(RangeKind.period),
      (_, _) {},
    );
    addTearDown(sub.close);
    await pumpEventQueue();
    expect(sub.read(), isA<AsyncError<InsightsTotals>>());
    expect(sub.read().isLoading, isFalse);
    expect(sub.read().error, isA<MoneyOverflowError>());
    await pumpEventQueue();
    expect(sub.read().hasError, isTrue);
  });
}

final _categoriesFailure = StateError('categories unreadable');

/// Seeds like the real repository but its watch fails.
class _FailingCategoryRepository extends CategoryRepository {
  _FailingCategoryRepository(AppDatabase db) : super(db, const Uuid());

  @override
  Stream<List<Category>> watchAll() => Stream.error(_categoriesFailure);
}
