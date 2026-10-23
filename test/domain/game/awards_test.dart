import 'dart:io';
import 'dart:math';

import 'package:budgetmane/domain/budget/model/budget.dart';
import 'package:budgetmane/domain/budget/model/budget_limit.dart';
import 'package:budgetmane/domain/budget/model/budget_reset.dart';
import 'package:budgetmane/domain/game/model/catalog.dart';
import 'package:budgetmane/domain/game/model/game_snapshot.dart';
import 'package:budgetmane/domain/game/rules/awards.dart';
import 'package:budgetmane/domain/game/rules/level.dart';
import 'package:budgetmane/domain/game/rules/xp.dart';
import 'package:budgetmane/domain/ledger/model/transaction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_direction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_origin.dart';
import 'package:budgetmane/domain/ledger/model/transaction_status.dart';
import 'package:budgetmane/domain/money/model/money.dart';
import 'package:budgetmane/domain/settings/model/app_settings.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fixed_clock.dart';

void main() {
  int istMs(int y, int m, int d, [int h = 0, int min = 0]) =>
      localMs(ist, y, m, d, h, min);
  Money inr(int amount) => Money(amount, 'INR');

  final clock = FixedClock(istMs(2026, 5, 20), offsetAt: fixedZone(ist));

  Budget budget(
    String id, {
    String? categoryId,
    bool carry = false,
    int? startedAt,
    int? endedAt,
  }) => Budget(
    id: id,
    categoryId: categoryId ?? id,
    currency: 'INR',
    carryPenalty: carry,
    startedAt: startedAt ?? istMs(2026, 3, 1),
    endedAt: endedAt,
  );

  BudgetLimit limit(String budgetId, int amount, int effectiveFrom) =>
      BudgetLimit(
        budgetId: budgetId,
        limit: inr(amount),
        effectiveFrom: effectiveFrom,
        budgetCurrency: 'INR',
      );

  Transaction tx(
    String id,
    String categoryId,
    int amount,
    int occurredAt, {
    int? createdAt,
    TransactionOrigin origin = TransactionOrigin.manual,
    TransactionStatus? status,
    TransactionDirection direction = TransactionDirection.debit,
  }) => Transaction(
    id: id,
    direction: direction,
    amount: inr(amount),
    merchant: 'Shop',
    categoryId: categoryId,
    occurredAt: occurredAt,
    createdAt: createdAt ?? occurredAt,
    capturedAt: origin == TransactionOrigin.sms
        ? (createdAt ?? occurredAt)
        : null,
    origin: origin,
    status:
        status ??
        (origin == TransactionOrigin.manual
            ? TransactionStatus.manual
            : TransactionStatus.auto),
  );

  /// A snapshot with a 3000 limit per budget from its `startedAt`, unless
  /// [limits] is given.
  GameSnapshot snap({
    List<Transaction> ledger = const [],
    List<Budget> budgets = const [],
    List<BudgetLimit>? limits,
    List<BudgetReset> resets = const [],
    required int now,
  }) => GameSnapshot(
    transactions: ledger,
    budgets: [...budgets]..sort((a, b) => a.startedAt.compareTo(b.startedAt)),
    limits: limits ?? [for (final b in budgets) limit(b.id, 3000, b.startedAt)],
    resets: resets,
    periods: const {},
    settings: AppSettings(periodStartDay: 1),
    nowUtcMs: now,
    clock: clock,
  );

  Set<String> awards(GameSnapshot s, [int xp = 0]) => eligibleAwards(s, xp);

  // Final for April: graceEnd(April) is May 4 00:00.
  final aprilFinal = istMs(2026, 5, 4);
  final beforeAprilFinal = istMs(2026, 5, 3, 23, 59);
  final april1 = istMs(2026, 4, 1);

  test('a fresh snapshot unlocks nothing', () {
    expect(awards(snap(now: istMs(2026, 4, 10))), isEmpty);
  });

  test('ids come back in catalog order', () {
    final s = snap(
      budgets: [budget('b', startedAt: april1)],
      ledger: [
        tx('t', 'b', 1000, istMs(2026, 5, 3), origin: TransactionOrigin.paste),
      ],
      now: aprilFinal,
    );
    final result = awards(s, xpForLevel(10)).toList();
    expect(result, [
      'first-log',
      'first-budget',
      'first-sms',
      'survivor',
      'untouched',
      'level-5',
      'level-10',
    ]);
  });

  group('first-*', () {
    final now = istMs(2026, 4, 10);

    test('first-log needs a counted transaction', () {
      expect(
        awards(snap(ledger: [tx('t', 'x', 10, now)], now: now)),
        contains('first-log'),
      );
      final reviewOnly = [
        tx(
          'r',
          'x',
          10,
          now,
          origin: TransactionOrigin.sms,
          status: TransactionStatus.review,
        ),
        tx('i', 'x', 10, now, status: TransactionStatus.ignored),
      ];
      expect(awards(snap(ledger: reviewOnly, now: now)), isEmpty);
    });

    test('first-budget needs a budget, active or ended', () {
      final ended = budget(
        'b',
        startedAt: istMs(2026, 3, 1),
        endedAt: istMs(2026, 3, 5),
      );
      expect(
        awards(snap(budgets: [ended], now: now)),
        contains('first-budget'),
      );
      expect(
        awards(snap(budgets: [budget('a')], now: now)),
        contains('first-budget'),
      );
      expect(awards(snap(now: now)), isNot(contains('first-budget')));
    });

    test('first-sms needs a counted imported transaction', () {
      for (final origin in [TransactionOrigin.paste, TransactionOrigin.sms]) {
        expect(
          awards(
            snap(
              ledger: [tx('t', 'x', 10, now, origin: origin)],
              now: now,
            ),
          ),
          containsAll(['first-log', 'first-sms']),
          reason: '$origin',
        );
      }
      expect(
        awards(snap(ledger: [tx('m', 'x', 10, now)], now: now)),
        isNot(contains('first-sms')),
      );
      final review = tx(
        'r',
        'x',
        10,
        now,
        origin: TransactionOrigin.sms,
        status: TransactionStatus.review,
      );
      expect(awards(snap(ledger: [review], now: now)), isEmpty);
    });
  });

  group('log-streak-*', () {
    final now = istMs(2026, 6, 30, 12);

    /// One counted row created on each of the [days] local dates ending
    /// today.
    List<Transaction> daily(int days) => [
      for (var i = 0; i < days; i++)
        tx('d$i', 'x', 10, istMs(2026, 6, 30 - i, 9)),
    ];

    for (final MapEntry(key: id, value: n)
        in GameCatalog.logStreakAwards.entries) {
      test('$id unlocks at a streak of $n, not ${n - 1}', () {
        expect(
          awards(snap(ledger: daily(n - 1), now: now)),
          isNot(contains(id)),
        );
        expect(awards(snap(ledger: daily(n), now: now)), contains(id));
      });
    }

    test('a streak of 6 then 7 unlocks log-streak-7 only at 7', () {
      final six = awards(snap(ledger: daily(6), now: now));
      expect(six.where((id) => id.startsWith('log-streak')), isEmpty);
      final seven = awards(snap(ledger: daily(7), now: now));
      expect(seven.where((id) => id.startsWith('log-streak')), [
        'log-streak-7',
      ]);
    });
  });

  group('level-*', () {
    final s = snap(now: istMs(2026, 4, 10));

    for (final MapEntry(key: id, value: n) in GameCatalog.levelAwards.entries) {
      test('$id unlocks at level $n', () {
        expect(awards(s, xpForLevel(n) - 1), isNot(contains(id)));
        expect(awards(s, xpForLevel(n)), contains(id));
      });
    }

    test('XP 999 is not level-5, 1000 is', () {
      expect(awards(s, 999), isEmpty);
      expect(awards(s, 1000), {'level-5'});
    });

    test('a negative total XP throws ArgumentError', () {
      expect(() => awards(s, -1), throwsArgumentError);
    });
  });

  group('survivor and untouched', () {
    final b = budget('b', startedAt: april1);

    test('a survived April is pending until its grace ends', () {
      final ledger = [tx('t', 'b', 2000, istMs(2026, 4, 15))];
      expect(
        awards(snap(budgets: [b], ledger: ledger, now: beforeAprilFinal)),
        isNot(contains('survivor')),
      );
      final closed = awards(
        snap(budgets: [b], ledger: ledger, now: aprilFinal),
      );
      expect(closed, contains('survivor'));
      expect(closed, isNot(contains('untouched')), reason: 'ratio is 1/3');
    });

    test('a debit created in grace counts against April for good', () {
      final ledger = [
        tx('t', 'b', 2000, istMs(2026, 4, 15)),
        tx(
          'late',
          'b',
          2000,
          istMs(2026, 4, 30, 20),
          createdAt: istMs(2026, 5, 2),
        ),
      ];
      // Up to the end of May's grace, after which May itself survives.
      for (final now in [aprilFinal, istMs(2026, 6, 3, 23, 59)]) {
        expect(
          awards(snap(budgets: [b], ledger: ledger, now: now)),
          isNot(contains('survivor')),
          reason: '$now',
        );
      }
    });

    test('a debit created after grace never changes April', () {
      final ledger = [
        tx('t', 'b', 2000, istMs(2026, 4, 15)),
        tx('late', 'b', 2000, istMs(2026, 4, 30, 20), createdAt: aprilFinal),
      ];
      expect(
        awards(snap(budgets: [b], ledger: ledger, now: aprilFinal)),
        contains('survivor'),
      );
    });

    test('untouched needs a closing ratio of at least 0.5', () {
      final half = awards(
        snap(
          budgets: [b],
          ledger: [tx('t', 'b', 1500, istMs(2026, 4, 15))],
          now: aprilFinal,
        ),
      );
      expect(half, containsAll(['survivor', 'untouched']));
      final under = awards(
        snap(
          budgets: [b],
          ledger: [tx('t', 'b', 1501, istMs(2026, 4, 15))],
          now: aprilFinal,
        ),
      );
      expect(under, contains('survivor'));
      expect(under, isNot(contains('untouched')));
    });

    test('untouched is pending in grace too', () {
      expect(
        awards(snap(budgets: [b], now: beforeAprilFinal)),
        isNot(contains('untouched')),
      );
    });

    test('a partial first period is never survived', () {
      final partial = budget('p', startedAt: istMs(2026, 4, 10));
      final result = awards(snap(budgets: [partial], now: aprilFinal));
      expect(result, isNot(contains('survivor')));
      expect(result, isNot(contains('untouched')));
    });

    test('an older survived period still counts', () {
      final march = budget('m');
      final ledger = [
        tx('mar', 'm', 100, istMs(2026, 3, 15)),
        tx('apr', 'm', 5000, istMs(2026, 4, 15)),
      ];
      final result = awards(
        snap(budgets: [march], ledger: ledger, now: aprilFinal),
      );
      expect(result, containsAll(['survivor', 'untouched']));
    });

    test('untouched is found behind a newer survived period', () {
      final b = budget('b', startedAt: istMs(2026, 2, 1));
      final ledger = [
        tx('feb', 'b', 2000, istMs(2026, 2, 15)),
        tx('mar', 'b', 100, istMs(2026, 3, 15)),
        tx('apr', 'b', 2000, istMs(2026, 4, 15)),
      ];
      final result = awards(
        snap(budgets: [b], ledger: ledger, now: aprilFinal),
      );
      expect(result, containsAll(['survivor', 'untouched']));
    });

    test('an ended budget walks back from its last period', () {
      final ended = budget('e', endedAt: istMs(2026, 4, 10));
      final result = awards(snap(budgets: [ended], now: aprilFinal));
      expect(result, contains('survivor'), reason: 'March survived');
    });
  });

  group('comeback', () {
    final b = budget('b');

    test('a survived April after a March below 0 unlocks it', () {
      final ledger = [tx('mar', 'b', 3500, istMs(2026, 3, 15))];
      final result = awards(
        snap(budgets: [b], ledger: ledger, now: aprilFinal),
      );
      expect(result, contains('comeback'));
      expect(result, contains('survivor'));
    });

    test('not when April is not survived', () {
      final ledger = [
        tx('mar', 'b', 3500, istMs(2026, 3, 15)),
        tx('apr', 'b', 3100, istMs(2026, 4, 15)),
      ];
      expect(
        awards(snap(budgets: [b], ledger: ledger, now: aprilFinal)),
        isNot(contains('comeback')),
      );
    });

    test('not while April is in grace', () {
      final ledger = [tx('mar', 'b', 3500, istMs(2026, 3, 15))];
      expect(
        awards(snap(budgets: [b], ledger: ledger, now: beforeAprilFinal)),
        isNot(contains('comeback')),
      );
    });

    test('is found behind a newer survived period', () {
      // February closes at -500, March and April survive.
      final feb = budget('b', startedAt: istMs(2026, 2, 1));
      final ledger = [
        tx('feb', 'b', 3500, istMs(2026, 2, 15)),
        tx('mar', 'b', 100, istMs(2026, 3, 15)),
      ];
      expect(
        awards(snap(budgets: [feb], ledger: ledger, now: aprilFinal)),
        contains('comeback'),
      );
    });

    test('not when March closed at exactly 0', () {
      final ledger = [tx('mar', 'b', 3000, istMs(2026, 3, 15))];
      expect(
        awards(snap(budgets: [b], ledger: ledger, now: aprilFinal)),
        isNot(contains('comeback')),
      );
    });
  });

  group('period-streak-*', () {
    test('Feb, Mar and Apr survived unlock period-streak-3 once final', () {
      final b = budget('b', startedAt: istMs(2026, 2, 1));
      expect(
        awards(snap(budgets: [b], now: aprilFinal)),
        contains('period-streak-3'),
      );
      expect(
        awards(snap(budgets: [b], now: beforeAprilFinal)),
        isNot(contains('period-streak-3')),
      );
    });

    for (final MapEntry(key: id, value: n)
        in GameCatalog.periodStreakAwards.entries) {
      test('$id unlocks at a streak of $n, not ${n - 1}', () {
        // n periods ending with April, all survived.
        final b = budget('b', startedAt: istMs(2026, 4 - (n - 1), 1));
        expect(
          awards(snap(budgets: [b], now: beforeAprilFinal)),
          isNot(contains(id)),
        );
        expect(awards(snap(budgets: [b], now: aprilFinal)), contains(id));
      });
    }

    test('any one budget with the streak is enough', () {
      final good = budget('good', startedAt: istMs(2026, 2, 1));
      final bad = budget('bad', startedAt: istMs(2026, 2, 1));
      final ledger = [tx('x', 'bad', 5000, istMs(2026, 4, 2))];
      expect(
        awards(snap(budgets: [good, bad], ledger: ledger, now: aprilFinal)),
        contains('period-streak-3'),
      );
    });
  });

  group('full-house', () {
    List<Budget> three() => [
      for (final id in ['a', 'b', 'c']) budget(id, startedAt: april1),
    ];
    List<Transaction> spend(Iterable<String> ids, [int amount = 100]) => [
      for (final id in ids) tx('t$id', id, amount, istMs(2026, 4, 15)),
    ];

    test('3 eligible budgets all surviving April unlock it', () {
      expect(
        awards(
          snap(
            budgets: three(),
            ledger: spend(['a', 'b', 'c']),
            now: aprilFinal,
          ),
        ),
        contains('full-house'),
      );
    });

    test('not while April is in grace', () {
      expect(
        awards(
          snap(
            budgets: three(),
            ledger: spend(['a', 'b', 'c']),
            now: beforeAprilFinal,
          ),
        ),
        isNot(contains('full-house')),
      );
    });

    test('not with only 2 eligible budgets', () {
      expect(
        awards(
          snap(budgets: three(), ledger: spend(['a', 'b']), now: aprilFinal),
        ),
        isNot(contains('full-house')),
      );
    });

    test('not when 1 of 3 eligible budgets failed', () {
      final ledger = [
        ...spend(['a', 'b']),
        tx('tc', 'c', 3001, istMs(2026, 4, 15)),
      ];
      expect(
        awards(snap(budgets: three(), ledger: ledger, now: aprilFinal)),
        isNot(contains('full-house')),
      );
    });

    test('an unused fourth budget does not block it', () {
      final budgets = [...three(), budget('d', startedAt: april1)];
      final ledger = [
        ...spend(['a', 'b', 'c']),
        tx('td', 'd', 5000, istMs(2026, 3, 15)),
      ];
      expect(
        awards(snap(budgets: budgets, ledger: ledger, now: aprilFinal)),
        contains('full-house'),
      );
    });

    test('an earlier final window is found', () {
      final budgets = [
        for (final id in ['a', 'b', 'c']) budget(id),
      ];
      final ledger = [
        for (final id in ['a', 'b', 'c'])
          tx('m$id', id, 100, istMs(2026, 3, 15)),
        tx('fail', 'a', 4000, istMs(2026, 4, 15)),
      ];
      expect(
        awards(snap(budgets: budgets, ledger: ledger, now: aprilFinal)),
        contains('full-house'),
      );
    });
  });

  test('every catalog id has an unlocking and a not-yet case', () {
    // Guard: the groups above cover each id of the catalog.
    expect(GameCatalog.awardIds, hasLength(18));
    expect({
      'first-log',
      'first-budget',
      'first-sms',
      ...GameCatalog.logStreakAwards.keys,
      'survivor',
      ...GameCatalog.periodStreakAwards.keys,
      'untouched',
      'comeback',
      'full-house',
      ...GameCatalog.levelAwards.keys,
    }, GameCatalog.awardIds.toSet());
  });

  test('a missing limit version throws StateError', () {
    final b = budget('b', startedAt: april1);
    expect(
      () => awards(snap(budgets: [b], limits: const [], now: aprilFinal)),
      throwsStateError,
    );
  });

  test('3 years, 10 budgets and 10,000 rows take under 5 s', () {
    final random = Random(7);
    final start = istMs(2024, 1, 1);
    final now = istMs(2027, 1, 1, 12);
    final budgets = [
      for (var i = 0; i < 10; i++)
        budget('b$i', carry: i.isEven, startedAt: start),
    ];
    final ledger = [
      for (var i = 0; i < 10000; i++)
        tx(
          't$i',
          'b${random.nextInt(10)}',
          1 + random.nextInt(250),
          start + random.nextInt((now - start) ~/ 60000) * 60000,
        ),
    ];
    final s = snap(
      ledger: ledger,
      budgets: budgets,
      limits: [for (final b in budgets) limit(b.id, 7000, start)],
      now: now,
    );
    final watch = Stopwatch()..start();
    final result = eligibleAwards(s, totalXp(s, now));
    watch.stop();
    expect(result, contains('first-log'));
    expect(watch.elapsed, lessThan(const Duration(seconds: 5)));
  });

  test('awards.dart never touches money', () {
    const path = 'lib/domain/game/rules/awards.dart';
    final source = File(path).readAsStringSync();
    for (final banned in [
      'Money',
      'amountMinor',
      'netSpend',
      'maxHp(',
      'hp(',
      'survivalHp(',
    ]) {
      expect(source, isNot(contains(banned)), reason: '$path: $banned');
    }
  });
}
