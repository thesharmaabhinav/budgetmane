import 'package:budgetmane/domain/budget/model/budget.dart';
import 'package:budgetmane/domain/budget/model/budget_limit.dart';
import 'package:budgetmane/domain/budget/rules/overall_health.dart';
import 'package:budgetmane/domain/ledger/model/transaction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_direction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_origin.dart';
import 'package:budgetmane/domain/ledger/model/transaction_status.dart';
import 'package:budgetmane/domain/money/model/money.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fixed_clock.dart';

void main() {
  int istMs(int y, int m, int d) => localMs(ist, y, m, d);

  final now = istMs(2026, 4, 20);
  final clock = FixedClock(now, offsetAt: fixedZone(ist));

  Budget budget(
    String id,
    String category,
    String currency, {
    int? startedAt,
    int? endedAt,
  }) => Budget(
    id: id,
    categoryId: category,
    currency: currency,
    carryPenalty: true,
    startedAt: startedAt ?? istMs(2026, 3, 10),
    endedAt: endedAt,
  );

  BudgetLimit limit(Budget b, int amount) => BudgetLimit(
    budgetId: b.id,
    limit: Money(amount, b.currency),
    effectiveFrom: b.startedAt,
    budgetCurrency: b.currency,
  );

  Transaction debit(String id, Budget b, int amount, int at) => Transaction(
    id: id,
    direction: TransactionDirection.debit,
    amount: Money(amount, b.currency),
    merchant: 'Shop',
    categoryId: b.categoryId,
    occurredAt: at,
    createdAt: at,
    origin: TransactionOrigin.manual,
    status: TransactionStatus.manual,
  );

  // Ratio 0.4: 8000 − 4800 = 3200 of 8000.
  final food = budget('food-b', 'food', 'INR');
  // Ratio −1: 100 − 300 = −200 of 100, clamped.
  final travel = budget('travel-b', 'travel', 'USD');
  // Ended before now: excluded even though it is healthy.
  final ended = budget('fun-b', 'fun', 'INR', endedAt: istMs(2026, 4, 5));
  // Started after now (clock set back): no current period, skipped.
  final future = budget('gym-b', 'gym', 'INR', startedAt: istMs(2026, 5, 1));
  // Ended after now: still excluded although now lies in its life.
  final endedLater = budget(
    'pets-b',
    'pets',
    'INR',
    endedAt: istMs(2026, 4, 25),
  );
  // Carry on: March debt 1000 shrinks April's max HP to 7000, and April
  // spend 3500 leaves 3500 of 7000 (0.5, not 4500 / 8000).
  final rent = budget('rent-b', 'rent', 'INR');

  final limits = [
    limit(food, 8000),
    limit(travel, 100),
    limit(ended, 1000),
    limit(future, 1000),
    limit(endedLater, 1000),
    limit(rent, 8000),
  ];
  final ledger = [
    debit('f', food, 4800, istMs(2026, 4, 10)),
    debit('t', travel, 300, istMs(2026, 4, 10)),
    debit('r1', rent, 9000, istMs(2026, 3, 15)),
    debit('r2', rent, 3500, istMs(2026, 4, 10)),
  ];

  double? health(Iterable<Budget> budgets) => overallHealth(
    budgets,
    limits: limits,
    resets: const [],
    ledger: ledger,
    periodStartDay: 1,
    clock: clock,
    nowUtcMs: now,
  );

  test('is the mean ratio over active budgets, excluding ended ones', () {
    expect(health([food, travel, ended]), closeTo(-0.3, 1e-12));
  });

  test('skips a budget with no period at now', () {
    expect(health([food, travel, ended, future]), closeTo(-0.3, 1e-12));
    expect(health([future]), isNull);
  });

  test('is null with no budgets or only ended ones', () {
    expect(health(const []), isNull);
    expect(health([ended]), isNull);
  });

  test('excludes an ended budget whose endedAt is after now', () {
    expect(health([food, travel, endedLater]), closeTo(-0.3, 1e-12));
    expect(health([endedLater]), isNull);
  });

  test('uses the carried max HP, not the plain limit', () {
    expect(health([rent]), closeTo(0.5, 1e-12));
  });

  test('shares a memo with the caller', () {
    final memo = <(String, int), Money>{};
    final value = overallHealth(
      [food, travel],
      limits: limits,
      resets: const [],
      ledger: ledger,
      periodStartDay: 1,
      clock: clock,
      nowUtcMs: now,
      memo: memo,
    );
    expect(value, closeTo(-0.3, 1e-12));
    // March and April for each budget.
    expect(memo.length, 4);
  });
}
