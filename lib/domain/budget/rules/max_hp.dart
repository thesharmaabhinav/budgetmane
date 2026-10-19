import '../../ledger/model/transaction.dart';
import '../../money/model/money.dart';
import '../../time/model/clock.dart';
import '../../time/model/time_range.dart';
import '../model/budget.dart';
import '../model/budget_limit.dart';
import '../model/budget_reset.dart';
import 'budget_period.dart';
import 'hp.dart';
import 'net_spend.dart';
import 'period_limit.dart';

/// Max HP per `(budgetId, period.start)`, owned by the caller.
///
/// A memo is valid for one set of inputs (one snapshot) only: reuse it across
/// calls on the same budgets, limits, resets, ledger, `periodStartDay` and
/// clock, and drop it when any of them changes. Never persisted (AD-2).
typedef MaxHpMemo = Map<(String, int), Money>;

/// The debt [budget] carries into [period] from the period before it (AD-7):
/// `max(0, −hp(Pₙ₋₁))`, in the budget's currency.
///
/// It is 0 when `carryPenalty` is off and when [period] is a stop period: the
/// budget's first period (`period.start == startedAt`) or one that began with
/// one of the budget's resets. A surplus never carries. Everything is
/// recomputed from the arguments, so ledger corrections and the current
/// `carryPenalty` apply to past periods too.
///
/// Precondition: [period] must be one returned by `budgetPeriodAt` for the
/// same [budget], [resets], [periodStartDay] and [clock]. Any other range
/// gives a wrong value and, with a [memo], stores it under that start.
///
/// Throws [StateError] when a period on the chain has no limit version.
Money carriedPenalty(
  Budget budget,
  TimeRange period, {
  required Iterable<BudgetLimit> limits,
  required Iterable<BudgetReset> resets,
  required Iterable<Transaction> ledger,
  required int periodStartDay,
  required Clock clock,
  MaxHpMemo? memo,
}) {
  final zero = Money(0, budget.currency);
  if (!budget.carryPenalty) return zero;
  final previous = _previousPeriod(
    budget,
    resets,
    period,
    periodStartDay: periodStartDay,
    clock: clock,
  );
  if (previous == null) return zero;
  final previousMaxHp = maxHp(
    budget,
    previous,
    limits: limits,
    resets: resets,
    ledger: ledger,
    periodStartDay: periodStartDay,
    clock: clock,
    memo: memo,
  );
  return _debtOf(budget, previous, previousMaxHp, ledger);
}

/// The max HP of [budget] in [period] (AD-7).
///
/// With carry off it is the period's limit. With carry on it is
/// `max(0, limit(Pₙ) − carried(Pₙ))`, where `carried(Pₙ) = max(0, −hp(Pₙ₋₁))`
/// and `hp(Pₙ₋₁) = maxHp(Pₙ₋₁) − netSpend(Pₙ₋₁)`; the chain stops at the
/// budget's first period and at any period that began with a reset.
///
/// The walk is iterative: it collects the periods back to the stop period (or
/// a [memo] hit) and then folds forward, so a long history cannot overflow the
/// stack. With a [memo], each period's max HP is computed at most once per
/// memo, and every period computed is stored in it.
///
/// Precondition: [period] must be one returned by `budgetPeriodAt` for the
/// same [budget], [resets], [periodStartDay] and [clock]. Any other range
/// gives a wrong value and, with a [memo], stores it under that start.
///
/// Throws [StateError] when a period on the chain has no limit version.
Money maxHp(
  Budget budget,
  TimeRange period, {
  required Iterable<BudgetLimit> limits,
  required Iterable<BudgetReset> resets,
  required Iterable<Transaction> ledger,
  required int periodStartDay,
  required Clock clock,
  MaxHpMemo? memo,
}) {
  if (!budget.carryPenalty) return _limitOf(budget, limits, period);

  final cached = memo?[(budget.id, period.startUtcMs)];
  if (cached != null) return cached;

  // Walk back, newest first, until a stop period or a memo hit.
  final chain = <TimeRange>[period];
  TimeRange? basePeriod;
  Money? baseMaxHp;
  var current = period;
  while (true) {
    final previous = _previousPeriod(
      budget,
      resets,
      current,
      periodStartDay: periodStartDay,
      clock: clock,
    );
    if (previous == null) break;
    final hit = memo?[(budget.id, previous.startUtcMs)];
    if (hit != null) {
      basePeriod = previous;
      baseMaxHp = hit;
      break;
    }
    chain.add(previous);
    current = previous;
  }

  // Fold forward, oldest first.
  final zero = Money(0, budget.currency);
  var previousPeriod = basePeriod;
  var previousMaxHp = baseMaxHp;
  for (final p in chain.reversed) {
    final limit = _limitOf(budget, limits, p);
    final Money result;
    if (previousPeriod == null || previousMaxHp == null) {
      result = limit;
    } else {
      final carried = _debtOf(budget, previousPeriod, previousMaxHp, ledger);
      final shrunk = limit - carried;
      result = shrunk < zero ? zero : shrunk;
    }
    memo?[(budget.id, p.startUtcMs)] = result;
    previousPeriod = p;
    previousMaxHp = result;
  }
  return previousMaxHp!;
}

/// The period before [period], or null when [period] is a stop period: the
/// budget's first period or one that began with one of its resets.
TimeRange? _previousPeriod(
  Budget budget,
  Iterable<BudgetReset> resets,
  TimeRange period, {
  required int periodStartDay,
  required Clock clock,
}) {
  final start = period.startUtcMs;
  if (start <= budget.startedAt) return null;
  for (final reset in resets) {
    if (reset.budgetId == budget.id && reset.at == start) return null;
  }
  return budgetPeriodAt(
    budget,
    resets,
    start - 1,
    periodStartDay: periodStartDay,
    clock: clock,
  );
}

/// `max(0, −hp)` of [period] given its max HP: the debt it carries forward.
Money _debtOf(
  Budget budget,
  TimeRange period,
  Money periodMaxHp,
  Iterable<Transaction> ledger,
) {
  final zero = Money(0, budget.currency);
  final periodHp = hp(periodMaxHp, netSpend(budget, period, ledger));
  return periodHp < zero ? -periodHp : zero;
}

Money _limitOf(Budget budget, Iterable<BudgetLimit> limits, TimeRange period) {
  final limit = periodLimit(budget, limits, period);
  if (limit == null) {
    throw StateError('Budget ${budget.id} has no limit for $period');
  }
  return limit;
}
