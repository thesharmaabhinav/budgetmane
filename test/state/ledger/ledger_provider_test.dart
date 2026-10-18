import 'package:budgetmane/data/db/app_database.dart';
import 'package:budgetmane/domain/ledger/model/ledger_query.dart';
import 'package:budgetmane/domain/ledger/model/transaction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_direction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_origin.dart';
import 'package:budgetmane/domain/ledger/model/transaction_status.dart';
import 'package:budgetmane/domain/money/model/money.dart';
import 'package:budgetmane/state/categories/categories_provider.dart';
import 'package:budgetmane/state/clock_provider.dart';
import 'package:budgetmane/state/database_provider.dart';
import 'package:budgetmane/state/ledger/ledger_provider.dart';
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
  }) => container
      .read(transactionRepositoryProvider)
      .restore(
        Transaction(
          id: id,
          direction: TransactionDirection.debit,
          amount: Money(100, 'INR'),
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
}
