import 'dart:async';

import 'package:budgetmane/data/db/app_database.dart';
import 'package:budgetmane/domain/budget/model/budget.dart';
import 'package:budgetmane/domain/game/model/game_snapshot.dart';
import 'package:budgetmane/domain/ledger/model/transaction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_direction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_origin.dart';
import 'package:budgetmane/domain/ledger/model/transaction_status.dart';
import 'package:budgetmane/domain/money/model/money.dart';
import 'package:budgetmane/state/budget/budget_repository_provider.dart';
import 'package:budgetmane/state/budget/needs_rate_provider.dart';
import 'package:budgetmane/state/categories/categories_provider.dart';
import 'package:budgetmane/state/clock_provider.dart';
import 'package:budgetmane/state/database_provider.dart';
import 'package:budgetmane/state/game_snapshot_provider.dart';
import 'package:budgetmane/state/settings/settings_provider.dart';
import 'package:budgetmane/state/time_change_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fixed_clock.dart';
import '../../support/test_database.dart';

int istMs(int y, int m, int d, [int h = 0, int min = 0]) =>
    localMs(ist, y, m, d, h, min);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final now = istMs(2026, 10, 20, 9);
  late AppDatabase db;
  late StreamController<void> timeChanges;
  late ProviderContainer container;
  late Map<String, String> ids;

  setUp(() async {
    db = openTestDatabase();
    timeChanges = StreamController<void>.broadcast();
    container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        clockProvider.overrideWithValue(
          MutableClock(now, offsetAt: fixedZone(ist)),
        ),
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

  /// Waits for a snapshot whose budgets pass [where].
  Future<void> snapshotWhere(bool Function(List<Budget>) where) {
    final done = Completer<void>();
    final sub = container.listen<AsyncValue<GameSnapshot>>(
      gameSnapshotProvider,
      (_, next) {
        final s = next.value;
        if (s != null && where(s.budgets) && !done.isCompleted) done.complete();
      },
      fireImmediately: true,
    );
    return done.future
        .timeout(const Duration(seconds: 5))
        .whenComplete(sub.close);
  }

  String? needsRateOf(Transaction t) {
    final sub = container.listen<String?>(
      needsRateCurrencyProvider(t),
      (_, _) {},
    );
    final value = sub.read();
    sub.close();
    return value;
  }

  Transaction tx(
    String slug,
    Money amount, {
    Money? converted,
    TransactionStatus status = TransactionStatus.manual,
  }) => Transaction(
    id: 'tx',
    direction: TransactionDirection.debit,
    amount: amount,
    converted: converted,
    merchant: 'Shop',
    categoryId: ids[slug]!,
    occurredAt: now,
    createdAt: now,
    origin: TransactionOrigin.manual,
    status: status,
  );

  Future<Budget> create(String slug) => container
      .read(budgetRepositoryProvider)
      .create(
        categoryId: ids[slug]!,
        limit: Money(800000, 'INR'),
        carryPenalty: false,
      );

  test('a USD row in a category with an INR budget names INR, whatever its '
      'status', () async {
    await create('food');
    await snapshotWhere((b) => b.isNotEmpty);
    expect(needsRateOf(tx('food', Money(1200, 'USD'))), 'INR');
    expect(
      needsRateOf(
        tx('food', Money(1200, 'USD'), status: TransactionStatus.review),
      ),
      'INR',
    );
  });

  test('a row with an amount or converted amount in INR needs none', () async {
    await create('food');
    await snapshotWhere((b) => b.isNotEmpty);
    expect(needsRateOf(tx('food', Money(45000, 'INR'))), isNull);
    expect(
      needsRateOf(
        tx('food', Money(1200, 'USD'), converted: Money(100000, 'INR')),
      ),
      isNull,
    );
  });

  test('no active budget on the category: null', () async {
    final food = await create('food');
    await snapshotWhere((b) => b.isNotEmpty);
    expect(needsRateOf(tx('travel', Money(1200, 'USD'))), isNull);
    await container.read(budgetRepositoryProvider).end(food.id);
    await snapshotWhere((b) => b.every((x) => !x.isActive));
    expect(needsRateOf(tx('food', Money(1200, 'USD'))), isNull);
  });
}
