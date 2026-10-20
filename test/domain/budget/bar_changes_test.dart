import 'package:budgetmane/domain/budget/model/bar_change.dart';
import 'package:budgetmane/domain/budget/model/budget.dart';
import 'package:budgetmane/domain/budget/model/budget_view.dart';
import 'package:budgetmane/domain/budget/model/hp_band.dart';
import 'package:budgetmane/domain/budget/rules/bar_changes.dart';
import 'package:budgetmane/domain/ledger/model/transaction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_direction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_origin.dart';
import 'package:budgetmane/domain/ledger/model/transaction_status.dart';
import 'package:budgetmane/domain/money/model/money.dart';
import 'package:budgetmane/domain/time/model/time_range.dart';
import 'package:flutter_test/flutter_test.dart';

Money inr(int rupees) => Money(rupees * 100, 'INR');

const october = TimeRange(1000, 100000);
const november = TimeRange(100000, 200000);

final food = Budget(
  id: 'budget-food',
  categoryId: 'food',
  currency: 'INR',
  carryPenalty: false,
  startedAt: 0,
);

/// A Food view with [hp] of [maxHp] rupees in [period].
BudgetView view(int hp, {int maxHp = 8000, TimeRange period = october}) =>
    BudgetView(
      budget: food,
      period: period,
      limit: inr(maxHp),
      maxHp: inr(maxHp),
      netSpend: inr(maxHp - hp),
      hp: inr(hp),
      hpRatio: (hp / maxHp).clamp(-1.0, 1.0),
      carried: inr(0),
      periodStreak: 0,
    );

Transaction tx(
  String id,
  Money amount, {
  TransactionDirection direction = TransactionDirection.debit,
  TransactionOrigin origin = TransactionOrigin.manual,
  String categoryId = 'food',
  int occurredAt = 5000,
  int createdAt = 5000,
  Money? converted,
}) => Transaction(
  id: id,
  direction: direction,
  amount: amount,
  converted: converted,
  merchant: 'Shop',
  categoryId: categoryId,
  occurredAt: occurredAt,
  createdAt: createdAt,
  origin: origin,
  status: origin == TransactionOrigin.manual
      ? TransactionStatus.manual
      : TransactionStatus.auto,
);

const credit = TransactionDirection.credit;

/// The single change of a diff from [hpBefore] to [hpAfter] rupees.
BarChange single(
  int hpBefore,
  int hpAfter,
  List<Transaction> before,
  List<Transaction> after, {
  int maxBefore = 8000,
  int maxAfter = 8000,
  Set<String> userEdits = const {},
}) {
  final changes = barChanges(
    [view(hpBefore, maxHp: maxBefore)],
    [view(hpAfter, maxHp: maxAfter)],
    before,
    after,
    userEdits,
  );
  expect(changes, hasLength(1));
  return changes.single;
}

