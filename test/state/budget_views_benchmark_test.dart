import 'dart:math';

import 'package:budgetmane/domain/budget/model/budget.dart';
import 'package:budgetmane/domain/budget/model/budget_limit.dart';
import 'package:budgetmane/domain/budget/model/budget_reset.dart';
import 'package:budgetmane/domain/budget/rules/max_hp.dart';
import 'package:budgetmane/domain/game/model/game_snapshot.dart';
import 'package:budgetmane/domain/ledger/model/transaction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_direction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_origin.dart';
import 'package:budgetmane/domain/ledger/model/transaction_status.dart';
import 'package:budgetmane/domain/money/model/money.dart';
import 'package:budgetmane/domain/settings/model/app_settings.dart';
import 'package:budgetmane/domain/time/model/time_range.dart';
import 'package:budgetmane/domain/time/rules/calendar_boundaries.dart';
import 'package:budgetmane/state/budget/budget_views_provider.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fixed_clock.dart';

// NFR13: deriving every budget view from 10,000 transactions, 10 budgets
// (5 with carry on) and 3 years of history, periodStartDay 1, takes under
// 50 ms (median of 5 runs after one warm-up run).

const _budgetCount = 10;
const _transactionCount = 10000;
const _runs = 5;
const _budgetMs = 50;

void main() {
  test('budget views from 10k transactions derive in under 50 ms', () {
    final now = localMs(ist, 2026, 10, 18, 14, 35);
    final clock = FixedClock(now, offsetAt: fixedZone(ist));
    final start = localMs(ist, 2023, 10, 1);
    final span = now - start;
    final random = Random(42);

    final budgets = [
      for (var i = 0; i < _budgetCount; i++)
        Budget(
          id: 'budget-$i',
          categoryId: 'category-$i',
          currency: 'INR',
          carryPenalty: i.isEven,
          startedAt: start,
        ),
    ];
    // A limit of ₹10,000 that rarely runs out, so most periods survive and
    // every streak walks the whole history (the worst case).
    final limits = [
      for (final b in budgets)
        BudgetLimit(
          budgetId: b.id,
          limit: Money(1_000_000, 'INR'),
          effectiveFrom: start,
          budgetCurrency: 'INR',
        ),
      for (final b in budgets)
        BudgetLimit(
          budgetId: b.id,
          limit: Money(1_200_000, 'INR'),
          effectiveFrom: start + span ~/ 2,
          budgetCurrency: 'INR',
        ),
    ]..sort((a, b) => a.effectiveFrom.compareTo(b.effectiveFrom));
    final transactions = [
      for (var i = 0; i < _transactionCount; i++)
        _transaction(i, start + (random.nextDouble() * span).floor(), random),
    ];
    // One overspent month in one carry budget, so carry is non-zero.
    final debtAt = localMs(ist, 2026, 6, 10);
    transactions.add(
      _transaction(_transactionCount, debtAt, random, minor: 2_500_000),
    );
    final resets = <BudgetReset>[];

    GameSnapshot snapshot() {
      final periods = <String, TimeRange>{
        for (final b in budgets) b.id: periodContaining(now, 1, clock),
      };
      return GameSnapshot(
        transactions: transactions,
        budgets: budgets,
        limits: limits,
        resets: resets,
        periods: periods,
        settings: AppSettings(),
        nowUtcMs: now,
        clock: clock,
      );
    }

    int run() {
      final s = snapshot();
      final watch = Stopwatch()..start();
      final views = deriveBudgetViews(s);
      final overall = deriveOverallHealth(s);
      watch.stop();
      expect(views, hasLength(_budgetCount));
      expect(overall, isNotNull);
      expect(views.any((v) => v.periodStreak > 12), isTrue);
      return watch.elapsedMicroseconds;
    }

    // Carry is really exercised: June's overspend in budget-0 (carry on)
    // shrinks July's bar below its ₹12,000 limit.
    final july = periodContaining(localMs(ist, 2026, 7, 10), 1, clock);
    final julyMax = maxHp(
      budgets[0],
      july,
      limits: limits,
      resets: resets,
      ledger: transactions,
      periodStartDay: 1,
      clock: clock,
    );
    expect(julyMax, lessThan(Money(1_200_000, 'INR')));

    run(); // Warm-up.
    final times = [for (var i = 0; i < _runs; i++) run()]..sort();
    final medianMs = times[_runs ~/ 2] / 1000;
    // ignore: avoid_print
    print(
      'budget views median ${medianMs.toStringAsFixed(2)} ms; runs $times µs',
    );
    expect(medianMs, lessThan(_budgetMs));
  });
}

Transaction _transaction(int i, int occurredAt, Random random, {int? minor}) =>
    Transaction(
      id: 'tx-$i',
      direction: i % 9 == 0
          ? TransactionDirection.credit
          : TransactionDirection.debit,
      amount: Money(minor ?? 1000 + random.nextInt(20_000), 'INR'),
      merchant: 'Shop $i',
      categoryId: 'category-${i % _budgetCount}',
      occurredAt: occurredAt,
      createdAt: occurredAt,
      origin: TransactionOrigin.manual,
      status: TransactionStatus.manual,
    );
