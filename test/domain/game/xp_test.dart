import 'dart:io';
import 'dart:math';

import 'package:budgetmane/domain/budget/model/budget.dart';
import 'package:budgetmane/domain/budget/model/budget_limit.dart';
import 'package:budgetmane/domain/budget/model/budget_reset.dart';
import 'package:budgetmane/domain/game/model/game_snapshot.dart';
import 'package:budgetmane/domain/game/rules/level.dart';
import 'package:budgetmane/domain/game/rules/terms.dart';
import 'package:budgetmane/domain/game/rules/xp.dart';
import 'package:budgetmane/domain/ledger/model/transaction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_direction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_origin.dart';
import 'package:budgetmane/domain/ledger/model/transaction_status.dart';
import 'package:budgetmane/domain/money/model/money.dart';
import 'package:budgetmane/domain/settings/model/app_settings.dart';
import 'package:budgetmane/domain/time/rules/local_time.dart';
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

  BudgetLimit limit(String budgetId, int amount, [int? effectiveFrom]) =>
      BudgetLimit(
        budgetId: budgetId,
        limit: inr(amount),
        effectiveFrom: effectiveFrom ?? istMs(2026, 3, 1),
        budgetCurrency: 'INR',
      );

  Transaction tx(
    String id,
    String categoryId,
    int amount,
    int occurredAt, {
    int? createdAt,
    TransactionDirection direction = TransactionDirection.debit,
  }) => Transaction(
    id: id,
    direction: direction,
    amount: inr(amount),
    merchant: 'Shop',
    categoryId: categoryId,
    occurredAt: occurredAt,
    createdAt: createdAt ?? occurredAt,
    origin: TransactionOrigin.manual,
    status: TransactionStatus.manual,
  );

  GameSnapshot snap({
    List<Transaction> ledger = const [],
    List<Budget> budgets = const [],
    List<BudgetLimit>? limits,
    List<BudgetReset> resets = const [],
    int periodStartDay = 1,
    required int now,
  }) => GameSnapshot(
    transactions: ledger,
    budgets: [...budgets]..sort((a, b) => a.startedAt.compareTo(b.startedAt)),
    limits: limits ?? [for (final b in budgets) limit(b.id, 3000)],
    resets: resets,
    periods: const {},
    settings: AppSettings(periodStartDay: periodStartDay),
    nowUtcMs: now,
    clock: clock,
  );

  int xpOf(GameSnapshot s) => totalXp(s, s.nowUtcMs);

  // Final for April: graceEnd(April) is May 4 00:00.
  final aprilFinal = istMs(2026, 5, 4);
  final beforeAprilFinal = istMs(2026, 5, 3, 23, 59);

  group('XP-dating terms', () {
    test('isDayOver is true from the local midnight after the date', () {
      final day = istMs(2026, 4, 10, 15);
      expect(isDayOver(day, istMs(2026, 4, 10, 23, 59), clock), isFalse);
      expect(isDayOver(day, istMs(2026, 4, 11), clock), isTrue);
      expect(isDayOver(day, istMs(2026, 4, 11) - 1, clock), isFalse);
    });

    test('loggedDayCount counts distinct local dates up to today', () {
      final ledger = [
        tx('a', 'x', 10, istMs(2026, 4, 3, 9)),
        tx('b', 'x', 10, istMs(2026, 4, 3, 23, 30)),
        tx('c', 'x', 10, istMs(2026, 4, 5)),
        tx('d', 'x', 10, istMs(2026, 4, 12)),
      ];
      expect(loggedDayCount(ledger, istMs(2026, 4, 10), clock), 2);
      expect(loggedDayCount(ledger, istMs(2026, 4, 12, 0, 1), clock), 3);
      expect(loggedDayCount(const [], istMs(2026, 4, 12), clock), 0);
    });

    // Apr 2 02:00 IST the offset steps from +05:30 to [after]: +06:30 makes
    // Apr 2 a 23-hour day, +04:30 a 25-hour day.
    const hour = Duration.millisecondsPerHour;
    for (final (name, after, hours) in [
      ('23-hour', const Duration(hours: 6, minutes: 30), 23),
      ('25-hour', const Duration(hours: 4, minutes: 30), 25),
    ]) {
      final zoned = FixedClock(
        0,
        offsetAt: steppedZone(
          transition: DateTime.utc(2026, 4, 1, 20, 30),
          before: ist,
          after: after,
        ),
      );
      final apr2 = localMs(ist, 2026, 4, 2);
      final apr3 = localMs(after, 2026, 4, 3);

      test('isDayOver on a $name day ends at the next local midnight', () {
        expect(apr3 - apr2, hours * hour);
        final noon = localMs(after, 2026, 4, 2, 12);
        for (final day in [apr2, noon, apr3 - 1]) {
          expect(isDayOver(day, apr3 - 1, zoned), isFalse);
          expect(isDayOver(day, apr3, zoned), isTrue);
        }
        expect(isDayOver(apr3, apr3, zoned), isFalse);
      });

      test('loggedDayCount on a $name day keys rows by local date', () {
        final ledger = [
          tx('a', 'x', 10, apr2 + hour ~/ 2),
          tx('b', 'x', 10, localMs(after, 2026, 4, 2, 23, 30)),
          tx('c', 'x', 10, apr3 + hour ~/ 2),
        ];
        // a and b share Apr 2; c on Apr 3 counts from Apr 3's midnight.
        expect(loggedDayCount(ledger, apr3 - 1, zoned), 1);
        expect(loggedDayCount(ledger, apr3, zoned), 2);
        expect(loggedDayCount(ledger.take(2), apr3 + hour, zoned), 1);
      });
    }
  });

  group('matrix', () {
    test('empty: no rows, no budgets gives 0', () {
      expect(xpOf(snap(now: istMs(2026, 4, 10))), 0);
    });

    test('day logged: Apr 3 (×2) and Apr 5, no budgets gives 20', () {
      final s = snap(
        ledger: [
          tx('a', 'x', 10, istMs(2026, 4, 3, 9)),
          tx('b', 'x', 10, istMs(2026, 4, 3, 18)),
          tx('c', 'x', 10, istMs(2026, 4, 5, 12)),
        ],
        now: istMs(2026, 4, 10),
      );
      expect(xpOf(s), 20);
    });

    test('back-dated: created Apr 5, occurred Feb 1 logs Apr 5 only', () {
      final s = snap(
        ledger: [
          tx('a', 'x', 10, istMs(2026, 2, 1), createdAt: istMs(2026, 4, 5)),
        ],
        now: istMs(2026, 4, 10),
      );
      expect(xpOf(s), 10);
      expect(xpOf(snap(ledger: s.transactions, now: istMs(2026, 4, 4))), 0);
    });

    test('deleting the only row created on a date drops 10', () {
      final apr3 = tx('a', 'x', 10, istMs(2026, 4, 3));
      final apr5 = tx('b', 'x', 10, istMs(2026, 4, 5));
      final now = istMs(2026, 4, 10);
      final before = xpOf(snap(ledger: [apr3, apr5], now: now));
      final after = xpOf(snap(ledger: [apr3], now: now));
      expect(before - after, 10);
    });

    test('day under, today: Apr 1–9 earn 10 each, Apr 10 nothing yet', () {
      List<Transaction> ledger() => [tx('t', 'b', 50, istMs(2026, 4, 1))];
      GameSnapshot at(int now) =>
          snap(ledger: ledger(), budgets: [budget('b')], now: now);
      // 10 for logging Apr 1, then 10 per ended day.
      expect(xpOf(at(istMs(2026, 4, 10, 12))), 10 + 9 * 10);
      expect(xpOf(at(istMs(2026, 4, 10))), 10 + 9 * 10);
      expect(xpOf(at(istMs(2026, 4, 10) - 1)), 10 + 8 * 10);
      expect(xpOf(at(istMs(2026, 4, 11))), 10 + 10 * 10);
    });

    test('share floor: 3 eligible, 2 under on d gives ⌊20/3⌋ = 6', () {
      final day = istMs(2026, 4, 1, 10);
      final s = snap(
        ledger: [
          tx('a', 'a', 50, day),
          tx('b', 'b', 50, day),
          tx('c', 'c', 3000, day),
        ],
        budgets: [budget('a'), budget('b'), budget('c')],
        now: istMs(2026, 4, 2),
      );
      expect(xpOf(s), 10 + 6);
    });

    test('no eligible budget: no day-under or close XP', () {
      final s = snap(
        ledger: [tx('t', 'other', 50, istMs(2026, 4, 1))],
        budgets: [budget('b')],
        now: istMs(2026, 6, 10),
      );
      expect(xpOf(s), 10);
    });

    test('close pending until May 4 00:00, then +100', () {
      // A category id that differs from the budget id: a filter on the
      // wrong field would find no rows.
      GameSnapshot at(int now) => snap(
        ledger: [tx('t', 'food', 100, istMs(2026, 4, 1))],
        budgets: [budget('b', categoryId: 'food')],
        now: now,
      );
      expect(xpOf(at(beforeAprilFinal)), 10 + 30 * 10);
      expect(xpOf(at(aprilFinal)) - xpOf(at(beforeAprilFinal)), 100);
    });

    GameSnapshot aprilClose(List<int> spends, int now) => snap(
      ledger: [
        for (var i = 0; i < spends.length; i++)
          tx('t$i', 'b$i', spends[i], istMs(2026, 4, 1)),
      ],
      budgets: [for (var i = 0; i < spends.length; i++) budget('b$i')],
      now: now,
    );
    int closeXpOf(List<int> spends) =>
        xpOf(aprilClose(spends, aprilFinal)) -
        xpOf(aprilClose(spends, beforeAprilFinal));

    test('close share: 3 eligible, 2 survived gives +66 and no sweep', () {
      expect(closeXpOf([100, 100, 3500]), 66);
    });

    test('clean sweep: 2 eligible, both survived gives +100 + 50', () {
      expect(closeXpOf([100, 100]), 150);
    });

    test('single sweep: 1 eligible, survived gives +100 and no sweep', () {
      expect(closeXpOf([100]), 100);
    });

    test('mid-window reset: not under from Apr 12, not survived, share /2', () {
      final s = snap(
        ledger: [
          tx('a', 'a', 100, istMs(2026, 4, 1)),
          tx('b', 'b', 100, istMs(2026, 4, 1)),
        ],
        budgets: [budget('a'), budget('b')],
        resets: [BudgetReset(budgetId: 'a', at: istMs(2026, 4, 12))],
        now: aprilFinal,
      );
      // Logged 10; Apr 1–11 both under (10 each); Apr 12–30 one of two
      // (5 each); close 1 of 2 survived (50); no sweep. May has no debit.
      expect(xpOf(s), 10 + 11 * 10 + 19 * 5 + 50);
    });

    test('mid-window end: an over-budget budget ended Apr 12 stays in E', () {
      final s = snap(
        ledger: [
          tx('a', 'a', 3500, istMs(2026, 4, 1)),
          tx('b', 'b', 100, istMs(2026, 4, 1)),
        ],
        budgets: [
          budget('a', endedAt: istMs(2026, 4, 12)),
          budget('b'),
        ],
        now: aprilFinal,
      );
      // Logged 10; every April day one of two under (5 each); close 1 of 2
      // survived (50); no sweep.
      expect(xpOf(s), 10 + 30 * 5 + 50);
    });

    // A budget started Feb 1, so February is a full window; final at Mar 4.
    final feb1 = istMs(2026, 2, 1);
    final apr10 = istMs(2026, 4, 10, 12);
    final afterApr10 = istMs(2026, 4, 10, 13);
    GameSnapshot fromFeb(List<Transaction> ledger) => snap(
      ledger: ledger,
      budgets: [budget('b', startedAt: feb1)],
      limits: [limit('b', 3000, feb1)],
      now: afterApr10,
    );

    test('back-dated debit into a final window: February stays '
        'ineligible', () {
      final march = tx('m', 'b', 100, istMs(2026, 3, 5));
      final before = xpOf(fromFeb([march]));
      // Logged Mar 5; March: 31 days under and a survived close.
      expect(before, 10 + 31 * 10 + 100);
      final late = tx('late', 'b', 1, istMs(2026, 2, 10), createdAt: apr10);
      expect(xpOf(fromFeb([march, late])), before + 10);
    });

    test('back-dated credit erasing a final window\'s debt leaves the carry '
        'into later final windows unchanged', () {
      GameSnapshot carrying(List<Transaction> ledger) => snap(
        ledger: ledger,
        budgets: [budget('b', carry: true, startedAt: feb1)],
        limits: [limit('b', 3000, feb1)],
        now: afterApr10,
      );
      final rows = [
        // February overspends by 1000, so March carries 1000 of debt.
        tx('f', 'b', 4000, istMs(2026, 2, 5)),
        tx('m', 'b', 100, istMs(2026, 3, 5)),
        tx('m2', 'b', 1500, istMs(2026, 3, 20)),
        // Apr 10 is already logged; April has no debit, so no April XP.
        tx(
          'log',
          'other',
          5,
          istMs(2026, 4, 10, 9),
          direction: TransactionDirection.credit,
        ),
      ];
      final before = xpOf(carrying(rows));
      // February: Feb 1–4 under. March (max HP 2000): 1600 × 31 > 2000 × d
      // fails Mar 20–24, the rest is under, and it survives. Without the cut
      // the credit would erase the debt and lift Mar 20–24 too.
      expect(before, 40 + 4 * 10 + 26 * 10 + 100);
      final credit = tx(
        'c',
        'b',
        1000,
        istMs(2026, 2, 6),
        createdAt: apr10,
        direction: TransactionDirection.credit,
      );
      expect(xpOf(carrying([...rows, credit])), before);
    });

    test('back-dated credit into a final window: February is unchanged', () {
      // 1000 on Feb 5 is over pace Feb 5–9 (1000 × 28 > 3000 × d for d < 10).
      final debit = tx('d', 'b', 1000, istMs(2026, 2, 5));
      final before = xpOf(fromFeb([debit]));
      expect(before, 10 + 23 * 10 + 100);
      final credit = tx(
        'c',
        'b',
        900,
        istMs(2026, 2, 6),
        createdAt: apr10,
        direction: TransactionDirection.credit,
      );
      expect(xpOf(fromFeb([debit, credit])), before + 10);
    });

    test('late row inside grace: created May 2 for Apr 20 counts for '
        'April', () {
      final late = tx(
        'late',
        'b',
        100,
        istMs(2026, 4, 20),
        createdAt: istMs(2026, 5, 2),
      );
      // Its own debit makes April eligible: 30 days under and a close.
      expect(
        xpOf(snap(ledger: [late], budgets: [budget('b')], now: aprilFinal)),
        10 + 30 * 10 + 100,
      );
      // An overspend created in grace fails Apr 20–30 and the close.
      final over = tx(
        'over',
        'b',
        3000,
        istMs(2026, 4, 20),
        createdAt: istMs(2026, 5, 2),
      );
      final s = snap(
        ledger: [tx('a', 'b', 100, istMs(2026, 4, 1)), over],
        budgets: [budget('b')],
        now: aprilFinal,
      );
      expect(xpOf(s), 20 + 19 * 10);
    });
  });

  group('corrections', () {
    final now = aprilFinal;
    List<Transaction> base() => [
      tx('m', 'b', 4000, istMs(2026, 3, 5)),
      tx('a', 'b', 100, istMs(2026, 4, 1)),
      tx('o', 'other', 100, istMs(2026, 4, 2)),
    ];
    GameSnapshot original() =>
        snap(ledger: base(), budgets: [budget('b')], now: now);

    /// [t] with one field corrected and every other field copied.
    Transaction edit(
      Transaction t, {
      int? occurredAt,
      String? categoryId,
      int? amount,
    }) => Transaction(
      id: t.id,
      direction: t.direction,
      amount: amount == null ? t.amount : inr(amount),
      converted: t.converted,
      merchant: t.merchant,
      categoryId: categoryId ?? t.categoryId,
      occurredAt: occurredAt ?? t.occurredAt,
      createdAt: t.createdAt,
      capturedAt: t.capturedAt,
      origin: t.origin,
      status: t.status,
      sourceHash: t.sourceHash,
      rawBody: t.rawBody,
      sender: t.sender,
      senderKey: t.senderKey,
    );

    /// [s] with its rows, budgets or settings replaced.
    GameSnapshot copy(
      GameSnapshot s, {
      List<Transaction>? transactions,
      List<Budget>? budgets,
      AppSettings? settings,
    }) => GameSnapshot(
      transactions: transactions ?? s.transactions,
      budgets: budgets ?? s.budgets,
      limits: s.limits,
      resets: s.resets,
      periods: s.periods,
      settings: settings ?? s.settings,
      nowUtcMs: s.nowUtcMs,
      clock: s.clock,
    );

    /// [s] with the row [id] replaced by `fix(row)`.
    GameSnapshot editRow(
      GameSnapshot s,
      String id,
      Transaction Function(Transaction) fix,
    ) => copy(
      s,
      transactions: [for (final t in s.transactions) t.id == id ? fix(t) : t],
    );

    /// The corrected snapshot built by editing the original ([edited]) and
    /// built from literal corrected rows ([literal]) give the same XP,
    /// [expected].
    void expectBothWays(
      GameSnapshot edited,
      GameSnapshot literal,
      int expected,
    ) {
      expect(xpOf(edited), xpOf(literal));
      expect(xpOf(literal), expected);
    }

    test('the original: March fails from Mar 5, April survives', () {
      // Logged Mar 5, Apr 1, Apr 2; March Mar 1–4; April 30 days and close.
      expect(xpOf(original()), 30 + 4 * 10 + 30 * 10 + 100);
    });

    test('an amount edit: XP and the level drop', () {
      final s = snap(
        ledger: [tx('a', 'b', 100, istMs(2026, 4, 1))],
        budgets: [budget('b')],
        now: now,
      );
      expect(xpOf(s), 410);
      expect(level(xpOf(s)), 3);
      final edited = editRow(s, 'a', (t) => edit(t, amount: 3500));
      final literal = snap(
        ledger: [tx('a', 'b', 3500, istMs(2026, 4, 1))],
        budgets: [budget('b')],
        now: now,
      );
      expectBothWays(edited, literal, 10);
      expect(level(xpOf(edited)), 1);
    });

    test('an occurredAt edit keeps createdAt, and XP drops', () {
      final edited = editRow(
        original(),
        'm',
        (t) => edit(t, occurredAt: istMs(2026, 4, 5)),
      );
      final literal = snap(
        ledger: [
          tx('m', 'b', 4000, istMs(2026, 4, 5), createdAt: istMs(2026, 3, 5)),
          tx('a', 'b', 100, istMs(2026, 4, 1)),
          tx('o', 'other', 100, istMs(2026, 4, 2)),
        ],
        budgets: [budget('b')],
        now: now,
      );
      // March has no debit; April is under Apr 1–4 and fails the close.
      expectBothWays(edited, literal, 30 + 4 * 10);
    });

    test('a category edit', () {
      final edited = editRow(
        original(),
        'a',
        (t) => edit(t, categoryId: 'other'),
      );
      final literal = snap(
        ledger: [
          tx('m', 'b', 4000, istMs(2026, 3, 5)),
          tx('a', 'other', 100, istMs(2026, 4, 1)),
          tx('o', 'other', 100, istMs(2026, 4, 2)),
        ],
        budgets: [budget('b')],
        now: now,
      );
      // April loses its only debit, so it is no longer eligible.
      expectBothWays(edited, literal, 30 + 4 * 10);
    });

    test('a carry toggle', () {
      final s = original();
      final b = s.budgets.single;
      final edited = copy(
        s,
        budgets: [
          Budget(
            id: b.id,
            categoryId: b.categoryId,
            currency: b.currency,
            carryPenalty: true,
            startedAt: b.startedAt,
            endedAt: b.endedAt,
          ),
        ],
      );
      final literal = snap(
        ledger: base(),
        budgets: [budget('b', carry: true)],
        now: now,
      );
      // March's 1000 overspend shrinks April's bar to 2000: Apr 1 is over.
      expectBothWays(edited, literal, xpOf(s) - 10);
    });

    test('a periodStartDay change', () {
      final s = original();
      final edited = copy(s, settings: s.settings.copyWith(periodStartDay: 15));
      final literal = snap(
        ledger: base(),
        budgets: [budget('b')],
        periodStartDay: 15,
        now: now,
      );
      // Only Mar 15 – Apr 15 is eligible: 31 days under and a close.
      expectBothWays(edited, literal, 30 + 31 * 10 + 100);
    });
  });

  test('anti-farming: reset, end, create, raise and a back-dated debit never '
      'increase total XP, at the op or once its window is final', () {
    final random = Random(42);
    final origin = istMs(2026, 1, 1);
    const day = Duration.millisecondsPerDay;
    const categories = ['c0', 'c1', 'c2', 'c3'];
    int between(int from, int to) =>
        to <= from ? from : from + random.nextInt((to - from) ~/ 1000) * 1000;
    final seen = <String, int>{};
    // Back-dated debits into a window where the budget was active at its
    // start and had no debit: the cases the window cut must stop.
    var effective = 0;

    for (var c = 0; c < 200; c++) {
      // The op time; every row is created and occurs at or before it.
      final t = origin + between(45 * day, 240 * day);
      final opDate = localWallClock(t, clock);
      final opDayStart = istMs(opDate.year, opDate.month, opDate.day);

      final budgets = <Budget>[];
      final limits = <BudgetLimit>[];
      final resets = <BudgetReset>[];
      final budgetCount = 1 + random.nextInt(4);
      for (var i = 0; i < budgetCount; i++) {
        final id = 'b$i';
        final startedAt = between(origin, t - day);
        final ended = random.nextInt(5) == 0;
        budgets.add(
          budget(
            id,
            categoryId: categories[random.nextInt(categories.length)],
            carry: random.nextBool(),
            startedAt: startedAt,
            endedAt: ended ? between(startedAt + 1, t) : null,
          ),
        );
        var amount = 500 + random.nextInt(5000);
        limits.add(limit(id, amount, startedAt));
        for (var r = random.nextInt(3); r > 0; r--) {
          amount += 1 + random.nextInt(2000);
          limits.add(limit(id, amount, between(startedAt, t)));
        }
        for (var r = random.nextInt(3); r > 0; r--) {
          resets.add(BudgetReset(budgetId: id, at: between(startedAt, t)));
        }
      }
      Transaction randomRow(String id, int occurredAt, int createdAt) => tx(
        id,
        categories[random.nextInt(categories.length)],
        1 + random.nextInt(2000),
        occurredAt,
        createdAt: createdAt,
        direction: random.nextInt(5) == 0
            ? TransactionDirection.credit
            : TransactionDirection.debit,
      );
      final ledger = <Transaction>[];
      for (var n = random.nextInt(40); n > 0; n--) {
        final occurredAt = between(origin, t);
        ledger.add(
          randomRow('tx${ledger.length}', occurredAt, between(occurredAt, t)),
        );
      }
      // At least one row is created on the op's local date.
      final todayCreated = between(opDayStart, t);
      ledger.add(
        randomRow('today', between(origin, todayCreated), todayCreated),
      );

      GameSnapshot build({
        List<Budget>? b,
        List<BudgetLimit>? l,
        List<BudgetReset>? r,
        List<Transaction>? rows,
      }) => snap(
        ledger: rows ?? ledger,
        budgets: b ?? budgets,
        limits: [...(l ?? limits)]
          ..sort((x, y) => x.effectiveFrom.compareTo(y.effectiveFrom)),
        resets: [...(r ?? resets)]..sort((x, y) => x.at.compareTo(y.at)),
        now: t,
      );

      final active = [
        for (final b in budgets)
          if (b.endedAt == null) b,
      ];
      // Windows ending at or before [finalEnd] are final at t.
      final current = window(t, periodStartDay: 1, clock: clock);
      final previous = window(
        current.startUtcMs - 1,
        periodStartDay: 1,
        clock: clock,
      );
      final finalEnd = isFinal(previous, t, clock)
          ? current.startUtcMs
          : previous.startUtcMs;

      var op = random.nextInt(5);
      if (op != 2 && op != 4 && active.isEmpty) op = 2;
      final GameSnapshot after;
      final String name;
      switch (op) {
        case 0:
          final target = active[random.nextInt(active.length)];
          name = 'reset';
          after = build(
            r: [
              ...resets,
              BudgetReset(budgetId: target.id, at: t),
            ],
          );
        case 1:
          final target = active[random.nextInt(active.length)];
          name = 'end';
          after = build(
            b: [
              for (final b in budgets)
                b.id == target.id
                    ? budget(
                        b.id,
                        categoryId: b.categoryId,
                        carry: b.carryPenalty,
                        startedAt: b.startedAt,
                        endedAt: t,
                      )
                    : b,
            ],
          );
        case 2:
          name = 'create';
          after = build(
            b: [
              ...budgets,
              budget(
                'new',
                categoryId: categories[random.nextInt(categories.length)],
                carry: random.nextBool(),
                startedAt: t,
              ),
            ],
            l: [...limits, limit('new', 1 + random.nextInt(5000), t)],
          );
        case 3:
          final target = active[random.nextInt(active.length)];
          final highest = limits
              .where((l) => l.budgetId == target.id)
              .map((l) => l.limit.amountMinor)
              .reduce(max);
          name = 'raise';
          after = build(
            l: [
              ...limits,
              limit(target.id, highest + 1 + random.nextInt(3000), t),
            ],
          );
        default:
          name = 'back-dated debit';
          // Small and in a budget's category: the debit most likely to make
          // a final window eligible if the window cut were missing.
          final target = budgets[random.nextInt(budgets.length)];
          final occurredAt = between(origin, finalEnd);
          final dated = window(occurredAt, periodStartDay: 1, clock: clock);
          final endedAt = target.endedAt;
          final activeAtStart =
              target.startedAt <= dated.startUtcMs &&
              (endedAt == null || endedAt > dated.startUtcMs);
          final hadDebit = ledger.any(
            (row) =>
                row.direction == TransactionDirection.debit &&
                row.categoryId == target.categoryId &&
                dated.contains(row.occurredAt),
          );
          if (activeAtStart && !hadDebit) effective++;
          after = build(
            rows: [
              ...ledger,
              tx(
                'late',
                target.categoryId,
                1 + random.nextInt(20),
                occurredAt,
                createdAt: t,
              ),
            ],
          );
      }
      seen[name] = (seen[name] ?? 0) + 1;

      final before = build();
      final graceOfCurrent = graceEnd(current, clock);
      for (final at in [t, graceOfCurrent]) {
        expect(
          totalXp(after, at),
          lessThanOrEqualTo(totalXp(before, at)),
          reason: 'case $c: $name at ${at == t ? 't' : 'graceEnd'}',
        );
      }
    }
    expect(seen.keys, hasLength(5), reason: '$seen');
    expect(seen.values, everyElement(greaterThanOrEqualTo(20)));
    expect(effective, greaterThan(0));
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
    final xp = totalXp(s, now);
    watch.stop();
    expect(xp, greaterThan(0));
    expect(watch.elapsed, lessThan(const Duration(seconds: 5)));
  });

  test('xp.dart and level.dart never touch money', () {
    for (final path in [
      'lib/domain/game/rules/xp.dart',
      'lib/domain/game/rules/level.dart',
    ]) {
      final source = File(path).readAsStringSync();
      for (final banned in [
        'Money',
        'amountMinor',
        'netSpend',
        'maxHp(',
        'hp(',
      ]) {
        expect(source, isNot(contains(banned)), reason: '$path: $banned');
      }
    }
  });
}