void main() {
  group('barChanges', () {
    test('add debit (manual): one user hit of 450', () {
      final c = single(8000, 7550, [], [tx('a', inr(450))]);
      expect(c.isDrop, isTrue);
      expect(c.isTrailOnly, isFalse);
      expect(c.userMade, isTrue);
      expect(c.hits, hasLength(1));
      final hit = c.hits.single;
      expect(hit.amount, inr(450));
      expect(hit.hpAfter, inr(7550));
      expect(hit.ratioAfter, closeTo(7550 / 8000, 1e-12));
      expect(hit.crossesBelowZero, isFalse);
      expect(hit.origin, ChangeOrigin.user);
      expect(c.damage, inr(450));
      expect(c.fromHp, inr(8000));
      expect(c.toHp, inr(7550));
      expect(c.maxHp, inr(8000));
      expect(c.fromBand, HpBand.healthy);
      expect(c.periodStartUtcMs, october.startUtcMs);
    });

    test('debit edited up: one hit of the difference', () {
      final c = single(7550, 7300, [tx('a', inr(450))], [tx('a', inr(700))]);
      expect(c.hits.single.amount, inr(250));
    });

    test('credit deleted: one hit', () {
      final c = single(8000, 7700, [tx('c', inr(300), direction: credit)], []);
      expect(c.hits.single.amount, inr(300));
    });

    test('credit reduced: one hit', () {
      final c = single(
        8000,
        7900,
        [tx('c', inr(300), direction: credit)],
        [tx('c', inr(200), direction: credit)],
      );
      expect(c.hits.single.amount, inr(100));
    });

    test('recategorized in: one hit', () {
      final c = single(
        8000,
        7000,
        [tx('t', inr(1000), categoryId: 'travel')],
        [tx('t', inr(1000))],
      );
      expect(c.hits.single.amount, inr(1000));
    });

    test('moved into the period: one hit', () {
      final c = single(
        8000,
        7000,
        [tx('t', inr(1000), occurredAt: 500)],
        [tx('t', inr(1000))],
      );
      expect(c.hits.single.amount, inr(1000));
    });

    test('combo of 7: five hits, the 5th absorbs 300, chain ends at toHp', () {
      final added = [
        for (var i = 0; i < 7; i++) tx('d$i', inr(100), createdAt: 6000 + i),
      ];
      final c = single(8000, 7300, [], added);
      expect(c.hits, hasLength(kMaxComboHits));
      expect(
        [for (final h in c.hits) h.amount],
        [inr(100), inr(100), inr(100), inr(100), inr(300)],
      );
      expect(
        [for (final h in c.hits) h.hpAfter],
        [inr(7900), inr(7800), inr(7700), inr(7600), inr(7300)],
      );
      expect(c.damage, inr(700));
    });

    test('hits play in createdAt order, then id', () {
      final c = single(8000, 7400, [], [
        tx('b', inr(100), createdAt: 7000),
        tx('z', inr(200), createdAt: 6000),
        tx('a', inr(300), createdAt: 7000),
      ]);
      expect(
        [for (final h in c.hits) h.amount],
        [inr(200), inr(300), inr(100)],
      );
    });

    test('cross below 0', () {
      final c = single(
        200,
        -300,
        [tx('old', inr(7800), createdAt: 1)],
        [tx('old', inr(7800), createdAt: 1), tx('a', inr(500))],
      );
      final hit = c.hits.single;
      expect(hit.crossesBelowZero, isTrue);
      expect(hit.hpAfter, inr(-300));
      expect(c.toBand, HpBand.debt);
      expect(c.fromBand, HpBand.low);
    });

    test('only the hit that crosses 0 is marked', () {
      final c = single(300, -300, [], [
        tx('a', inr(200), createdAt: 1),
        tx('b', inr(400), createdAt: 2),
      ]);
      expect([for (final h in c.hits) h.crossesBelowZero], [false, true]);
    });

    test('limit lowered: trail only', () {
      final c = single(8000, 6000, [], [], maxAfter: 6000);
      expect(c.isTrailOnly, isTrue);
      expect(c.userMade, isFalse);
      expect(c.damage, inr(0));
      expect(c.maxHp, inr(6000));
    });

    test('converted edit: trail only', () {
      final usd = Money(1000, 'USD');
      final c = single(
        7200,
        7000,
        [tx('u', usd, converted: inr(800))],
        [tx('u', usd, converted: inr(1000))],
      );
      expect(c.isTrailOnly, isTrue);
      expect(c.userMade, isTrue);
    });

    test('a switch from amount to converted is not spending', () {
      final c = single(
        7500,
        7000,
        [tx('u', inr(500))],
        [tx('u', Money(1200, 'USD'), converted: inr(1000))],
      );
      expect(c.isTrailOnly, isTrue);
    });

    test('a new row counted through converted is spending', () {
      final c = single(8000, 7000, [], [
        tx('u', Money(1200, 'USD'), converted: inr(1000)),
      ]);
      expect(c.hits.single.amount, inr(1000));
    });

    test('period changed: no hits, not user made', () {
      final changes = barChanges(
        [view(2000)],
        [view(1000, period: november)],
        [],
        [tx('a', inr(1000), occurredAt: 150000)],
        const {},
      );
      final c = changes.single;
      expect(c.hits, isEmpty);
      expect(c.userMade, isFalse);
      expect(c.isTrailOnly, isTrue);
      expect(c.periodStartUtcMs, november.startUtcMs);
    });

    test('credit added: not a drop, user made, no hits', () {
      final c = single(7000, 7500, [], [tx('c', inr(500), direction: credit)]);
      expect(c.isDrop, isFalse);
      expect(c.isTrailOnly, isFalse);
      expect(c.userMade, isTrue);
      expect(c.hits, isEmpty);
    });

    test('spend and credit in one render: the hit is trimmed to the drop', () {
      final c = single(8000, 7900, [], [
        tx('d', inr(500), createdAt: 1),
        tx('c', inr(400), direction: credit, createdAt: 2),
      ]);
      expect(c.hits.single.amount, inr(100));
      expect(c.hits.single.hpAfter, inr(7900));
    });

    test('trimming drops hits cut to 0', () {
      final c = single(8000, 7700, [], [
        tx('a', inr(300), createdAt: 1),
        tx('b', inr(200), createdAt: 2),
        tx('c', inr(200), direction: credit, createdAt: 3),
      ]);
      expect([for (final h in c.hits) h.amount], [inr(300)]);
    });

    test('a scan row is scan origin and not user made', () {
      final c = single(8000, 7550, [], [
        tx('s', inr(450), origin: TransactionOrigin.sms),
      ]);
      expect(c.hits.single.origin, ChangeOrigin.scan);
      expect(c.userMade, isFalse);
    });

    test('an edited sms row is user origin', () {
      final c = single(
        7550,
        7300,
        [tx('s', inr(450), origin: TransactionOrigin.sms)],
        [tx('s', inr(700), origin: TransactionOrigin.sms)],
        userEdits: {'s'},
      );
      expect(c.hits.single.origin, ChangeOrigin.user);
      expect(c.userMade, isTrue);
    });

    test('no budget before: no change', () {
      expect(
        barChanges([], [view(7000)], [], [tx('a', inr(1000))], const {}),
        isEmpty,
      );
    });

    test('unchanged HP: no change', () {
      expect(
        barChanges(
          [view(7000)],
          [view(7000)],
          [tx('a', inr(1000))],
          [tx('a', inr(1000))],
          const {},
        ),
        isEmpty,
      );
    });

    test('an ended budget gives no change', () {
      final ended = BudgetView(
        budget: Budget(
          id: food.id,
          categoryId: food.categoryId,
          currency: 'INR',
          carryPenalty: false,
          startedAt: 0,
          endedAt: 9000,
        ),
        periodStreak: 0,
      );
      expect(barChanges([view(8000)], [ended], [], [], const {}), isEmpty);
    });

    test('other categories and currencies are ignored', () {
      final c = single(8000, 7000, [], [
        tx('a', inr(1000)),
        tx('b', inr(500), categoryId: 'travel'),
        tx('c', Money(500, 'USD')),
      ]);
      expect(c.hits.single.amount, inr(1000));
    });
  });

  group('mergeBarChanges', () {
    test('takes from from earlier and to from later, and chains again', () {
      final earlier = single(8000, 7500, [], [tx('a', inr(500), createdAt: 1)]);
      final later = single(
        7500,
        7200,
        [tx('a', inr(500), createdAt: 1)],
        [
          tx('a', inr(500), createdAt: 1),
          tx('s', inr(300), createdAt: 2, origin: TransactionOrigin.sms),
        ],
      );
      final merged = mergeBarChanges(earlier, later);
      expect(merged.fromHp, inr(8000));
      expect(merged.toHp, inr(7200));
      expect(merged.fromRatio, earlier.fromRatio);
      expect(merged.toRatio, later.toRatio);
      expect([for (final h in merged.hits) h.amount], [inr(500), inr(300)]);
      expect([for (final h in merged.hits) h.hpAfter], [inr(7500), inr(7200)]);
      expect(merged.userMade, isTrue);
      expect(merged.damage, inr(800));
    });

    test('re-applies the combo cap', () {
      final four = single(8000, 7600, [], [
        for (var i = 0; i < 4; i++) tx('a$i', inr(100), createdAt: i),
      ]);
      final three = single(7600, 7300, [], [
        for (var i = 0; i < 3; i++) tx('b$i', inr(100), createdAt: 10 + i),
      ]);
      final merged = mergeBarChanges(four, three);
      expect(merged.hits, hasLength(kMaxComboHits));
      expect(merged.hits.last.amount, inr(300));
      expect(merged.hits.last.hpAfter, inr(7300));
    });

    test('takes maxHp and period from later', () {
      final earlier = single(8000, 7500, [], [tx('a', inr(500))]);
      final later = single(7500, 5500, [], [], maxAfter: 6000);
      final merged = mergeBarChanges(earlier, later);
      expect(merged.maxHp, inr(6000));
      expect(merged.hits.single.ratioAfter, closeTo(5500 / 6000, 1e-12));
      // The earlier hit stays; the trail covers the rest.
      expect(merged.hits.single.amount, inr(500));
    });

    test('a merge that is no longer a drop has no hits', () {
      final earlier = single(8000, 7500, [], [tx('a', inr(500))]);
      final later = single(7500, 8000, [], [
        tx('c', inr(500), direction: credit),
      ]);
      final merged = mergeBarChanges(earlier, later);
      expect(merged.isDrop, isFalse);
      expect(merged.hits, isEmpty);
    });

    test('value equality', () {
      BarChange make() => single(8000, 7550, [], [tx('a', inr(450))]);
      expect(make(), make());
      expect(make().hashCode, make().hashCode);
    });
  });
}
