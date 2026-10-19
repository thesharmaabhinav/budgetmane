import '../../money/model/money.dart';
import '../../time/model/time_range.dart';
import '../model/budget.dart';
import '../model/budget_limit.dart';

/// The limit that applies to [period] of [budget] (AD-6): the version of
/// [budget] with the greatest `effectiveFrom` before `period.end`.
///
/// Versions of other budgets are ignored. On equal `effectiveFrom` the one
/// later in [limits] wins, so pass them in `(effectiveFrom, rowid)` order as
/// `BudgetRepository.watchLimits` does. Returns null when no version applies.
Money? periodLimit(
  Budget budget,
  Iterable<BudgetLimit> limits,
  TimeRange period,
) {
  BudgetLimit? best;
  for (final version in limits) {
    if (version.budgetId != budget.id) continue;
    if (version.effectiveFrom >= period.endUtcMs) continue;
    if (best == null || version.effectiveFrom >= best.effectiveFrom) {
      best = version;
    }
  }
  return best?.limit;
}
