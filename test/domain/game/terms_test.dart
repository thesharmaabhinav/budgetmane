import 'package:budgetmane/domain/budget/model/budget.dart';
import 'package:budgetmane/domain/budget/model/budget_limit.dart';
import 'package:budgetmane/domain/budget/model/budget_reset.dart';
import 'package:budgetmane/domain/budget/rules/budget_period.dart';
import 'package:budgetmane/domain/budget/rules/hp.dart';
import 'package:budgetmane/domain/budget/rules/max_hp.dart';
import 'package:budgetmane/domain/budget/rules/net_spend.dart';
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

  Transaction tx(
    String id,
    TransactionDirection direction,
    int amount,
    int occurredAt, {
    int? createdAt,
    int? capturedAt,
    TransactionOrigin origin = TransactionOrigin.manual,
  }) => Transaction(
    id: id,
    direction: direction,
    amount: inr(amount),
    merchant: 'Shop',
    categoryId: 'food',
    occurredAt: occurredAt,
    createdAt: createdAt ?? occurredAt,
    capturedAt: capturedAt,
    origin: origin,
    status: origin == TransactionOrigin.manual
        ? TransactionStatus.manual
        : TransactionStatus.auto,
  );
  Transaction debit(String id, int amount, int at, {int? createdAt}) =>
      tx(id, TransactionDirection.debit, amount, at, createdAt: createdAt);
  Transaction smsDebit(
    String id,
    int amount,
    int at, {
    required int createdAt,
    required int capturedAt,
  }) => tx(
    id,
    TransactionDirection.debit,
    amount,
    at,
    createdAt: createdAt,
    capturedAt: capturedAt,
    origin: TransactionOrigin.sms,
  );
  Transaction credit(String id, int amount, int at, {int? createdAt}) =>
      tx(id, TransactionDirection.credit, amount, at, createdAt: createdAt);

  final march = TimeRange(istMs(2026, 3, 1), istMs(2026, 4, 1));
  final april = TimeRange(istMs(2026, 4, 1), istMs(2026, 5, 1));

  TimeRange periodAt(
    Budget budget,
    int utcMs, {
    List<BudgetReset> resets = const [],
  }) => budgetPeriodAt(budget, resets, utcMs, periodStartDay: 1, clock: clock)!;

  bool survived(
    TimeRange period,
    Iterable<Transaction> ledger, {
    required int now,
    Budget? budget,
    List<BudgetReset> resets = const [],
    List<BudgetLimit>? limitList,
  }) => isSurvived(
    budget ?? food(),
    period,
    limits: limitList ?? limits,
    resets: resets,
    ledger: ledger,
    periodStartDay: 1,
    clock: clock,
    nowUtcMs: now,
  );

  Money survivalOf(
    TimeRange period,
    Iterable<Transaction> ledger, {
    Budget? budget,
    List<BudgetReset> resets = const [],
    List<BudgetLimit>? limitList,
  }) => survivalHp(
    budget ?? food(),
    period,
    limits: limitList ?? limits,
    resets: resets,
    ledger: ledger,
    periodStartDay: 1,
    clock: clock,
  );

  int streakOf(
    Iterable<Transaction> ledger, {
    required int now,
    Budget? budget,
    List<BudgetReset> resets = const [],
  }) => periodStreak(
    budget ?? food(),
    limits: limits,
    resets: resets,
    ledger: ledger,
    periodStartDay: 1,
    clock: clock,
    nowUtcMs: now,
  );

  group('gameTime', () {
    test('is capturedAt when set', () {
      final t = smsDebit(
        's',
        100,
        istMs(2026, 3, 20),
        createdAt: istMs(2026, 4, 10),
        capturedAt: istMs(2026, 3, 31),
      );
      expect(gameTime(t), istMs(2026, 3, 31));
    });

    test('is createdAt when capturedAt is null, never occurredAt', () {
      final t = debit(
        'm',
        100,
        istMs(2026, 3, 1),
        createdAt: istMs(2026, 3, 5),
      );
      expect(t.capturedAt, isNull);
      expect(gameTime(t), istMs(2026, 3, 5));
    });
  });

  group('grace', () {
    test('graceEnd is local 00:00 three dates after the period end', () {
      expect(graceEnd(march, clock), istMs(2026, 4, 4));
      expect(isFinal(march, istMs(2026, 4, 3, 23, 59), clock), isFalse);
      expect(isFinal(march, istMs(2026, 4, 4), clock), isTrue);
    });

    test('graceEnd across DST is local 00:00 in the new offset', () {
      const after = Duration(hours: 6, minutes: 30);
      final dstClock = FixedClock(
        istMs(2026, 4, 10),
        offsetAt: steppedZone(
          transition: DateTime.utc(2026, 4, 1, 20, 30), // Apr 2 02:00 IST
          before: ist,
          after: after,
        ),
      );
      final period = TimeRange(istMs(2026, 3, 1), istMs(2026, 4, 1));
      final end = graceEnd(period, dstClock);
      expect(end, localMs(after, 2026, 4, 4));
      expect(end, isNot(istMs(2026, 4, 4)));
    });
  });

  group('isSurvived', () {
    final spend7000 = [debit('m', 7000, istMs(2026, 3, 15))];

    test('a final, whole, under-budget period is survived', () {
      expect(survived(march, spend7000, now: istMs(2026, 4, 10)), isTrue);
    });

    test('a period still in grace is not survived yet', () {
      expect(survived(march, spend7000, now: istMs(2026, 4, 2)), isFalse);
    });

    test('a debit created on grace day 2 counts, so March is never '
        'survived', () {
      final ledger = [
        ...spend7000,
        debit('late', 2000, istMs(2026, 3, 31), createdAt: istMs(2026, 4, 2)),
      ];
      expect(survivalOf(march, ledger), inr(-1000));
      expect(survived(march, ledger, now: istMs(2026, 4, 3)), isFalse);
      expect(survived(march, ledger, now: istMs(2026, 4, 10)), isFalse);
    });

    test('a back-dated credit created after grace changes HP but not '
        'survival', () {
      final ledger = [
        debit('m', 9000, istMs(2026, 3, 15)),
        credit('c', 2000, istMs(2026, 3, 20), createdAt: istMs(2026, 4, 10)),
      ];
      final budget = food();
      final liveHp = hp(
        maxHp(
          budget,
          march,
          limits: limits,
          resets: const [],
          ledger: ledger,
          periodStartDay: 1,
          clock: clock,
        ),
        netSpend(budget, march, ledger),
      );
      expect(liveHp, inr(1000));
      expect(survivalOf(march, ledger), inr(-1000));
      expect(survived(march, ledger, now: istMs(2026, 4, 15)), isFalse);
    });

    test('a back-dated debit created after grace changes HP but not '
        'survival', () {
      final before = [debit('m', 7000, istMs(2026, 3, 15))];
      final ledger = [
        ...before,
        debit('late', 2000, istMs(2026, 3, 20), createdAt: istMs(2026, 4, 10)),
      ];
      final budget = food();
      Money liveHp(List<Transaction> l) => hp(
        maxHp(
          budget,
          march,
          limits: limits,
          resets: const [],
          ledger: l,
          periodStartDay: 1,
          clock: clock,
        ),
        netSpend(budget, march, l),
      );
      expect(liveHp(before), inr(1000));
      expect(liveHp(ledger), inr(-1000));
      expect(survivalOf(march, ledger), inr(1000));
      expect(survived(march, ledger, now: istMs(2026, 4, 15)), isTrue);
    });

    test('an SMS captured in March but imported after grace still counts, '
        'so March is not survived', () {
      final ledger = [
        ...spend7000,
        smsDebit(
          'sms',
          2000,
          istMs(2026, 3, 31),
          createdAt: istMs(2026, 4, 10),
          capturedAt: istMs(2026, 3, 31),
        ),
      ];
      expect(graceEnd(march, clock), istMs(2026, 4, 4));
      expect(survivalOf(march, ledger), inr(-1000));
      expect(survived(march, ledger, now: istMs(2026, 4, 15)), isFalse);
    });

    test('a correction to a row created before grace still applies', () {
      final ledger = [
        debit('m', 9000, istMs(2026, 3, 5), createdAt: istMs(2026, 3, 5)),
      ];
      expect(survived(march, ledger, now: istMs(2026, 4, 10)), isFalse);
      ledger.removeWhere((t) => t.id == 'm');
      expect(survived(march, ledger, now: istMs(2026, 4, 10)), isTrue);
    });

    test('a partial first period is not survived', () {
      final budget = food(startedAt: istMs(2026, 3, 10));
      final partial = periodAt(budget, istMs(2026, 3, 15));
      expect(partial, TimeRange(istMs(2026, 3, 10), istMs(2026, 4, 1)));
      expect(
        startedOnBoundary(
          budget,
          const [],
          partial,
          periodStartDay: 1,
          clock: clock,
        ),
        isFalse,
      );
      expect(
        survived(
          partial,
          const [],
          budget: budget,
          limitList: [limit(8000, istMs(2026, 3, 10))],
          now: istMs(2026, 4, 10),
        ),
        isFalse,
      );
    });

    test('startedAt exactly on the boundary counts as the boundary', () {
      final budget = food(startedAt: istMs(2026, 3, 1));
      expect(periodAt(budget, istMs(2026, 3, 15)), march);
      expect(
        startedOnBoundary(
          budget,
          const [],
          march,
          periodStartDay: 1,
          clock: clock,
        ),
        isTrue,
      );
    });

    test('a reset at a boundary instant ends one period and starts the '
        'next as a reset', () {
      final resets = [BudgetReset(budgetId: 'b', at: istMs(2026, 4, 1))];
      final budget = food();
      expect(periodAt(budget, istMs(2026, 3, 15), resets: resets), march);
      expect(periodAt(budget, istMs(2026, 4, 15), resets: resets), april);
      expect(
        endedOnBoundary(budget, resets, march, periodStartDay: 1, clock: clock),
        isFalse,
      );
      expect(
        startedOnBoundary(
          budget,
          resets,
          april,
          periodStartDay: 1,
          clock: clock,
        ),
        isFalse,
      );
      final now = istMs(2026, 5, 10);
      expect(survived(march, const [], resets: resets, now: now), isFalse);
      expect(survived(april, const [], resets: resets, now: now), isFalse);
    });

    test('a reset mid-period: the part before it is not survived and '
        'breaks the streak', () {
      final resets = [BudgetReset(budgetId: 'b', at: istMs(2026, 4, 12))];
      final budget = food();
      final beforeReset = periodAt(budget, istMs(2026, 4, 5), resets: resets);
      expect(beforeReset, TimeRange(istMs(2026, 4, 1), istMs(2026, 4, 12)));
      final now = istMs(2026, 4, 20);
      final ledger = [debit('m', 7000, istMs(2026, 3, 15))];
      expect(survived(beforeReset, ledger, resets: resets, now: now), isFalse);
      expect(streakOf(ledger, now: now), 1);
      expect(streakOf(ledger, resets: resets, now: now), 0);
    });

    test('endedAt on a boundary ends the period, so it is not survived', () {
      final budget = food(endedAt: istMs(2026, 5, 1));
      expect(periodAt(budget, istMs(2026, 4, 15)), april);
      expect(
        endedOnBoundary(
          budget,
          const [],
          april,
          periodStartDay: 1,
          clock: clock,
        ),
        isFalse,
      );
      final ledger = [debit('a', 1000, istMs(2026, 4, 15))];
      expect(
        survived(april, ledger, budget: budget, now: istMs(2026, 5, 10)),
        isFalse,
      );
    });

    test('a late limit raise does not help: the limit at start applies', () {
      final versioned = [
        limit(5000, istMs(2026, 3, 1)),
        limit(9000, istMs(2026, 3, 28)),
      ];
      expect(survivalOf(march, spend7000, limitList: versioned), inr(-2000));
      expect(
        survived(
          march,
          spend7000,
          limitList: versioned,
          now: istMs(2026, 4, 10),
        ),
        isFalse,
      );
    });

    test('carried debt shrinks the survival limit', () {
      final budget = food(carry: true, startedAt: istMs(2026, 2, 1));
      final carryLimits = [limit(8000, istMs(2026, 2, 1))];
      final ledger = [
        debit('f', 8500, istMs(2026, 2, 15)),
        debit('m', 7600, istMs(2026, 3, 15)),
      ];
      expect(periodAt(budget, istMs(2026, 3, 15)), march);
      expect(
        survivalOf(march, ledger, budget: budget, limitList: carryLimits),
        inr(-100),
      );
      expect(
        survived(
          march,
          ledger,
          budget: budget,
          limitList: carryLimits,
          now: istMs(2026, 4, 10),
        ),
        isFalse,
      );
    });
  });

  group('survival edges', () {
    final now = istMs(2026, 4, 10);

    test('carry is computed over the survival ledger only', () {
      final budget = food(carry: true, startedAt: istMs(2026, 2, 1));
      final carryLimits = [limit(8000, istMs(2026, 2, 1))];
      final ledger = [
        debit('f', 8500, istMs(2026, 2, 15), createdAt: istMs(2026, 4, 10)),
        debit('m', 7600, istMs(2026, 3, 15)),
      ];
      expect(
        survivalOf(march, ledger, budget: budget, limitList: carryLimits),
        inr(400),
      );
      expect(
        survived(
          march,
          ledger,
          budget: budget,
          limitList: carryLimits,
          now: now,
        ),
        isTrue,
      );
    });

    test('a limit cut mid-period applies: the lower resolved limit wins', () {
      final versioned = [
        limit(8000, istMs(2026, 3, 1)),
        limit(6000, istMs(2026, 3, 20)),
      ];
      final ledger = [debit('m', 7000, istMs(2026, 3, 15))];
      expect(survivalOf(march, ledger, limitList: versioned), inr(-1000));
      expect(survived(march, ledger, limitList: versioned, now: now), isFalse);
    });

    test('carried debt larger than the limit floors it at 0', () {
      final budget = food(carry: true, startedAt: istMs(2026, 2, 1));
      final carryLimits = [limit(8000, istMs(2026, 2, 1))];
      final ledger = [
        debit('f', 17000, istMs(2026, 2, 15)),
        debit('m', 100, istMs(2026, 3, 15)),
      ];
      expect(
        survivalOf(march, ledger, budget: budget, limitList: carryLimits),
        inr(-100),
      );
    });

    test('spending exactly the limit is survived', () {
      final ledger = [debit('m', 8000, istMs(2026, 3, 15))];
      expect(survivalOf(march, ledger), inr(0));
      expect(survived(march, ledger, now: now), isTrue);
    });

    test('a row created exactly at graceEnd is excluded', () {
      final ledger = [
        debit('m', 7000, istMs(2026, 3, 15)),
        debit(
          'late',
          2000,
          istMs(2026, 3, 31),
          createdAt: graceEnd(march, clock),
        ),
      ];
      expect(graceEnd(march, clock), istMs(2026, 4, 4));
      expect(survivalOf(march, ledger), inr(1000));
      expect(survived(march, ledger, now: now), isTrue);
    });

    test('a row captured exactly at graceEnd is excluded', () {
      final ledger = [
        debit('m', 7000, istMs(2026, 3, 15)),
        smsDebit(
          'late',
          2000,
          istMs(2026, 3, 31),
          createdAt: istMs(2026, 4, 10),
          capturedAt: graceEnd(march, clock),
        ),
      ];
      expect(survivalOf(march, ledger), inr(1000));
      expect(survived(march, ledger, now: now), isTrue);
    });

    test('a row captured just before graceEnd is included', () {
      final ledger = [
        debit('m', 7000, istMs(2026, 3, 15)),
        smsDebit(
          'late',
          2000,
          istMs(2026, 3, 31),
          createdAt: istMs(2026, 4, 10),
          capturedAt: graceEnd(march, clock) - 1,
        ),
      ];
      expect(survivalOf(march, ledger), inr(-1000));
      expect(survived(march, ledger, now: now), isFalse);
    });

    test("another budget's reset at a boundary is ignored", () {
      final resets = [BudgetReset(budgetId: 'other', at: istMs(2026, 4, 1))];
      final budget = food();
      expect(
        endedOnBoundary(budget, resets, march, periodStartDay: 1, clock: clock),
        isTrue,
      );
      expect(
        startedOnBoundary(
          budget,
          resets,
          april,
          periodStartDay: 1,
          clock: clock,
        ),
        isTrue,
      );
      final ledger = [debit('m', 7000, istMs(2026, 3, 15))];
      expect(survived(march, ledger, resets: resets, now: now), isTrue);
    });

    test('a status change to ignored on a pre-grace row still applies', () {
      final original = debit(
        'm',
        9000,
        istMs(2026, 3, 5),
        createdAt: istMs(2026, 3, 5),
      );
      final ledger = [original];
      expect(survived(march, ledger, now: now), isFalse);
      ledger[0] = Transaction(
        id: original.id,
        direction: original.direction,
        amount: original.amount,
        merchant: original.merchant,
        categoryId: original.categoryId,
        occurredAt: original.occurredAt,
        createdAt: original.createdAt,
        origin: original.origin,
        status: TransactionStatus.ignored,
      );
      expect(survived(march, ledger, now: now), isTrue);
    });
  });

  group('periodStreak', () {
    final ledger = [
      debit('mar', 7000, istMs(2026, 3, 15)),
      debit('apr', 7000, istMs(2026, 4, 15)),
      debit('may', 9000, istMs(2026, 5, 15)),
      debit('jun', 7000, istMs(2026, 6, 15)),
      debit('jul', 7000, istMs(2026, 7, 15)),
    ];

    test('counts survived periods back to the first non-survived one', () {
      expect(streakOf(ledger, now: istMs(2026, 8, 10)), 2);
    });

    test('skips a period still in grace', () {
      expect(streakOf(ledger, now: istMs(2026, 8, 2)), 1);
    });

    test('is 0 when no period is final yet', () {
      expect(streakOf(ledger, now: istMs(2026, 3, 20)), 0);
      expect(streakOf(ledger, now: istMs(2026, 4, 3)), 0);
    });

    test('stops at the start of the budget', () {
      expect(streakOf(ledger, now: istMs(2026, 5, 10)), 2);
    });

    test("an ended budget's last period is ended by endedAt", () {
      final ended = food(endedAt: istMs(2026, 5, 1));
      // April ends by endedAt, so it is not yet final, then breaks the count.
      expect(streakOf(ledger, budget: ended, now: istMs(2026, 5, 2)), 1);
      expect(streakOf(ledger, budget: ended, now: istMs(2026, 5, 10)), 0);
    });
  });
}
