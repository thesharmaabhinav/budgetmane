import 'dart:math';

import '../../errors/model/invalid_period_start_day_error.dart';
import '../../time/model/clock.dart';
import '../../time/model/time_range.dart';
import '../../time/rules/calendar_boundaries.dart';
import '../model/budget.dart';
import '../model/budget_reset.dart';

/// The period of [budget] containing the instant [utcMs] (AD-6), half-open.
///
/// It starts at the latest of the calendar boundary at or before [utcMs], the
/// latest of the budget's resets at or before [utcMs], and `startedAt`. It
/// ends at the earliest of the next calendar boundary, the earliest of the
/// budget's resets after [utcMs], and `endedAt`. Resets of other budgets are
/// ignored, and their order does not matter.
///
/// Returns null when [utcMs] is before `startedAt` or at or after `endedAt`.
/// Throws [InvalidPeriodStartDayError], even outside the budget's life, when [periodStartDay] is outside 1–31.
TimeRange? budgetPeriodAt(
  Budget budget,
  Iterable<BudgetReset> resets,
  int utcMs, {
  required int periodStartDay,
  required Clock clock,
}) {
  if (periodStartDay < 1 || periodStartDay > 31) {
    throw InvalidPeriodStartDayError(periodStartDay);
  }
  final endedAt = budget.endedAt;
  if (utcMs < budget.startedAt || (endedAt != null && utcMs >= endedAt)) {
    return null;
  }
  final calendar = periodContaining(utcMs, periodStartDay, clock);
  var start = max(calendar.startUtcMs, budget.startedAt);
  var end = endedAt == null
      ? calendar.endUtcMs
      : min(calendar.endUtcMs, endedAt);
  for (final reset in resets) {
    if (reset.budgetId != budget.id) continue;
    if (reset.at <= utcMs) {
      start = max(start, reset.at);
    } else {
      end = min(end, reset.at);
    }
  }
  return TimeRange(start, end);
}
