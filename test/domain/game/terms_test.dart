import 'package:budgetmane/domain/budget/model/budget.dart';
import 'package:budgetmane/domain/budget/model/budget_limit.dart';
import 'package:budgetmane/domain/budget/model/budget_reset.dart';
import 'package:budgetmane/domain/budget/rules/budget_period.dart';
import 'package:budgetmane/domain/budget/rules/hp.dart';
import 'package:budgetmane/domain/budget/rules/max_hp.dart';
import 'package:budgetmane/domain/budget/rules/net_spend.dart';
import 'package:budgetmane/domain/game/model/game_snapshot.dart';
import 'package:budgetmane/domain/game/rules/terms.dart';
import 'package:budgetmane/domain/ledger/model/transaction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_direction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_origin.dart';
import 'package:budgetmane/domain/ledger/model/transaction_status.dart';
import 'package:budgetmane/domain/money/model/money.dart';
import 'package:budgetmane/domain/settings/model/app_settings.dart';
import 'package:budgetmane/domain/time/model/clock.dart';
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

  group('survivalHpRatio', () {
    double ratioOf(
      TimeRange period,
      Iterable<Transaction> ledger, {
      Budget? budget,
      List<BudgetLimit>? limitList,
    }) => survivalHpRatio(
      budget ?? food(),
      period,
      limits: limitList ?? limits,
      resets: const [],
      ledger: ledger,
      periodStartDay: 1,
      clock: clock,
    );

    test('is survival HP over survival max HP', () {
      final small = [limit(3000, istMs(2026, 3, 1))];
      expect(
        ratioOf(march, [
          debit('m', 2000, istMs(2026, 3, 15)),
        ], limitList: small),
        closeTo(1 / 3, 1e-12),
      );
      expect(ratioOf(march, [debit('m', 4000, istMs(2026, 3, 15))]), 0.5);
      expect(ratioOf(march, const []), 1.0);
    });

    test('is negative iff survival HP is below 0', () {
      final over = [debit('m', 10000, istMs(2026, 3, 15))];
      expect(survivalOf(march, over), inr(-2000));
      expect(ratioOf(march, over), -0.25);
      final exact = [debit('m', 8000, istMs(2026, 3, 15))];
      expect(ratioOf(march, exact), 0.0);
      final oneOver = [debit('m', 8001, istMs(2026, 3, 15))];
      expect(ratioOf(march, oneOver), lessThan(0));
    });

    test('with a survival max HP of 0 it is -1 or 0', () {
      final budget = food(carry: true, startedAt: istMs(2026, 2, 1));
      final carryLimits = [limit(8000, istMs(2026, 2, 1))];
      final debt = debit('f', 17000, istMs(2026, 2, 15));
      expect(
        ratioOf(march, [debt], budget: budget, limitList: carryLimits),
        0.0,
      );
      expect(
        ratioOf(
          march,
          [debt, debit('m', 100, istMs(2026, 3, 15))],
          budget: budget,
          limitList: carryLimits,
        ),
        -1.0,
      );
    });

    test('reads only the grace-cut ledger, carry included', () {
      // graceEnd(March) is Apr 4 00:00: rows created from then are ignored.
      final late = debit(
        'late',
        9000,
        istMs(2026, 3, 20),
        createdAt: istMs(2026, 4, 4),
      );
      expect(ratioOf(march, [late]), 1.0);
      final inGrace = debit(
        'grace',
        9000,
        istMs(2026, 3, 20),
        createdAt: istMs(2026, 4, 3, 23, 59),
      );
      expect(ratioOf(march, [inGrace]), -0.125);

      final budget = food(carry: true, startedAt: istMs(2026, 2, 1));
      final carryLimits = [limit(8000, istMs(2026, 2, 1))];
      final ledger = [
        debit('f', 8500, istMs(2026, 2, 15), createdAt: istMs(2026, 4, 10)),
        debit('m', 7600, istMs(2026, 3, 15)),
      ];
      expect(
        ratioOf(march, ledger, budget: budget, limitList: carryLimits),
        closeTo(400 / 8000, 1e-12),
      );
    });

    test('throws StateError when a limit version is missing', () {
      expect(
        () => ratioOf(march, const [], limitList: const []),
        throwsStateError,
      );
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

  // Story 4.1: the XP and award terms. Limit 3000 on `food`, carry off,
  // started on the Mar 1 boundary unless stated.
  final limits3000 = [limit(3000, istMs(2026, 3, 1))];

  Transaction row(
    String id, {
    required int createdAt,
    int? occurredAt,
    String categoryId = 'food',
    TransactionOrigin origin = TransactionOrigin.manual,
    TransactionStatus? status,
  }) => Transaction(
    id: id,
    direction: TransactionDirection.debit,
    amount: inr(100),
    merchant: 'Shop',
    categoryId: categoryId,
    occurredAt: occurredAt ?? createdAt,
    createdAt: createdAt,
    origin: origin,
    status:
        status ??
        (origin == TransactionOrigin.manual
            ? TransactionStatus.manual
            : TransactionStatus.auto),
  );

  bool eligible(
    Iterable<Transaction> ledger, {
    Budget? budget,
    List<BudgetReset> resets = const [],
  }) => isEligible(
    budget ?? food(),
    april,
    resets: resets,
    ledger: ledger,
    periodStartDay: 1,
    clock: clock,
  );

  bool underBudget(
    int day,
    Iterable<Transaction> ledger, {
    Budget? budget,
    List<BudgetReset> resets = const [],
    List<BudgetLimit>? limitList,
    Clock? zoneClock,
  }) => isDayUnderBudget(
    budget ?? food(),
    day,
    limits: limitList ?? limits3000,
    resets: resets,
    ledger: ledger,
    periodStartDay: 1,
    clock: zoneClock ?? clock,
  );

  GameSnapshot snapshotAt(
    int now,
    Iterable<Transaction> ledger, {
    Clock? zoneClock,
  }) => GameSnapshot(
    transactions: ledger,
    budgets: const [],
    limits: const [],
    resets: const [],
    periods: const {},
    settings: AppSettings(),
    nowUtcMs: now,
    clock: zoneClock ?? clock,
  );

  // Apr 2 02:00 IST: clocks move to +06:30, so Apr 2 has 23 hours.
  const afterDst = Duration(hours: 6, minutes: 30);
  final dstClock = FixedClock(
    istMs(2026, 4, 10),
    offsetAt: steppedZone(
      transition: DateTime.utc(2026, 4, 1, 20, 30),
      before: ist,
      after: afterDst,
    ),
  );
  int dstMs(int m, int d, [int h = 0, int min = 0]) =>
      localMs(afterDst, 2026, m, d, h, min);

  group('window', () {
    test('runs from the boundary at or before the instant to the next', () {
      expect(
        window(istMs(2026, 4, 15, 12), periodStartDay: 1, clock: clock),
        april,
      );
      expect(window(istMs(2026, 4, 1), periodStartDay: 1, clock: clock), april);
    });

    test('spans the DST change in local midnights', () {
      expect(
        window(dstMs(4, 15, 12), periodStartDay: 1, clock: dstClock),
        TimeRange(istMs(2026, 4, 1), dstMs(5, 1)),
      );
    });
  });

  group('isEligible', () {
    test('a debit in the window makes the budget eligible', () {
      expect(eligible([debit('a', 100, istMs(2026, 4, 3))]), isTrue);
    });

    test('a credit or a debit in another category does not', () {
      expect(eligible([credit('c', 100, istMs(2026, 4, 3))]), isFalse);
      expect(
        eligible([
          row('o', createdAt: istMs(2026, 4, 3), categoryId: 'travel'),
        ]),
        isFalse,
      );
      expect(eligible(const []), isFalse);
    });

    test('a debit outside the window or not counted does not', () {
      expect(eligible([debit('m', 100, istMs(2026, 3, 31, 23, 59))]), isFalse);
      expect(eligible([debit('may', 100, istMs(2026, 5, 1))]), isFalse);
      expect(
        eligible([
          row(
            'r',
            createdAt: istMs(2026, 4, 3),
            status: TransactionStatus.review,
          ),
        ]),
        isFalse,
      );
    });

    test('the window cut: a debit counts only before graceEnd(span)', () {
      final cutoff = graceEnd(april, clock);
      expect(cutoff, istMs(2026, 5, 4));
      expect(
        eligible([debit('in', 100, istMs(2026, 4, 3), createdAt: cutoff - 1)]),
        isTrue,
      );
      expect(
        eligible([debit('out', 100, istMs(2026, 4, 3), createdAt: cutoff)]),
        isFalse,
      );
    });

    test('a debit is placed by occurredAt, not createdAt', () {
      expect(
        eligible([
          debit('late', 100, istMs(2026, 4, 3), createdAt: istMs(2026, 5, 2)),
        ]),
        isTrue,
      );
      expect(
        eligible([
          debit('back', 100, istMs(2026, 3, 20), createdAt: istMs(2026, 4, 3)),
        ]),
        isFalse,
      );
    });

    final aprilDebit = [debit('a', 100, istMs(2026, 4, 15))];

    test('a budget created mid-window is not eligible', () {
      expect(
        eligible(aprilDebit, budget: food(startedAt: istMs(2026, 4, 10))),
        isFalse,
      );
    });

    test('startedAt on the window start keeps it eligible', () {
      expect(
        eligible(aprilDebit, budget: food(startedAt: istMs(2026, 4, 1))),
        isTrue,
      );
    });

    test('a budget ended at the window start is not eligible', () {
      expect(
        eligible(aprilDebit, budget: food(endedAt: istMs(2026, 4, 1))),
        isFalse,
      );
    });

    test('a reset at the window start makes it ineligible', () {
      expect(
        eligible(
          aprilDebit,
          resets: [BudgetReset(budgetId: 'b', at: istMs(2026, 4, 1))],
        ),
        isFalse,
      );
    });

    test('a reset or endedAt inside the window keeps it eligible', () {
      final ledger = [debit('a', 100, istMs(2026, 4, 3))];
      expect(
        eligible(
          ledger,
          resets: [BudgetReset(budgetId: 'b', at: istMs(2026, 4, 12, 15))],
        ),
        isTrue,
      );
      expect(
        eligible(ledger, budget: food(endedAt: istMs(2026, 4, 12, 15))),
        isTrue,
      );
    });
  });

  group('isDayUnderBudget', () {
    test('on pace: spend × periodDays ≤ maxHp × elapsedDays', () {
      final ledger = [debit('a', 1000, istMs(2026, 4, 10, 18))];
      // 1000 × 30 ≤ 3000 × 10.
      expect(underBudget(istMs(2026, 4, 10, 9), ledger), isTrue);
      // Nothing spent by the end of Apr 9.
      expect(underBudget(istMs(2026, 4, 9, 23, 59), ledger), isTrue);
    });

    test('over pace is not under budget', () {
      final ledger = [debit('a', 1001, istMs(2026, 4, 10, 18))];
      expect(underBudget(istMs(2026, 4, 10), ledger), isFalse);
      expect(underBudget(istMs(2026, 4, 9), ledger), isTrue);
      // 1001 × 30 ≤ 3000 × 11 on the next day.
      expect(underBudget(istMs(2026, 4, 11), ledger), isTrue);
    });

    test('credits net off the spend', () {
      final ledger = [
        debit('a', 2000, istMs(2026, 4, 3)),
        credit('c', 1000, istMs(2026, 4, 5)),
      ];
      expect(underBudget(istMs(2026, 4, 4), ledger), isFalse);
      expect(underBudget(istMs(2026, 4, 10), ledger), isTrue);
    });

    test('a mid-window reset makes that day and later days false', () {
      final resets = [BudgetReset(budgetId: 'b', at: istMs(2026, 4, 12, 15))];
      expect(underBudget(istMs(2026, 4, 11), const [], resets: resets), isTrue);
      expect(
        underBudget(istMs(2026, 4, 12), const [], resets: resets),
        isFalse,
      );
      expect(
        underBudget(istMs(2026, 4, 20), const [], resets: resets),
        isFalse,
      );
      final over = [debit('a', 2000, istMs(2026, 4, 3))];
      // Apr 11 is judged normally: 2000 × 30 > 3000 × 11.
      expect(underBudget(istMs(2026, 4, 11), over, resets: resets), isFalse);
    });

    test('a reset at the local midnight after the day leaves it judged', () {
      final resets = [BudgetReset(budgetId: 'b', at: istMs(2026, 4, 13))];
      expect(underBudget(istMs(2026, 4, 12), const [], resets: resets), isTrue);
      expect(
        underBudget(istMs(2026, 4, 13), const [], resets: resets),
        isFalse,
      );
    });

    test('an endedAt inside the window makes that day and later days '
        'false', () {
      final budget = food(endedAt: istMs(2026, 4, 20, 10));
      expect(underBudget(istMs(2026, 4, 19), const [], budget: budget), isTrue);
      expect(
        underBudget(istMs(2026, 4, 20), const [], budget: budget),
        isFalse,
      );
      expect(
        underBudget(istMs(2026, 4, 25), const [], budget: budget),
        isFalse,
      );
    });

    test('no period at the window start is false', () {
      final budget = food(startedAt: istMs(2026, 4, 10));
      expect(
        underBudget(
          istMs(2026, 4, 15),
          const [],
          budget: budget,
          limitList: [limit(3000, istMs(2026, 4, 10))],
        ),
        isFalse,
      );
    });

    test('with maxHp 0 only zero net spend is under budget', () {
      final budget = food(carry: true);
      // March overspends by 3000, so April's dayMaxHp is 0.
      final overspent = [debit('m', 6000, istMs(2026, 3, 15))];
      expect(
        underBudget(istMs(2026, 4, 10), overspent, budget: budget),
        isTrue,
      );
      expect(underBudget(istMs(2026, 4, 1), overspent, budget: budget), isTrue);
      final spent = [
        ...overspent,
        Transaction(
          id: 'tiny',
          direction: TransactionDirection.debit,
          amount: inr(1),
          merchant: 'Shop',
          categoryId: 'food',
          occurredAt: istMs(2026, 4, 5),
          createdAt: istMs(2026, 4, 5),
          origin: TransactionOrigin.manual,
          status: TransactionStatus.manual,
        ),
      ];
      expect(underBudget(istMs(2026, 4, 10), spent, budget: budget), isFalse);
      expect(underBudget(istMs(2026, 4, 4), spent, budget: budget), isTrue);
    });

    test('carried debt shrinks dayMaxHp, and a memo gives the same '
        'answer', () {
      final budget = food(carry: true);
      final ledger = [
        debit('m', 4500, istMs(2026, 3, 15)),
        debit('a', 500, istMs(2026, 4, 10)),
      ];
      // dayMaxHp = 3000 − 1500 = 1500: 500 × 30 ≤ 1500 × 10.
      expect(underBudget(istMs(2026, 4, 10), ledger, budget: budget), isTrue);
      expect(
        underBudget(istMs(2026, 4, 9, 12), [
          ...ledger,
          debit('b', 1, istMs(2026, 4, 9)),
        ], budget: budget),
        isTrue,
      );
      final memo = <(String, int), Money>{};
      bool memoized(int day) => isDayUnderBudget(
        budget,
        day,
        limits: limits3000,
        resets: const [],
        ledger: ledger,
        periodStartDay: 1,
        clock: clock,
        memo: memo,
      );
      expect(memoized(istMs(2026, 4, 10)), isTrue);
      expect(memoized(istMs(2026, 4, 9)), isTrue);
      expect(memo, isNotEmpty);
      final over = [...ledger, debit('c', 1, istMs(2026, 4, 10))];
      expect(underBudget(istMs(2026, 4, 10), over, budget: budget), isFalse);
    });

    test('the window cut ignores a credit created after graceEnd(w) and '
        'back-dated into w', () {
      // 1000 × 30 > 3000 × 5: Apr 5 is over pace.
      final spend = [debit('a', 1000, istMs(2026, 4, 5))];
      expect(underBudget(istMs(2026, 4, 5), spend), isFalse);
      Transaction refund(int createdAt) =>
          credit('c', 900, istMs(2026, 4, 5), createdAt: createdAt);
      final cutoff = graceEnd(april, clock);
      // Inside the cut, the credit brings Apr 5 on pace: 100 × 30 ≤ 3000 × 5.
      expect(
        underBudget(istMs(2026, 4, 5), [...spend, refund(cutoff - 1)]),
        isTrue,
      );
      expect(
        underBudget(istMs(2026, 4, 5), [...spend, refund(cutoff)]),
        isFalse,
      );
    });

    test('dayMaxHp carries over the window-cut ledger, not the period\'s '
        'survival ledger', () {
      final budget = food(carry: true);
      final aprilSpend = [
        debit('m', 3000, istMs(2026, 3, 15)),
        debit('a', 1000, istMs(2026, 4, 10)),
      ];
      // Without the back-dated row, dayMaxHp is 3000: 1000 × 30 ≤ 3000 × 10.
      expect(
        underBudget(istMs(2026, 4, 10), aprilSpend, budget: budget),
        isTrue,
      );
      // Created after March's graceEnd (Apr 4), so March's survival ignores
      // it, but it is before April's graceEnd (May 4), so April's window-cut
      // ledger carries 1500 of debt: 1000 × 30 > 1500 × 10.
      final backDated = [
        ...aprilSpend,
        debit('late', 1500, istMs(2026, 3, 20), createdAt: istMs(2026, 4, 10)),
      ];
      expect(graceEnd(march, clock), lessThan(istMs(2026, 4, 10)));
      expect(
        underBudget(istMs(2026, 4, 10), backDated, budget: budget),
        isFalse,
      );
    });

    test('a mid-month window counts its own local dates', () {
      final budget = food(startedAt: istMs(2026, 4, 15));
      final midLimits = [limit(3000, istMs(2026, 4, 15))];
      expect(
        window(istMs(2026, 5, 3, 12), periodStartDay: 15, clock: clock),
        TimeRange(istMs(2026, 4, 15), istMs(2026, 5, 15)),
      );
      bool onMay3(int amount) => isDayUnderBudget(
        budget,
        istMs(2026, 5, 3, 12),
        limits: midLimits,
        resets: const [],
        ledger: [debit('a', amount, istMs(2026, 5, 2))],
        periodStartDay: 15,
        clock: clock,
      );
      // 30 local dates; May 3 is the 19th: 1900 × 30 ≤ 3000 × 19.
      expect(onMay3(1900), isTrue);
      expect(onMay3(1901), isFalse);
    });

    test('a late limit raise does not make a past day under budget', () {
      final ledger = [debit('a', 1000, istMs(2026, 4, 5))];
      // 1000 × 30 = 30000 > 3000 × 5 = 15000.
      expect(underBudget(istMs(2026, 4, 5), ledger), isFalse);
      final raised = [...limits3000, limit(9000, istMs(2026, 4, 20))];
      expect(
        underBudget(istMs(2026, 4, 5), ledger, limitList: raised),
        isFalse,
      );
    });

    test('a limit cut mid-window applies to every day', () {
      final cut = [...limits3000, limit(1500, istMs(2026, 4, 20))];
      final ledger = [debit('a', 1000, istMs(2026, 4, 10))];
      expect(underBudget(istMs(2026, 4, 10), ledger), isTrue);
      expect(underBudget(istMs(2026, 4, 10), ledger, limitList: cut), isFalse);
    });

    test('counts local dates across DST, not 24-hour spans', () {
      final budget = food();
      // April has 30 local dates though the window is 1 hour short of 30
      // days, and Apr 10 is the 10th local date.
      final onPace = [debit('a', 1000, dstMs(4, 10, 12))];
      final over = [debit('a', 1001, dstMs(4, 10, 12))];
      expect(
        underBudget(
          dstMs(4, 10, 20),
          onPace,
          budget: budget,
          zoneClock: dstClock,
        ),
        isTrue,
      );
      expect(
        underBudget(
          dstMs(4, 10, 20),
          over,
          budget: budget,
          zoneClock: dstClock,
        ),
        isFalse,
      );
      // Apr 2 is the short day: 200 × 30 ≤ 3000 × 2, 201 × 30 > 3000 × 2.
      expect(
        underBudget(
          dstMs(4, 2, 12),
          [debit('b', 200, dstMs(4, 2, 10))],
          budget: budget,
          zoneClock: dstClock,
        ),
        isTrue,
      );
      expect(
        underBudget(
          dstMs(4, 2, 12),
          [debit('b', 201, dstMs(4, 2, 10))],
          budget: budget,
          zoneClock: dstClock,
        ),
        isFalse,
      );
    });
  });

  group('isDayLogged', () {
    test('uses createdAt, not occurredAt', () {
      final ledger = [
        debit('back', 100, istMs(2026, 3, 2), createdAt: istMs(2026, 4, 10)),
      ];
      expect(isDayLogged(istMs(2026, 4, 10, 18), ledger, clock), isTrue);
      expect(isDayLogged(istMs(2026, 3, 2, 12), ledger, clock), isFalse);
    });

    test('imported and auto-added rows count by createdAt', () {
      final ledger = [
        smsDebit(
          'sms',
          100,
          istMs(2026, 4, 1),
          createdAt: istMs(2026, 4, 10, 8),
          capturedAt: istMs(2026, 4, 2),
        ),
      ];
      expect(ledger.single.status, TransactionStatus.auto);
      expect(isDayLogged(istMs(2026, 4, 10), ledger, clock), isTrue);
      expect(isDayLogged(istMs(2026, 4, 2), ledger, clock), isFalse);
      final pasted = [
        row(
          'p',
          createdAt: istMs(2026, 4, 11, 23, 59),
          origin: TransactionOrigin.paste,
        ),
      ];
      expect(isDayLogged(istMs(2026, 4, 11), pasted, clock), isTrue);
      expect(isDayLogged(istMs(2026, 4, 12), pasted, clock), isFalse);
    });

    test('a credit logs its day like a debit', () {
      final ledger = [
        credit('c', 100, istMs(2026, 3, 20), createdAt: istMs(2026, 4, 10, 9)),
      ];
      expect(isDayLogged(istMs(2026, 4, 10), ledger, clock), isTrue);
      expect(logStreak(snapshotAt(istMs(2026, 4, 10, 20), ledger)), 1);
    });

    test('a review or ignored row does not log its day', () {
      for (final status in [
        TransactionStatus.review,
        TransactionStatus.ignored,
      ]) {
        final ledger = [
          row(
            'r',
            createdAt: istMs(2026, 4, 10, 12),
            origin: TransactionOrigin.sms,
            status: status,
          ),
        ];
        expect(isDayLogged(istMs(2026, 4, 10), ledger, clock), isFalse);
      }
    });

    test('uses the local date in the offset at createdAt across DST', () {
      // Apr 3 00:30 at +06:30 is Apr 2 23:30 at IST.
      final ledger = [row('d', createdAt: dstMs(4, 3, 0, 30))];
      expect(isDayLogged(dstMs(4, 3, 12), ledger, dstClock), isTrue);
      expect(isDayLogged(dstMs(4, 2, 12), ledger, dstClock), isFalse);
    });
  });

  group('logStreak', () {
    final ledger = [
      row('8', createdAt: istMs(2026, 4, 8, 23, 59)),
      row('9', createdAt: istMs(2026, 4, 9)),
      row('10', createdAt: istMs(2026, 4, 10, 12)),
      row('6', createdAt: istMs(2026, 4, 6, 12)),
    ];

    test('counts consecutive logged dates ending today', () {
      expect(logStreak(snapshotAt(istMs(2026, 4, 10, 20), ledger)), 3);
      expect(logStreak(snapshotAt(istMs(2026, 4, 10), ledger)), 3);
    });

    test('ends yesterday when today is not logged yet', () {
      expect(logStreak(snapshotAt(istMs(2026, 4, 11, 23, 59), ledger)), 3);
    });

    test('is 0 when neither today nor yesterday is logged', () {
      expect(logStreak(snapshotAt(istMs(2026, 4, 12), ledger)), 0);
      expect(logStreak(snapshotAt(istMs(2026, 4, 10), const [])), 0);
    });

    test('a gap ends the count', () {
      expect(logStreak(snapshotAt(istMs(2026, 4, 7, 12), ledger)), 1);
    });

    test('uses createdAt, not occurredAt, and skips uncounted rows', () {
      final rows = [
        row('a', createdAt: istMs(2026, 4, 10), occurredAt: istMs(2026, 1, 1)),
        row(
          'r',
          createdAt: istMs(2026, 4, 9),
          status: TransactionStatus.review,
        ),
        row('b', createdAt: istMs(2026, 4, 8)),
      ];
      expect(logStreak(snapshotAt(istMs(2026, 4, 10, 12), rows)), 1);
    });

    test('steps back over local dates across DST', () {
      final rows = [
        row('1', createdAt: istMs(2026, 4, 1, 23, 30)),
        row('2', createdAt: dstMs(4, 2, 12)),
        row('3', createdAt: dstMs(4, 3, 0, 30)),
      ];
      expect(
        logStreak(snapshotAt(dstMs(4, 3, 18), rows, zoneClock: dstClock)),
        3,
      );
      expect(
        logStreak(snapshotAt(dstMs(4, 4, 18), rows, zoneClock: dstClock)),
        3,
      );
    });
  });

  group('isImported', () {
    test('is true for sms and paste rows and false for manual ones', () {
      final now = istMs(2026, 4, 10);
      expect(
        isImported(row('s', createdAt: now, origin: TransactionOrigin.sms)),
        isTrue,
      );
      expect(
        isImported(row('p', createdAt: now, origin: TransactionOrigin.paste)),
        isTrue,
      );
      expect(isImported(row('m', createdAt: now)), isFalse);
    });
  });
}
