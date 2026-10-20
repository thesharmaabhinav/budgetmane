import '../../ledger/model/transaction.dart';
import '../../ledger/model/transaction_direction.dart';
import '../../ledger/model/transaction_origin.dart';
import '../../ledger/rules/counted.dart';
import '../../money/model/money.dart';
import '../model/bar_change.dart';
import '../model/budget.dart';
import '../model/budget_view.dart';
import 'display.dart';
import 'hp_ratio.dart';
import 'net_spend.dart';

/// The most hits one bar plays for one change; the last of them absorbs the
/// rest.
const int kMaxComboHits = 5;

/// How each active bar's HP moved from [before] to [after], the budget views
/// of two consecutive snapshots, given the counted ledgers [ledgerBefore]
/// and [ledgerAfter] of those snapshots. Pure, and never stored (AD-2).
///
/// A [BarChange] is emitted, in [after]'s order, for each budget that is
/// active with a period in both lists and whose `hp` changed.
///
/// - **Period changed** (rollover, reset, `periodStartDay`): no hits, and
///   `userMade` is false.
/// - **Same period:** each row's contribution is its signed
///   [countedAmount] (debit +, credit −) when it [isCounted], is in the
///   budget's category and the period contains its `occurredAt`. A rise in
///   a row's contribution is spending when the row did not contribute
///   before, when it stops contributing as a credit, or when both sides use
///   `amount`. A change through `converted`, or a switch between `amount`
///   and `converted`, is not spending.
/// - **Hits** exist only for a drop: one per spending row, ordered by
///   `createdAt` then id, trimmed from the last so they sum to at most the
///   drop, capped at [kMaxComboHits], with `hpAfter` chained back from
///   `toHp`.
/// - **Origin:** a row's change is [ChangeOrigin.user] when the row is
///   [TransactionOrigin.manual] or its id is in [userEdits], else
///   [ChangeOrigin.scan]. `userMade` is true when any changed row of the bar
///   is a user change, increases included.
List<BarChange> barChanges(
  List<BudgetView> before,
  List<BudgetView> after,
  Iterable<Transaction> ledgerBefore,
  Iterable<Transaction> ledgerAfter,
  Set<String> userEdits,
) {
  final previous = {
    for (final v in before)
      if (v.budget.isActive && v.hasPeriod) v.budget.id: v,
  };
  final changes = <BarChange>[];
  for (final a in after) {
    if (!a.budget.isActive || !a.hasPeriod) continue;
    final b = previous[a.budget.id];
    if (b == null || b.hp == a.hp) continue;
    final fromHp = b.hp!;
    final toHp = a.hp!;
    final maxHp = a.maxHp!;

    var hits = <DamageHit>[];
    var userMade = false;
    if (b.period!.startUtcMs == a.period!.startUtcMs) {
      final rows = _rowChanges(b, a, ledgerBefore, ledgerAfter, userEdits);
      userMade = rows.any((r) => r.origin == ChangeOrigin.user);
      if (toHp < fromHp) {
        hits = [
          for (final r in rows)
            if (r.spending)
              DamageHit(
                amount: r.delta,
                // Placeholders: the chain below fills these in.
                hpAfter: toHp,
                ratioAfter: 0,
                crossesBelowZero: false,
                origin: r.origin,
              ),
        ];
      }
    }
    changes.add(
      _build(
        budgetId: a.budget.id,
        periodStartUtcMs: a.period!.startUtcMs,
        fromHp: fromHp,
        toHp: toHp,
        maxHp: maxHp,
        fromRatio: b.hpRatio!,
        toRatio: a.hpRatio!,
        hits: hits,
        userMade: userMade,
      ),
    );
  }
  return List.unmodifiable(changes);
}

/// [earlier] and then [later], two changes of one bar not yet played, as
/// one: `from*` from [earlier]; `to*`, `maxHp` and `periodStartUtcMs` from
/// [later]. The hits are concatenated, then trimmed, capped and chained
/// again from [later]'s `toHp`; `userMade` is OR-ed.
BarChange mergeBarChanges(BarChange earlier, BarChange later) => _build(
  budgetId: later.budgetId,
  periodStartUtcMs: later.periodStartUtcMs,
  fromHp: earlier.fromHp,
  toHp: later.toHp,
  maxHp: later.maxHp,
  fromRatio: earlier.fromRatio,
  toRatio: later.toRatio,
  hits: [...earlier.hits, ...later.hits],
  userMade: earlier.userMade || later.userMade,
);

/// A [BarChange] with [hits] (only their amounts and origins are read)
/// trimmed to the drop, capped at [kMaxComboHits] and chained back from
/// [toHp]. Without a drop there are no hits.
BarChange _build({
  required String budgetId,
  required int periodStartUtcMs,
  required Money fromHp,
  required Money toHp,
  required Money maxHp,
  required double fromRatio,
  required double toRatio,
  required List<DamageHit> hits,
  required bool userMade,
}) {
  final zero = Money(0, toHp.currency);
  final chained = toHp < fromHp
      ? _chain(_cap(_trim(hits, fromHp - toHp)), fromHp, toHp, maxHp)
      : const <DamageHit>[];
  var damage = zero;
  for (final h in chained) {
    damage += h.amount;
  }
  return BarChange(
    budgetId: budgetId,
    periodStartUtcMs: periodStartUtcMs,
    fromHp: fromHp,
    toHp: toHp,
    maxHp: maxHp,
    fromRatio: fromRatio,
    toRatio: toRatio,
    fromBand: hpBandOf(fromRatio),
    toBand: hpBandOf(toRatio),
    hits: chained,
    damage: damage,
    userMade: userMade,
  );
}

