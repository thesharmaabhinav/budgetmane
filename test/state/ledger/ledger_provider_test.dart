import 'package:budgetmane/data/db/app_database.dart';
import 'package:budgetmane/domain/errors/model/money_overflow_error.dart';
import 'package:budgetmane/domain/ledger/model/ledger_query.dart';
import 'package:budgetmane/domain/ledger/model/period_totals.dart';
import 'package:budgetmane/domain/ledger/model/transaction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_direction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_origin.dart';
import 'package:budgetmane/domain/ledger/model/transaction_status.dart';
import 'package:budgetmane/domain/money/model/money.dart';
import 'package:budgetmane/state/categories/categories_provider.dart';
import 'package:budgetmane/state/clock_provider.dart';
import 'package:budgetmane/state/database_provider.dart';
import 'package:budgetmane/state/ledger/ledger_provider.dart';
import 'package:budgetmane/state/settings/settings_provider.dart';
import 'package:budgetmane/state/transactions/transactions_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fixed_clock.dart';
import '../../support/test_database.dart';

void main() {
  // 2026-10-18 14:35 IST.
  final now = localMs(ist, 2026, 10, 18, 14, 35);
  late AppDatabase db;
  late ProviderContainer container;
  late Map<String, String> ids;

  setUp(() async {
    db = openTestDatabase();
    container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        clockProvider.overrideWithValue(
          FixedClock(now, offsetAt: fixedZone(ist)),
        ),
      ],
    );
    await container.read(categoryRepositoryProvider).seedIfEmpty();
    ids = {for (final c in await db.select(db.categories).get()) c.slug: c.id};
  });

  tearDown(() async {
    container.dispose();
    await db.close();
  });

  Future<void> put(
    String id,
    String merchant, {
    TransactionStatus status = TransactionStatus.manual,
    String slug = 'food',
    int day = 18,
    Money? amount,
    TransactionDirection direction = TransactionDirection.debit,
  }) => container
      .read(transactionRepositoryProvider)
      .restore(
        Transaction(
          id: id,
          direction: direction,
          amount: amount ?? Money(100, 'INR'),
          merchant: merchant,
          categoryId: ids[slug]!,
          occurredAt: localMs(ist, 2026, 10, day, 9),
          createdAt: now,
          origin: status == TransactionStatus.manual
              ? TransactionOrigin.manual
              : TransactionOrigin.sms,
          status: status,
        ),
      );

  /// The ids [query] yields once the stream has data.
  Future<List<String>> idsFor(LedgerQuery query) async {
    final sub = container.listen(
      filteredTransactionsProvider(query),
      (_, _) {},
    );
    addTearDown(sub.close);
    await pumpEventQueue();
    return [for (final i in sub.read().requireValue) i.transaction.id];
  }

  test('all rows newest first, with the local wall clock', () async {
    await put('a', 'Swiggy', day: 16);
    await put('b', 'Uber', day: 18);
    final sub = container.listen(allTransactionsProvider, (_, _) {});
    addTearDown(sub.close);
    await pumpEventQueue();
    final items = sub.read().requireValue;
    expect([for (final i in items) i.transaction.id], ['b', 'a']);
    expect(items.first.localOccurredAt, DateTime.utc(2026, 10, 18, 9));
  });

  test('filters by status, search and category', () async {
    await put('auto', 'Swiggy', status: TransactionStatus.auto, day: 15);
    await put('manual', 'Uber', slug: 'travel', day: 16);
    await put('review', 'Uber', status: TransactionStatus.review, day: 17);
    await put('ignored', 'Zomato', status: TransactionStatus.ignored);

    expect(await idsFor(const LedgerQuery()), [
      'ignored',
      'review',
      'manual',
      'auto',
    ]);
    expect(
      await idsFor(const LedgerQuery(status: LedgerStatusFilter.counted)),
      ['manual', 'auto'],
    );
    expect(await idsFor(const LedgerQuery(text: ' UBER ')), [
      'review',
      'manual',
    ]);
    expect(
      await idsFor(
        const LedgerQuery(status: LedgerStatusFilter.review, text: 'zom'),
      ),
      isEmpty,
    );
    expect(await idsFor(LedgerQuery(categoryId: ids['travel'])), ['manual']);
  });

  test('a filtered list follows deletes', () async {
    await put('a', 'Swiggy');
    const query = LedgerQuery(text: 'swig');
    expect(await idsFor(query), ['a']);
    await container.read(transactionsProvider.notifier).delete('a');
    await pumpEventQueue();
    expect(
      container.read(filteredTransactionsProvider(query)).requireValue,
      isEmpty,
    );
  });

  group('periodTotalsProvider', () {
    /// Listens to the totals and lets the stream emit.
    Future<ProviderSubscription<AsyncValue<PeriodTotals?>>> listen() async {
      final sub = container.listen(periodTotalsProvider, (_, _) {});
      addTearDown(sub.close);
      await pumpEventQueue();
      return sub;
    }

    test('an empty ledger gives null', () async {
      final sub = await listen();
      expect(sub.read().requireValue, isNull);
    });

    test('sums counted rows of this period per currency', () async {
      await put('a', 'Swiggy', amount: Money(45000, 'INR'));
      await put('b', 'Zomato', amount: Money(30000, 'INR'), day: 2);
      await put('c', 'Steam', amount: Money(1299, 'USD'));
      await put(
        'd',
        'Acme',
        amount: Money(200000, 'INR'),
        direction: TransactionDirection.credit,
      );
      await put('r', 'Uber', status: TransactionStatus.review);
      await put('i', 'Uber', status: TransactionStatus.ignored);
      await put('old', 'Uber', day: -5);
      final sub = await listen();
      expect(
        sub.read().requireValue,
        PeriodTotals(
          debits: [Money(75000, 'INR'), Money(1299, 'USD')],
          credits: [Money(200000, 'INR')],
        ),
      );
    });

    test('rows but nothing counted gives empty totals', () async {
      await put('r', 'Uber', status: TransactionStatus.review);
      final sub = await listen();
      expect(sub.read().requireValue!.isEmpty, isTrue);
    });

    test('follows writes', () async {
      final sub = await listen();
      expect(sub.read().requireValue, isNull);
      await put('a', 'Swiggy', amount: Money(45000, 'INR'));
      await pumpEventQueue();
      expect(sub.read().requireValue!.debits, [Money(45000, 'INR')]);
    });

    test('a new periodStartDay re-derives the range', () async {
      await put('early', 'Swiggy', amount: Money(100, 'INR'), day: 10);
      await put('late', 'Uber', amount: Money(200, 'INR'), day: 16);
      final sub = await listen();
      expect(sub.read().requireValue!.debits, [Money(300, 'INR')]);
      await container.read(settingsProvider.notifier).setPeriodStartDay(15);
      await pumpEventQueue();
      expect(sub.read().requireValue!.debits, [Money(200, 'INR')]);
    });

    test('a new default currency leads the lists', () async {
      await put('a', 'Swiggy', amount: Money(100, 'INR'));
      await put('b', 'Steam', amount: Money(100, 'USD'));
      final sub = await listen();
      expect(
        [for (final m in sub.read().requireValue!.debits) m.currency],
        ['INR', 'USD'],
      );
      await container.read(settingsProvider.notifier).setDefaultCurrency('USD');
      await pumpEventQueue();
      expect(
        [for (final m in sub.read().requireValue!.debits) m.currency],
        ['USD', 'INR'],
      );
    });

    test('an overflowing total surfaces as an error, not retried', () async {
      const max = 0x7FFFFFFFFFFFFFFF;
      await put('a', 'Big', amount: Money(max, 'INR'));
      await put('b', 'Bigger', amount: Money(1, 'INR'));
      final sub = await listen();
      expect(sub.read(), isA<AsyncError<PeriodTotals?>>());
      expect(sub.read().isLoading, isFalse);
      expect(sub.read().error, isA<MoneyOverflowError>());
      await pumpEventQueue();
      expect(sub.read().hasError, isTrue);
    });
  });
}
