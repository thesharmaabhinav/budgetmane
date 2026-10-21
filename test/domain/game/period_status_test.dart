import 'package:budgetmane/domain/budget/model/budget.dart';
import 'package:budgetmane/domain/budget/model/budget_limit.dart';
import 'package:budgetmane/domain/budget/model/budget_reset.dart';
import 'package:budgetmane/domain/budget/model/past_period.dart';
import 'package:budgetmane/domain/budget/model/period_status.dart';
import 'package:budgetmane/domain/budget/rules/max_hp.dart';
import 'package:budgetmane/domain/game/rules/period_status.dart';
import 'package:budgetmane/domain/game/rules/terms.dart';
import 'package:budgetmane/domain/ledger/model/transaction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_direction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_origin.dart';
import 'package:budgetmane/domain/ledger/model/transaction_status.dart';
import 'package:budgetmane/domain/money/model/money.dart';
import 'package:budgetmane/domain/time/model/time_range.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fixed_clock.dart';

void main() {
  int istMs(int y, int m, int d, [int h = 0, int min = 0]) =>
      localMs(ist, y, m, d, h, min);
  Money inr(int amount) => Money(amount, 'INR');

  final clock = FixedClock(istMs(2026, 5, 20), offsetAt: fixedZone(ist));
  final now = istMs(2026, 5, 20, 9);

  Budget food({bool carry = false, int? startedAt, int? endedAt}) => Budget(
    id: 'b',
    categoryId: 'food',
    currency: 'INR',
    carryPenalty: carry,
    startedAt: startedAt ?? istMs(2026, 3, 1),
    endedAt: endedAt,
  );

  BudgetLimit limit(int amount, int effectiveFrom) => BudgetLimit(
    budgetId: 'b',
    limit: inr(amount),
    effectiveFrom: effectiveFrom,
    budgetCurrency: 'INR',
  );
  final limits = [limit(8000, istMs(2026, 3, 1))];

  Transaction debit(
    String id,
    int amount,
    int at, {
    int? createdAt,
    int? capturedAt,
    TransactionOrigin origin = TransactionOrigin.manual,
  }) => Transaction(
    id: id,
    direction: TransactionDirection.debit,
    amount: inr(amount),
    merchant: 'Shop',
    categoryId: 'food',
    occurredAt: at,
    createdAt: createdAt ?? at,
    capturedAt: capturedAt,
    origin: origin,
    status: origin == TransactionOrigin.manual
        ? TransactionStatus.manual
        : TransactionStatus.auto,
  );

  final march = TimeRange(istMs(2026, 3, 1), istMs(2026, 4, 1));
  final april = TimeRange(istMs(2026, 4, 1), istMs(2026, 5, 1));

  PeriodStatus statusOf(
    TimeRange period,
    List<Transaction> ledger, {
    int? at,
    Budget? budget,
    List<BudgetReset> resets = const [],
    List<BudgetLimit>? limitList,
  }) => periodStatus(
    budget ?? food(),
    period,
    limits: limitList ?? limits,
    resets: resets,
    ledger: ledger,
    periodStartDay: 1,
    clock: clock,
    nowUtcMs: at ?? now,
  );

  List<PastPeriod> pastOf(
    List<Transaction> ledger, {
    int? at,
    Budget? budget,
    List<BudgetReset> resets = const [],
    MaxHpMemo? memo,
  }) => pastPeriods(
    budget ?? food(),
    limits: limits,
    resets: resets,
    ledger: ledger,
    periodStartDay: 1,
    clock: clock,
    nowUtcMs: at ?? now,
    memo: memo,
  );

  group('periodStatus', () {
    test('a closed period still in its grace window is inGrace', () {
      final ledger = [debit('a', 100, istMs(2026, 3, 10))];
      expect(
        statusOf(march, ledger, at: istMs(2026, 4, 3, 23, 59)),
        PeriodStatus.inGrace,
      );
      // Even an overspent one: grace is checked first.
      expect(
        statusOf(march, [
          debit('b', 9000, istMs(2026, 3, 10)),
        ], at: istMs(2026, 4, 2, 10)),
        PeriodStatus.inGrace,
      );
    });

    test('survival is pending until exactly graceEnd', () {
      final ledger = [debit('a', 7420, istMs(2026, 3, 10))];
      final end = graceEnd(march, clock);
      expect(statusOf(march, ledger, at: end - 1), PeriodStatus.inGrace);
      expect(statusOf(march, ledger, at: end), PeriodStatus.survived);
    });

    test('an SMS captured in March but imported after grace is judged on '
        'game time, so March is debt', () {
      final ledger = [
        debit('a', 7000, istMs(2026, 3, 15)),
        debit(
          'sms',
          2000,
          istMs(2026, 3, 31),
          createdAt: istMs(2026, 4, 10),
          capturedAt: istMs(2026, 3, 31),
          origin: TransactionOrigin.sms,
        ),
      ];
      expect(
        statusOf(march, ledger, at: istMs(2026, 4, 15)),
        PeriodStatus.debt,
      );
    });

    test('a full final period within its limit is survived', () {
      final ledger = [debit('a', 7420, istMs(2026, 3, 10))];
      expect(statusOf(march, ledger), PeriodStatus.survived);
      expect(
        statusOf(march, ledger, at: istMs(2026, 4, 4)),
        PeriodStatus.survived,
      );
    });

    test('an overspent final period is debt', () {
      final ledger = [debit('a', 9000, istMs(2026, 3, 10))];
      expect(statusOf(march, ledger), PeriodStatus.debt);
    });

    test('HP >= 0 but survival HP < 0 (limit raised mid-period) is debt', () {
      final raised = [
        limit(8000, istMs(2026, 3, 1)),
        limit(12000, istMs(2026, 3, 15)),
      ];
      final ledger = [debit('a', 10000, istMs(2026, 3, 20))];
      expect(statusOf(march, ledger, limitList: raised), PeriodStatus.debt);
    });

    test('a partial first period with HP >= 0 is partial', () {
      final budget = food(startedAt: istMs(2026, 3, 10));
      final first = TimeRange(istMs(2026, 3, 10), istMs(2026, 4, 1));
      final ledger = [debit('a', 1000, istMs(2026, 3, 12))];
      expect(statusOf(first, ledger, budget: budget), PeriodStatus.partial);
    });

    test('a partial first period that overspent is debt', () {
      final budget = food(startedAt: istMs(2026, 3, 10));
      final first = TimeRange(istMs(2026, 3, 10), istMs(2026, 4, 1));
      final ledger = [debit('a', 9000, istMs(2026, 3, 12))];
      expect(statusOf(first, ledger, budget: budget), PeriodStatus.debt);
    });

    test('both parts of a reset split with HP >= 0 are partial', () {
      final resets = [BudgetReset(budgetId: 'b', at: istMs(2026, 3, 20))];
      final before = TimeRange(istMs(2026, 3, 1), istMs(2026, 3, 20));
      final after = TimeRange(istMs(2026, 3, 20), istMs(2026, 4, 1));
      final ledger = [debit('a', 100, istMs(2026, 3, 5))];
      expect(statusOf(before, ledger, resets: resets), PeriodStatus.partial);
      expect(statusOf(after, ledger, resets: resets), PeriodStatus.partial);
    });
  });

  group('pastPeriods', () {
    test('lists closed periods newest first, without the current one', () {
      final ledger = [
        debit('a', 7420, istMs(2026, 3, 10)),
        debit('b', 9000, istMs(2026, 4, 10)),
        debit('c', 500, istMs(2026, 5, 10)),
      ];
      final past = pastOf(ledger);
      expect([for (final p in past) p.period], [april, march]);
      expect(past[0].limit, inr(8000));
      expect(past[0].netSpend, inr(9000));
      expect(past[0].hp, inr(-1000));
      expect(past[0].status, PeriodStatus.debt);
      expect(past[1].netSpend, inr(7420));
      expect(past[1].hp, inr(580));
      expect(past[1].status, PeriodStatus.survived);
    });

    test('hp includes carry, which never comes from a surplus', () {
      final budget = food(carry: true);
      final ledger = [
        debit('a', 9000, istMs(2026, 3, 10)),
        debit('b', 6500, istMs(2026, 4, 10)),
      ];
      final past = pastOf(ledger, budget: budget);
      expect([for (final p in past) p.period], [april, march]);
      // April: max HP 8000 - 1000 carried = 7000, so 7000 - 6500.
      expect(past[0].limit, inr(8000));
      expect(past[0].hp, inr(500));
      expect(past[0].status, PeriodStatus.survived);
      expect(past[1].hp, inr(-1000));
      expect(past[1].status, PeriodStatus.debt);
    });

    test('a reset splits a period into two partial rows', () {
      final resets = [BudgetReset(budgetId: 'b', at: istMs(2026, 4, 10))];
      final past = pastOf(const [], resets: resets);
      expect(
        [for (final p in past) p.period],
        [
          TimeRange(istMs(2026, 4, 10), istMs(2026, 5, 1)),
          TimeRange(istMs(2026, 4, 1), istMs(2026, 4, 10)),
          march,
        ],
      );
      expect(
        [for (final p in past) p.status],
        [PeriodStatus.partial, PeriodStatus.partial, PeriodStatus.survived],
      );
    });

    test('a period that just closed is inGrace', () {
      final past = pastOf(const [], at: istMs(2026, 5, 2, 10));
      expect(past.first.period, april);
      expect(past.first.status, PeriodStatus.inGrace);
      expect(past.last.status, PeriodStatus.survived);
    });

    test('is empty in the first period and before the budget starts', () {
      expect(pastOf(const [], at: istMs(2026, 3, 20)), isEmpty);
      expect(pastOf(const [], at: istMs(2026, 2, 20)), isEmpty);
    });

    test('an ended budget lists its final partial period and earlier ones', () {
      final ended = food(endedAt: istMs(2026, 5, 10));
      final past = pastOf(const [], budget: ended);
      expect(
        [for (final p in past) p.period],
        [TimeRange(istMs(2026, 5, 1), istMs(2026, 5, 10)), april, march],
      );
      // May 10's grace ends May 13; now is May 20.
      expect(
        [for (final p in past) p.status],
        [PeriodStatus.partial, PeriodStatus.survived, PeriodStatus.survived],
      );
    });

    test('an ended budget still in grace lists its final period inGrace', () {
      final ended = food(endedAt: istMs(2026, 5, 19));
      final past = pastOf(const [], budget: ended);
      expect(
        past.first.period,
        TimeRange(istMs(2026, 5, 1), istMs(2026, 5, 19)),
      );
      expect(past.first.status, PeriodStatus.inGrace);
    });

    test('a budget ended at startedAt has no past periods', () {
      final start = istMs(2026, 3, 1);
      expect(
        pastOf(
          const [],
          budget: food(startedAt: start, endedAt: start),
        ),
        isEmpty,
      );
    });

    test('a shared memo gives the same rows', () {
      final budget = food(carry: true);
      final ledger = [
        debit('a', 9000, istMs(2026, 3, 10)),
        debit('b', 9500, istMs(2026, 4, 10)),
      ];
      final memo = <(String, int), Money>{};
      final withMemo = pastOf(ledger, budget: budget, memo: memo);
      expect(withMemo, pastOf(ledger, budget: budget));
      expect(memo, isNotEmpty);
      expect(pastOf(ledger, budget: budget, memo: memo), withMemo);
    });

    test('a missing limit version throws StateError', () {
      expect(
        () => pastPeriods(
          food(),
          limits: const [],
          resets: const [],
          ledger: const [],
          periodStartDay: 1,
          clock: clock,
          nowUtcMs: now,
        ),
        throwsStateError,
      );
    });
  });
}