/// [hits] cut from the last one so they sum to at most [drop]; a hit cut to
/// 0 is dropped.
List<DamageHit> _trim(List<DamageHit> hits, Money drop) {
  final out = [...hits];
  var sum = Money(0, drop.currency);
  for (final h in out) {
    sum += h.amount;
  }
  while (out.isNotEmpty && sum > drop) {
    final last = out.removeLast();
    final excess = sum - drop;
    sum -= last.amount;
    if (last.amount > excess) {
      final kept = last.amount - excess;
      out.add(_withAmount(last, kept));
      sum += kept;
    }
  }
  return out;
}

/// [hits] with everything from the [kMaxComboHits]th on merged into it:
/// their amounts summed, user origin if any of them is.
List<DamageHit> _cap(List<DamageHit> hits) {
  if (hits.length <= kMaxComboHits) return hits;
  final rest = hits.sublist(kMaxComboHits - 1);
  var amount = rest.first.amount;
  for (final h in rest.skip(1)) {
    amount += h.amount;
  }
  final user = rest.any((h) => h.origin == ChangeOrigin.user);
  return [
    ...hits.take(kMaxComboHits - 1),
    DamageHit(
      amount: amount,
      hpAfter: rest.last.hpAfter,
      ratioAfter: rest.last.ratioAfter,
      crossesBelowZero: false,
      origin: user ? ChangeOrigin.user : ChangeOrigin.scan,
    ),
  ];
}

/// [hits] with `hpAfter` chained back from [toHp], `ratioAfter` against
/// [maxHp], and `crossesBelowZero` from the HP before each hit ([fromHp]
/// for the first).
List<DamageHit> _chain(
  List<DamageHit> hits,
  Money fromHp,
  Money toHp,
  Money maxHp,
) {
  final after = List<Money>.filled(hits.length, toHp);
  for (var i = hits.length - 2; i >= 0; i--) {
    after[i] = after[i + 1] + hits[i + 1].amount;
  }
  final zero = Money(0, toHp.currency);
  return [
    for (var i = 0; i < hits.length; i++)
      DamageHit(
        amount: hits[i].amount,
        hpAfter: after[i],
        ratioAfter: hpRatio(after[i], maxHp),
        crossesBelowZero:
            (i == 0 ? fromHp : after[i - 1]) >= zero && after[i] < zero,
        origin: hits[i].origin,
      ),
  ];
}

DamageHit _withAmount(DamageHit h, Money amount) => DamageHit(
  amount: amount,
  hpAfter: h.hpAfter,
  ratioAfter: h.ratioAfter,
  crossesBelowZero: h.crossesBelowZero,
  origin: h.origin,
);

/// One row whose contribution to a bar changed.
typedef _RowChange = ({
  Money delta,
  bool spending,
  ChangeOrigin origin,
  int createdAt,
  String id,
});

/// What one row adds to a bar: its signed counted amount, and whether that
/// came from `amount`.
typedef _Contribution = ({Money signed, bool viaAmount});

/// The rows whose contribution to the bar changed from [b] to [a], in play
/// order (`createdAt`, then id).
List<_RowChange> _rowChanges(
  BudgetView b,
  BudgetView a,
  Iterable<Transaction> ledgerBefore,
  Iterable<Transaction> ledgerAfter,
  Set<String> userEdits,
) {
  final budget = a.budget;
  final rowsBefore = {for (final t in ledgerBefore) t.id: t};
  final rowsAfter = {for (final t in ledgerAfter) t.id: t};
  final zero = Money(0, budget.currency);
  final changes = <_RowChange>[];
  for (final id in {...rowsBefore.keys, ...rowsAfter.keys}) {
    final tb = rowsBefore[id];
    final ta = rowsAfter[id];
    final cb = tb == null ? null : _contribution(tb, budget, b);
    final ca = ta == null ? null : _contribution(ta, budget, a);
    final delta = (ca?.signed ?? zero) - (cb?.signed ?? zero);
    if (delta == zero) continue;
    final row = (ta ?? tb)!;
    final spending =
        delta > zero &&
        (cb == null ||
            (ca == null && cb.signed < zero) ||
            (ca != null && cb.viaAmount && ca.viaAmount));
    final user =
        row.origin == TransactionOrigin.manual || userEdits.contains(id);
    changes.add((
      delta: delta,
      spending: spending,
      origin: user ? ChangeOrigin.user : ChangeOrigin.scan,
      createdAt: row.createdAt,
      id: id,
    ));
  }
  changes.sort((x, y) {
    final byCreated = x.createdAt.compareTo(y.createdAt);
    return byCreated != 0 ? byCreated : x.id.compareTo(y.id);
  });
  return changes;
}

/// What [t] contributes to [budget]'s bar in [view]'s period, or null.
_Contribution? _contribution(Transaction t, Budget budget, BudgetView view) {
  if (!isCounted(t) ||
      t.categoryId != budget.categoryId ||
      !view.period!.contains(t.occurredAt)) {
    return null;
  }
  final amount = countedAmount(t, budget);
  if (amount == null) return null;
  return (
    signed: switch (t.direction) {
      TransactionDirection.debit => amount,
      TransactionDirection.credit => -amount,
    },
    viaAmount: t.amount.currency == budget.currency,
  );
}
