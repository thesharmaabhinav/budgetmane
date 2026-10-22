import 'dart:async';

import 'package:budgetmane/data/db/app_database.dart';
import 'package:budgetmane/domain/budget/model/bar_change.dart';
import 'package:budgetmane/domain/ledger/model/transaction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_direction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_origin.dart';
import 'package:budgetmane/domain/ledger/model/transaction_status.dart';
import 'package:budgetmane/domain/money/model/money.dart';
import 'package:budgetmane/state/budget/bar_changes_provider.dart';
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

  // 2026-10-20 09:00 IST.
  final now = istMs(2026, 10, 20, 9);
  late AppDatabase db;
  late MutableClock clock;
  late StreamController<void> timeChanges;
  late ProviderContainer container;
  late Map<String, String> ids;
  late List<BarChangeBatch> batches;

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
    batches = [];
  });

  tearDown(() async {
    container.dispose();
    await timeChanges.close();
    await db.close();
  });

  /// Waits until the snapshot has data, then starts recording batches.
  Future<void> listen() async {
    final ready = Completer<void>();
    final sub = container.listen(gameSnapshotProvider, (_, next) {
      if (next.hasValue && !ready.isCompleted) ready.complete();
    }, fireImmediately: true);
    await ready.future.timeout(const Duration(seconds: 5));
    sub.close();
    container.listen<BarChangeBatch>(
      barChangesProvider,
      (_, next) => batches.add(next),
      fireImmediately: true,
    );
  }

  /// The first batch after the recorded ones whose changes pass [where].
  Future<BarChangeBatch> nextBatch(bool Function(BarChangeBatch) where) async {
    final deadline = DateTime.now().add(const Duration(seconds: 5));
    var seen = 0;
    while (DateTime.now().isBefore(deadline)) {
      for (; seen < batches.length; seen++) {
        if (where(batches[seen])) return batches[seen];
      }
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    fail('no matching batch in $batches');
  }

  Future<String> createFood({String limit = '8000'}) async {
    final previous = clock.now;
    clock.now = istMs(2026, 10, 1, 8);
    try {
      final b = await container
          .read(budgetsProvider.notifier)
          .create(
            categoryId: ids['food'],
            amountText: limit,
            currency: 'INR',
            carryPenalty: false,
          );
      return b.id;
    } finally {
      clock.now = previous;
    }
  }

  Transaction sms(String id, int amountMinor) => Transaction(
    id: id,
    direction: TransactionDirection.debit,
    amount: Money(amountMinor, 'INR'),
    merchant: 'Swiggy',
    categoryId: ids['food']!,
    occurredAt: istMs(2026, 10, 20, 8),
    createdAt: istMs(2026, 10, 20, 8),
    origin: TransactionOrigin.sms,
    status: TransactionStatus.auto,
    sourceHash: 'hash-$id',
  );

  bool hasChange(BarChangeBatch b) => b.changes.isNotEmpty;

  test('a cold start with existing spend is the baseline', () async {
    final budgetId = await createFood();
    await container
        .read(transactionRepositoryProvider)
        .restore(sms('s', 45000));
    await listen();
    expect(batches, hasLength(1));
    final baseline = batches.single;
    expect(baseline.seq, 0);
    expect(baseline.changes, isEmpty);
    expect(baseline.activePeriodStarts.keys, [budgetId]);
    expect(baseline.activePeriodStarts[budgetId], istMs(2026, 10, 1, 8));
  });

  test('a manual add is a user hit', () async {
    final budgetId = await createFood();
    await listen();
    await container
        .read(transactionsProvider.notifier)
        .add(
          direction: TransactionDirection.debit,
          amountText: '450',
          currency: 'INR',
          merchant: 'Cafe',
          categoryId: ids['food'],
          date: DateTime(2026, 10, 20),
        );
    final batch = await nextBatch(hasChange);
    expect(batch.seq, greaterThan(0));
    final change = batch.changes.single;
    expect(change.budgetId, budgetId);
    expect(change.userMade, isTrue);
    expect(change.hits.single.amount, Money(45000, 'INR'));
    expect(change.hits.single.origin, ChangeOrigin.user);
    expect(batch.activePeriodStarts, contains(budgetId));
  });

  test('an sms row inserted by the repository is a scan hit', () async {
    await createFood();
    await listen();
    await container
        .read(transactionRepositoryProvider)
        .restore(sms('s', 30000));
    final change = (await nextBatch(hasChange)).changes.single;
    expect(change.userMade, isFalse);
    expect(change.hits.single.origin, ChangeOrigin.scan);
  });

  test('an sms row edited through the notifier is a user hit', () async {
    await createFood();
    final row = sms('s', 30000);
    await container.read(transactionRepositoryProvider).restore(row);
    await listen();
    await container
        .read(transactionsProvider.notifier)
        .edit(
          row,
          direction: TransactionDirection.debit,
          amountText: '500',
          currency: 'INR',
          merchant: 'Swiggy',
          categoryId: ids['food'],
          date: DateTime(2026, 10, 20),
        );
    final change = (await nextBatch(hasChange)).changes.single;
    expect(change.hits.single.amount, Money(20000, 'INR'));
    expect(change.hits.single.origin, ChangeOrigin.user);
    expect(change.userMade, isTrue);
    // The diff consumed the mark.
    expect(container.read(userLedgerEditsProvider), isEmpty);
  });

  test('deleting a row marks it as a user edit before the write', () async {
    await createFood();
    final credit = Transaction(
      id: 'c',
      direction: TransactionDirection.credit,
      amount: Money(30000, 'INR'),
      merchant: 'Refund',
      categoryId: ids['food']!,
      occurredAt: istMs(2026, 10, 20, 8),
      createdAt: istMs(2026, 10, 20, 8),
      origin: TransactionOrigin.sms,
      status: TransactionStatus.auto,
      sourceHash: 'hash-c',
    );
    await container.read(transactionRepositoryProvider).restore(credit);
    await container
        .read(transactionRepositoryProvider)
        .restore(sms('s', 50000));
    await listen();
    await container.read(transactionsProvider.notifier).delete('c');
    final change = (await nextBatch(hasChange)).changes.single;
    expect(change.hits.single.amount, Money(30000, 'INR'));
    expect(change.hits.single.origin, ChangeOrigin.user);
    expect(change.userMade, isTrue);
    expect(container.read(userLedgerEditsProvider), isEmpty);
  });

  test(
    'putting back a tombstoned sms debit through the notifier is user made',
    () async {
      await createFood();
      await container
          .read(transactionRepositoryProvider)
          .restore(sms('s', 50000));
      await listen();
      final deleted = await container
          .read(transactionsProvider.notifier)
          .delete('s');
      final first = await nextBatch(hasChange);
      expect(first.changes.single.isDrop, isFalse);

      // Deleting an import keeps it as ignored (AD-9), so Undo is a status
      // restore, not a re-insert.
      await container
          .read(transactionsProvider.notifier)
          .restoreStatus(deleted);
      final change = (await nextBatch((b) => b.seq > first.seq && hasChange(b)))
          .changes
          .single;
      expect(change.hits.single.amount, Money(50000, 'INR'));
      expect(change.hits.single.origin, ChangeOrigin.user);
      expect(change.userMade, isTrue);
      expect(container.read(userLedgerEditsProvider), isEmpty);
    },
  );

  test('a lower limit is trail only', () async {
    final budgetId = await createFood();
    await listen();
    await container
        .read(budgetsProvider.notifier)
        .updateLimit(budgetId, Money(600000, 'INR'));
    final change = (await nextBatch(hasChange)).changes.single;
    expect(change.isTrailOnly, isTrue);
    expect(change.userMade, isFalse);
  });

  test('an ended budget leaves activePeriodStarts', () async {
    final budgetId = await createFood();
    await listen();
    await container.read(budgetsProvider.notifier).end(budgetId);
    final batch = await nextBatch(
      (b) => b.seq > 0 && !b.activePeriodStarts.containsKey(budgetId),
    );
    expect(batch.changes, isEmpty);
  });
}
