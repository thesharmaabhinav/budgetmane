import 'dart:collection';

import 'package:budgetmane/domain/budget/model/budget.dart';
import 'package:budgetmane/domain/budget/model/budget_limit.dart';
import 'package:budgetmane/domain/budget/model/budget_reset.dart';
import 'package:budgetmane/domain/budget/rules/budget_period.dart';
import 'package:budgetmane/domain/budget/rules/hp.dart';
import 'package:budgetmane/domain/budget/rules/max_hp.dart';
import 'package:budgetmane/domain/budget/rules/net_spend.dart';
import 'package:budgetmane/domain/errors/model/money_overflow_error.dart';
import 'package:budgetmane/domain/ledger/model/transaction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_direction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_origin.dart';
import 'package:budgetmane/domain/ledger/model/transaction_status.dart';
import 'package:budgetmane/domain/money/model/money.dart';
import 'package:budgetmane/domain/time/model/time_range.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fixed_clock.dart';

/// A ledger that counts how many times it is iterated (one per [netSpend]).
class _CountingLedger extends IterableBase<Transaction> {
  _CountingLedger(this._rows);

  final List<Transaction> _rows;
  int iterations = 0;

  @override
  Iterator<Transaction> get iterator {
    iterations++;
    return _rows.iterator;
  }
}

