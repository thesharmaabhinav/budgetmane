// The status of a closed period and the past-periods list of Budget detail,
// built on the period game terms in `terms.dart`.

import '../../budget/model/budget.dart';
import '../../budget/model/budget_limit.dart';
import '../../budget/model/budget_reset.dart';
import '../../budget/model/past_period.dart';
import '../../budget/model/period_status.dart';
import '../../budget/rules/budget_period.dart';
import '../../budget/rules/hp.dart';
import '../../budget/rules/max_hp.dart';
import '../../budget/rules/net_spend.dart';
import '../../budget/rules/period_limit.dart';
import '../../ledger/model/transaction.dart';
import '../../money/model/money.dart';
import '../../time/model/clock.dart';
import '../../time/model/time_range.dart';
import 'terms.dart';

/// The [PeriodStatus] of [period] of [budget] at [nowUtcMs], checked in
/// order:
///
/// 1. [PeriodStatus.inGrace] when the period is not [isFinal]: its survival
///    is pending until [graceEnd] (AD-8);
/// 2. [PeriodStatus.survived] when it [isSurvived];
/// 3. [PeriodStatus.debt] when its HP (max HP with carry, minus net spend)
///    or its [survivalHp] is below 0;
/// 4. [PeriodStatus.partial] otherwise.
///
/// Precondition: [period] must be one returned by `budgetPeriodAt` for the
/// same [budget], [resets], [periodStartDay] and [clock]. [memo] is shared
/// with `maxHp` under its rules.
///
/// Throws [StateError] when a needed limit version is missing.
PeriodStatus periodStatus(
  Budget budget,
  TimeRange period, {
  required Iterable<BudgetLimit> limits,
  required Iterable<BudgetReset> resets,
  required Iterable<Transaction> ledger,
  required int periodStartDay,
  required Clock clock,
  required int nowUtcMs,
  MaxHpMemo? memo,
}) {
  if (!isFinal(period, nowUtcMs, clock)) return PeriodStatus.inGrace;
  if (isSurvived(
    budget,
    period,
    limits: limits,
    resets: resets,
    ledger: ledger,
    periodStartDay: periodStartDay,
    clock: clock,
    nowUtcMs: nowUtcMs,
  )) {
    return PeriodStatus.survived;
  }
  final zero = Money(0, budget.currency);
  final periodHp = _hpOf(
    budget,
    period,
    limits: limits,
    resets: resets,
    ledger: ledger,
    periodStartDay: periodStartDay,
    clock: clock,
    memo: memo,
  );
  if (periodHp < zero) return PeriodStatus.debt;
  final survival = survivalHp(
    budget,
    period,
    limits: limits,
    resets: resets,
    ledger: ledger,
    periodStartDay: periodStartDay,
    clock: clock,
  );
  return survival < zero ? PeriodStatus.debt : PeriodStatus.partial;
}

/// The closed periods of [budget] at [nowUtcMs], newest first.
///
/// For an active budget the walk starts at the period before the one
/// containing [nowUtcMs]; for an ended budget it starts at
/// `budgetPeriodAt(endedAt − 1)` inclusive, its final (possibly partial)
/// period. Either way it steps back through `budgetPeriodAt(start − 1)`
/// until the budget's start. Each [PastPeriod] has the period's limit, net
/// spend, HP (max HP with carry, minus net spend) and [periodStatus], judged
/// at [nowUtcMs]. Returns an empty list when an active budget's [nowUtcMs]
/// is outside its life, and when an ended budget has no period before its
/// `endedAt` (it ended at `startedAt`). Derived on read, never stored (AD-2).
///
/// Throws [StateError] when a needed limit version is missing.
List<PastPeriod> pastPeriods(
  Budget budget, {
  required Iterable<BudgetLimit> limits,
  required Iterable<BudgetReset> resets,
  required Iterable<Transaction> ledger,
  required int periodStartDay,
  required Clock clock,
  required int nowUtcMs,
  MaxHpMemo? memo,
}) {
  TimeRange? at(int utcMs) => budgetPeriodAt(
    budget,
    resets,
    utcMs,
    periodStartDay: periodStartDay,
    clock: clock,
  );
  TimeRange? before(TimeRange p) => at(p.startUtcMs - 1);

  final TimeRange? first;
  final endedAt = budget.endedAt;
  if (endedAt != null) {
    first = at(endedAt - 1);
  } else {
    final current = at(nowUtcMs);
    if (current == null) return const [];
    first = before(current);
  }

  final result = <PastPeriod>[];
  for (var p = first; p != null; p = before(p)) {
    final limit = periodLimit(budget, limits, p);
    if (limit == null) {
      throw StateError('Budget ${budget.id} has no limit for $p');
    }
    final max = maxHp(
      budget,
      p,
      limits: limits,
      resets: resets,
      ledger: ledger,
      periodStartDay: periodStartDay,
      clock: clock,
      memo: memo,
    );
    final spent = netSpend(budget, p, ledger);
    result.add(
      PastPeriod(
        period: p,
        limit: limit,
        netSpend: spent,
        hp: hp(max, spent),
        status: periodStatus(
          budget,
          p,
          limits: limits,
          resets: resets,
          ledger: ledger,
          periodStartDay: periodStartDay,
          clock: clock,
          nowUtcMs: nowUtcMs,
          memo: memo,
        ),
      ),
    );
  }
  return List.unmodifiable(result);
}

Money _hpOf(
  Budget budget,
  TimeRange period, {
  required Iterable<BudgetLimit> limits,
  required Iterable<BudgetReset> resets,
  required Iterable<Transaction> ledger,
  required int periodStartDay,
  required Clock clock,
  MaxHpMemo? memo,
}) => hp(
  maxHp(
    budget,
    period,
    limits: limits,
    resets: resets,
    ledger: ledger,
    periodStartDay: periodStartDay,
    clock: clock,
    memo: memo,
  ),
  netSpend(budget, period, ledger),
);
