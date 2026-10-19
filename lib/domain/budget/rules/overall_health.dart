import '../../ledger/model/transaction.dart';
import '../../time/model/clock.dart';
import '../model/budget.dart';
import '../model/budget_limit.dart';
import '../model/budget_reset.dart';
import 'budget_period.dart';
import 'hp.dart';
import 'hp_ratio.dart';
import 'max_hp.dart';
import 'net_spend.dart';

/// The overall health on Home (AD-5, AD-7): the mean [hpRatio] at [nowUtcMs]
/// over active budgets (`endedAt == null`) that have a period containing
/// [nowUtcMs], in [-1, 1].
///
/// Returns null when no budget qualifies. A budget that has not started yet
/// (for example after the clock was set back) is skipped, not counted as 0.
/// Only ratios are averaged, so budgets in different currencies never mix.
///
/// [nowUtcMs] is the instant "now"; [clock] is used only for the local time
/// zone (calendar boundaries), never for its own `nowUtcMs`.
double? overallHealth(
  Iterable<Budget> budgets, {
  required Iterable<BudgetLimit> limits,
  required Iterable<BudgetReset> resets,
  required Iterable<Transaction> ledger,
  required int periodStartDay,
  required Clock clock,
  required int nowUtcMs,
  MaxHpMemo? memo,
}) {
  var sum = 0.0;
  var count = 0;
  for (final budget in budgets) {
    if (!budget.isActive) continue;
    final period = budgetPeriodAt(
      budget,
      resets,
      nowUtcMs,
      periodStartDay: periodStartDay,
      clock: clock,
    );
    if (period == null) continue;
    final max = maxHp(
      budget,
      period,
      limits: limits,
      resets: resets,
      ledger: ledger,
      periodStartDay: periodStartDay,
      clock: clock,
      memo: memo,
    );
    sum += hpRatio(hp(max, netSpend(budget, period, ledger)), max);
    count++;
  }
  return count == 0 ? null : sum / count;
}