void main() {
  int istMs(int y, int m, int d, [int h = 0, int min = 0]) =>
      localMs(ist, y, m, d, h, min);
  Money inr(int amount) => Money(amount, 'INR');

  final clock = FixedClock(istMs(2026, 5, 20), offsetAt: fixedZone(ist));

  Budget food({bool carry = true, int? startedAt}) => Budget(
    id: 'b',
    categoryId: 'food',
    currency: 'INR',
    carryPenalty: carry,
    startedAt: startedAt ?? istMs(2026, 3, 10),
  );

  List<BudgetLimit> limitsFrom(int effectiveFrom) => [
    BudgetLimit(
      budgetId: 'b',
      limit: inr(8000),
      effectiveFrom: effectiveFrom,
      budgetCurrency: 'INR',
    ),
  ];
  final limits = limitsFrom(istMs(2026, 3, 10));

  Transaction debit(String id, int amount, int at) => Transaction(
    id: id,
    direction: TransactionDirection.debit,
    amount: inr(amount),
    merchant: 'Shop',
    categoryId: 'food',
    occurredAt: at,
    createdAt: at,
    origin: TransactionOrigin.manual,
    status: TransactionStatus.manual,
  );

  final march = TimeRange(istMs(2026, 3, 10), istMs(2026, 4, 1));
  final april = TimeRange(istMs(2026, 4, 1), istMs(2026, 5, 1));
  final may = TimeRange(istMs(2026, 5, 1), istMs(2026, 6, 1));

  Money maxHpOf(
    Budget budget,
    TimeRange period,
    Iterable<Transaction> ledger, {
    List<BudgetReset> resets = const [],
    List<BudgetLimit>? limitList,
    MaxHpMemo? memo,
  }) => maxHp(
    budget,
    period,
    limits: limitList ?? limits,
    resets: resets,
    ledger: ledger,
    periodStartDay: 1,
    clock: clock,
    memo: memo,
  );

  Money carriedOf(
    Budget budget,
    TimeRange period,
    Iterable<Transaction> ledger, {
    List<BudgetReset> resets = const [],
    List<BudgetLimit>? limitList,
    MaxHpMemo? memo,
  }) => carriedPenalty(
    budget,
    period,
    limits: limitList ?? limits,
    resets: resets,
    ledger: ledger,
    periodStartDay: 1,
    clock: clock,
    memo: memo,
  );

  test('carry off: April max HP is the limit despite March debt', () {
    final ledger = [debit('m', 9000, istMs(2026, 3, 15))];
    expect(maxHpOf(food(carry: false), april, ledger), inr(8000));
    expect(carriedOf(food(carry: false), april, ledger), inr(0));
  });

  test('debt is carried out of a partial first period', () {
    final ledger = [debit('m', 9000, istMs(2026, 3, 15))];
    final budget = food();
    expect(maxHpOf(budget, march, ledger), inr(8000));
    expect(carriedOf(budget, march, ledger), inr(0));
    expect(
      hp(maxHpOf(budget, march, ledger), netSpend(budget, march, ledger)),
      inr(-1000),
    );
    expect(carriedOf(budget, april, ledger), inr(1000));
    expect(maxHpOf(budget, april, ledger), inr(7000));
  });

  test('carry chains over three periods', () {
    final ledger = [
      debit('m', 9000, istMs(2026, 3, 15)),
      debit('a', 7500, istMs(2026, 4, 15)),
    ];
    final budget = food();
    final aprilMax = maxHpOf(budget, april, ledger);
    expect(hp(aprilMax, netSpend(budget, april, ledger)), inr(-500));
    expect(carriedOf(budget, may, ledger), inr(500));
    expect(maxHpOf(budget, may, ledger), inr(7500));
  });

  test('a surplus never adds HP', () {
    final ledger = [debit('m', 3000, istMs(2026, 3, 15))];
    expect(carriedOf(food(), april, ledger), inr(0));
    expect(maxHpOf(food(), april, ledger), inr(8000));
  });

  test('debt larger than the limit floors max HP at 0', () {
    final ledger = [
      debit('m', 20000, istMs(2026, 3, 15)),
      debit('a', 500, istMs(2026, 4, 15)),
    ];
    final budget = food();
    expect(carriedOf(budget, april, ledger), inr(12000));
    final aprilMax = maxHpOf(budget, april, ledger);
    expect(aprilMax, inr(0));
    expect(hp(aprilMax, netSpend(budget, april, ledger)), inr(-500));
  });

  test('a reset between periods clears the carry', () {
    final ledger = [debit('m', 9000, istMs(2026, 3, 15))];
    final resets = [BudgetReset(budgetId: 'b', at: istMs(2026, 4, 1))];
    final budget = food();
    expect(
      budgetPeriodAt(
        budget,
        resets,
        istMs(2026, 4, 15),
        periodStartDay: 1,
        clock: clock,
      ),
      april,
    );
    expect(carriedOf(budget, april, ledger, resets: resets), inr(0));
    expect(maxHpOf(budget, april, ledger, resets: resets), inr(8000));
  });

  test('a reset mid-period stops the chain but its own debt carries on', () {
    final ledger = [
      debit('m', 9000, istMs(2026, 3, 15)),
      debit('a', 9000, istMs(2026, 4, 15)),
    ];
    final resets = [BudgetReset(budgetId: 'b', at: istMs(2026, 4, 12))];
    final budget = food();
    final beforeReset = TimeRange(istMs(2026, 4, 1), istMs(2026, 4, 12));
    final afterReset = TimeRange(istMs(2026, 4, 12), istMs(2026, 5, 1));
    expect(
      budgetPeriodAt(
        budget,
        resets,
        istMs(2026, 4, 15),
        periodStartDay: 1,
        clock: clock,
      ),
      afterReset,
    );

    expect(carriedOf(budget, beforeReset, ledger, resets: resets), inr(1000));
    expect(maxHpOf(budget, beforeReset, ledger, resets: resets), inr(7000));
    expect(carriedOf(budget, afterReset, ledger, resets: resets), inr(0));
    expect(maxHpOf(budget, afterReset, ledger, resets: resets), inr(8000));
    expect(carriedOf(budget, may, ledger, resets: resets), inr(1000));
    expect(maxHpOf(budget, may, ledger, resets: resets), inr(7000));
  });

  test('a ledger correction applies live to past periods', () {
    final ledger = [debit('m', 9000, istMs(2026, 3, 15))];
    expect(carriedOf(food(), april, ledger), inr(1000));
    ledger.removeWhere((t) => t.id == 'm');
    expect(carriedOf(food(), april, ledger), inr(0));
    expect(maxHpOf(food(), april, ledger), inr(8000));
  });

  test('toggling carry applies live to the same ledger', () {
    final ledger = [debit('m', 9000, istMs(2026, 3, 15))];
    expect(maxHpOf(food(), april, ledger), inr(7000));
    expect(maxHpOf(food(carry: false), april, ledger), inr(8000));
  });

  test('a memo computes each period once and holds one entry per period', () {
    final ledger = _CountingLedger([
      debit('m', 9000, istMs(2026, 3, 15)),
      debit('a', 7500, istMs(2026, 4, 15)),
    ]);
    final memo = <(String, int), Money>{};
    final first = maxHpOf(food(), may, ledger, memo: memo);
    final afterFirst = ledger.iterations;
    final second = maxHpOf(food(), may, ledger, memo: memo);

    expect(first, inr(7500));
    expect(second, first);
    // One pass over the ledger (March's and April's net spends together) on
    // the first call; none after.
    expect(afterFirst, 1);
    expect(ledger.iterations, 1);
    expect(memo, {
      ('b', march.startUtcMs): inr(8000),
      ('b', april.startUtcMs): inr(7000),
      ('b', may.startUtcMs): inr(7500),
    });

    // A later period reuses the memo instead of walking back to March.
    final june = TimeRange(istMs(2026, 6, 1), istMs(2026, 7, 1));
    expect(maxHpOf(food(), june, ledger, memo: memo), inr(8000));
    expect(ledger.iterations, 2);
    expect(memo.length, 4);

    // carriedPenalty shares the memo.
    expect(carriedOf(food(), may, ledger, memo: memo), inr(500));
    expect(memo.length, 4);
  });

  test('without a memo the result is the same', () {
    final ledger = [
      debit('m', 9000, istMs(2026, 3, 15)),
      debit('a', 7500, istMs(2026, 4, 15)),
    ];
    expect(maxHpOf(food(), may, ledger), inr(7500));
  });

  test('each period on the chain uses its own limit version', () {
    final versioned = [
      ...limits,
      BudgetLimit(
        budgetId: 'b',
        limit: inr(5000),
        effectiveFrom: istMs(2026, 4, 1),
        budgetCurrency: 'INR',
      ),
    ];
    final ledger = [
      debit('m', 9000, istMs(2026, 3, 15)),
      debit('a', 4600, istMs(2026, 4, 15)),
    ];
    expect(maxHpOf(food(), april, ledger, limitList: versioned), inr(4000));
    expect(carriedOf(food(), may, ledger, limitList: versioned), inr(600));
    expect(maxHpOf(food(), may, ledger, limitList: versioned), inr(4400));
  });

  test("another budget's reset does not stop the chain", () {
    final ledger = [debit('m', 9000, istMs(2026, 3, 15))];
    final resets = [BudgetReset(budgetId: 'other', at: istMs(2026, 4, 1))];
    expect(carriedOf(food(), april, ledger, resets: resets), inr(1000));
    expect(maxHpOf(food(), april, ledger, resets: resets), inr(7000));
  });

  test('a period with no limit is a programming error', () {
    expect(
      () => maxHpOf(food(), april, const [], limitList: const []),
      throwsStateError,
    );
  });

  test('a 60-period carry chain folds iteratively', () {
    final startedAt = istMs(2021, 1, 1);
    final budget = food(startedAt: startedAt);
    final ledger = [
      for (var i = 0; i < 60; i++)
        debit('t$i', 8100, istMs(2021 + i ~/ 12, i % 12 + 1, 15)),
    ];
    final last = TimeRange(istMs(2025, 12, 1), istMs(2026, 1, 1));
    final longClock = FixedClock(istMs(2025, 12, 20), offsetAt: fixedZone(ist));
    Money compute({MaxHpMemo? memo}) => maxHp(
      budget,
      last,
      limits: limitsFrom(startedAt),
      resets: const [],
      ledger: ledger,
      periodStartDay: 1,
      clock: longClock,
      memo: memo,
    );

    // Each period overspends by 100 and inherits the previous debt, so
    // maxHp(Pₖ) = 8000 − 100·(k − 1); for k = 60 that is 2100.
    expect(compute(), inr(2100));
    final memo = <(String, int), Money>{};
    expect(compute(memo: memo), inr(2100));
    expect(memo.length, 60);
  });

  group('the one-pass net spend matches netSpend over March', () {
    Transaction row(
      String id,
      int amount,
      int at, {
      TransactionDirection direction = TransactionDirection.debit,
      String categoryId = 'food',
      String currency = 'INR',
      Money? converted,
    }) => Transaction(
      id: id,
      direction: direction,
      amount: Money(amount, currency),
      converted: converted,
      merchant: 'Shop',
      categoryId: categoryId,
      occurredAt: at,
      createdAt: at,
      origin: TransactionOrigin.manual,
      status: TransactionStatus.manual,
    );

    /// April's max HP from March's [netSpend], per AD-7.
    Money expectedAprilMax(List<Transaction> ledger) {
      final debt = netSpend(food(), march, ledger) - inr(8000);
      final carried = debt < inr(0) ? inr(0) : debt;
      final shrunk = inr(8000) - carried;
      return shrunk < inr(0) ? inr(0) : shrunk;
    }

    void expectMatches(List<Transaction> ledger, Money aprilMax) {
      expect(expectedAprilMax(ledger), aprilMax, reason: 'fixture');
      expect(maxHpOf(food(), april, ledger), aprilMax);
      expect(carriedOf(food(), april, ledger), inr(8000) - aprilMax);
    }

    test('a credit in March subtracts', () {
      expectMatches([
        row('m', 9500, istMs(2026, 3, 15)),
        row(
          'r',
          600,
          istMs(2026, 3, 20),
          direction: TransactionDirection.credit,
        ),
      ], inr(7100));
    });

    test('a row of another category is ignored', () {
      expectMatches([
        row('m', 9000, istMs(2026, 3, 15)),
        row('t', 5000, istMs(2026, 3, 16), categoryId: 'travel'),
      ], inr(7000));
    });

    test('a USD row counts by its INR converted amount', () {
      expectMatches([
        row('m', 8000, istMs(2026, 3, 15)),
        row(
          'usd',
          1200,
          istMs(2026, 3, 18),
          currency: 'USD',
          converted: inr(1500),
        ),
      ], inr(6500));
    });

    test('a debit at exactly Apr 1 00:00 belongs to April', () {
      expectMatches([
        row('m', 8500, istMs(2026, 3, 15)),
        row('edge', 4000, istMs(2026, 4, 1)),
      ], inr(7500));
    });
  });

  test('an overflowing March net spend makes April max HP throw', () {
    final ledger = [
      debit('big-1', 0x7FFFFFFFFFFFFFF0, istMs(2026, 3, 15)),
      debit('big-2', 0x7FFFFFFFFFFFFFF0, istMs(2026, 3, 16)),
    ];
    expect(
      () => maxHpOf(food(), april, ledger),
      throwsA(isA<MoneyOverflowError>()),
    );
  });
}
