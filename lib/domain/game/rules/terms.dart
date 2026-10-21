// Period game terms (AD-8): game time, grace, finality, boundaries, survival
// and `periodStreak`, defined once here and built on the budget rules of
// Stories 2.2 and 2.3.
//
// Game time is `capturedAt ?? createdAt` ([gameTime]); survival is judged on
// it, never on `occurredAt`. A period is pending until its [graceEnd]: it is
// not final, not survived and skipped by `periodStreak`. "Day logged" uses
// `createdAt`, not game time.
//
// Epic 4 adds to this same file: day logged, `logStreak`, window, eligible
// budget, `isImported` and XP dating. It never defines these terms elsewhere.

import '../../budget/model/budget.dart';
import '../../budget/model/budget_limit.dart';
import '../../budget/model/budget_reset.dart';
import '../../budget/rules/budget_period.dart';
import '../../budget/rules/max_hp.dart';
import '../../budget/rules/net_spend.dart';
import '../../budget/rules/period_limit.dart';
import '../../ledger/model/transaction.dart';
import '../../money/model/money.dart';
import '../../time/model/clock.dart';
import '../../time/model/time_range.dart';
import '../../time/rules/calendar_boundaries.dart';
import '../../time/rules/local_time.dart';

/// The end of [period]'s grace window (AD-8): local 00:00 three local dates
/// after the local date of `period.end`, in UTC epoch ms.
///
/// DST is resolved by [localMidnightUtcMs], so the result is local midnight
/// in whatever offset applies on that date.
int graceEnd(TimeRange period, Clock clock) {
  final endLocal = localWallClock(period.endUtcMs, clock);
  return localMidnightUtcMs(
    endLocal.year,
    endLocal.month,
    endLocal.day + 3,
    clock,
  );
}

/// Whether [period] is final at [nowUtcMs] (AD-8): its grace window has
/// closed. Until then its survival is pending. Once final, rows whose game
/// time ([gameTime]) is at or after [graceEnd] no longer count toward its
/// survival; corrections to earlier rows, carry and limit changes still
/// apply.
bool isFinal(TimeRange period, int nowUtcMs, Clock clock) =>
    nowUtcMs >= graceEnd(period, clock);

/// Whether [period] of [budget] started on a calendar boundary (AD-8).
///
/// True iff `period.start` is the start of the calendar period containing it
/// and none of the budget's [resets] is at that instant. A `startedAt` on the
/// boundary still counts as the boundary; a reset there counts as a reset.
///
/// Precondition: [period] must be one returned by `budgetPeriodAt` for the
/// same [budget], [resets], [periodStartDay] and [clock].
bool startedOnBoundary(
  Budget budget,
  Iterable<BudgetReset> resets,
  TimeRange period, {
  required int periodStartDay,
  required Clock clock,
}) {
  final start = period.startUtcMs;
  final calendar = periodContaining(start, periodStartDay, clock);
  if (start != calendar.startUtcMs) return false;
  return !_hasResetAt(budget, resets, start);
}

/// Whether [period] of [budget] ended on a calendar boundary (AD-8).
///
/// True iff `period.end` is the end of the calendar period containing
/// `period.start`, none of the budget's [resets] is at `period.end`, and
/// `endedAt` is not `period.end`. A reset or `endedAt` on a boundary instant
/// counts as what ended the period.
///
/// Precondition: [period] must be one returned by `budgetPeriodAt` for the
/// same [budget], [resets], [periodStartDay] and [clock].
bool endedOnBoundary(
  Budget budget,
  Iterable<BudgetReset> resets,
  TimeRange period, {
  required int periodStartDay,
  required Clock clock,
}) {
  final end = period.endUtcMs;
  final calendar = periodContaining(period.startUtcMs, periodStartDay, clock);
  if (end != calendar.endUtcMs) return false;
  if (budget.endedAt == end) return false;
  return !_hasResetAt(budget, resets, end);
}

/// A transaction's game time (AD-8): when it arrived, if captured from an
/// SMS, else when it was created. Never `occurredAt`.
int gameTime(Transaction t) => t.capturedAt ?? t.createdAt;

/// The HP that judges whether [period] of [budget] was survived (AD-8), in
/// the budget's currency.
///
/// `max(0, survivalLimit − carried) − netSpend`, where `survivalLimit` is the
/// lower of the limit in effect at `period.start` and the period's resolved
/// limit, and `carried` and `netSpend` are computed over the survival ledger:
/// only rows of [ledger] whose game time is before `graceEnd(period)`
/// (`gameTime(t) < graceEnd(period)`). Corrections to
/// those rows still apply, because [ledger] is read as it is now. With carry
/// off, `carried` is 0.
///
/// Precondition: [period] must be one returned by `budgetPeriodAt` for the
/// same [budget], [resets], [periodStartDay] and [clock].
///
/// Throws [StateError] when a needed limit version is missing.
Money survivalHp(
  Budget budget,
  TimeRange period, {
  required Iterable<BudgetLimit> limits,
  required Iterable<BudgetReset> resets,
  required Iterable<Transaction> ledger,
  required int periodStartDay,
  required Clock clock,
}) {
  final cutoff = graceEnd(period, clock);
  final survivalLedger = [
    for (final t in ledger)
      if (gameTime(t) < cutoff) t,
  ];

  final start = period.startUtcMs;
  final atStart = periodLimit(budget, limits, TimeRange(start, start + 1));
  final resolved = periodLimit(budget, limits, period);
  if (atStart == null || resolved == null) {
    throw StateError('Budget ${budget.id} has no limit for $period');
  }
  final survivalLimit = atStart < resolved ? atStart : resolved;

  final carried = carriedPenalty(
    budget,
    period,
    limits: limits,
    resets: resets,
    ledger: survivalLedger,
    periodStartDay: periodStartDay,
    clock: clock,
  );
  final zero = Money(0, budget.currency);
  final shrunk = survivalLimit - carried;
  final survivalMax = shrunk < zero ? zero : shrunk;
  return survivalMax - netSpend(budget, period, survivalLedger);
}

/// Whether [period] of [budget] was survived at [nowUtcMs] (AD-8).
///
/// True iff the period [isFinal], [startedOnBoundary], [endedOnBoundary] and
/// its [survivalHp] is at least 0. A period still before its [graceEnd] is
/// pending, so this is false for it.
///
/// Precondition: [period] must be one returned by `budgetPeriodAt` for the
/// same [budget], [resets], [periodStartDay] and [clock].
///
/// Throws [StateError] when a needed limit version is missing.
bool isSurvived(
  Budget budget,
  TimeRange period, {
  required Iterable<BudgetLimit> limits,
  required Iterable<BudgetReset> resets,
  required Iterable<Transaction> ledger,
  required int periodStartDay,
  required Clock clock,
  required int nowUtcMs,
}) {
  if (!isFinal(period, nowUtcMs, clock)) return false;
  if (!startedOnBoundary(
    budget,
    resets,
    period,
    periodStartDay: periodStartDay,
    clock: clock,
  )) {
    return false;
  }
  if (!endedOnBoundary(
    budget,
    resets,
    period,
    periodStartDay: periodStartDay,
    clock: clock,
  )) {
    return false;
  }
  final survival = survivalHp(
    budget,
    period,
    limits: limits,
    resets: resets,
    ledger: ledger,
    periodStartDay: periodStartDay,
    clock: clock,
  );
  return survival >= Money(0, budget.currency);
}

/// The number of consecutive survived periods of [budget] ending at its most
/// recent final period at [nowUtcMs] (AD-8).
///
/// The walk starts at the budget's latest period (the one containing
/// [nowUtcMs], or for an ended budget the one containing `endedAt − 1`),
/// skips back over pending periods (not yet [isFinal]), then counts survived
/// periods backwards. Any non-survived period, including one ended by a reset
/// or `endedAt`, ends the count, as does the start of the budget. Returns 0
/// when no final period exists. Derived on read, never stored (AD-2).
///
/// Throws [StateError] when a needed limit version is missing.
int periodStreak(
  Budget budget, {
  required Iterable<BudgetLimit> limits,
  required Iterable<BudgetReset> resets,
  required Iterable<Transaction> ledger,
  required int periodStartDay,
  required Clock clock,
  required int nowUtcMs,
}) {
  TimeRange? previous(TimeRange p) => budgetPeriodAt(
    budget,
    resets,
    p.startUtcMs - 1,
    periodStartDay: periodStartDay,
    clock: clock,
  );

  final endedAt = budget.endedAt;
  var period = budgetPeriodAt(
    budget,
    resets,
    endedAt == null ? nowUtcMs : endedAt - 1,
    periodStartDay: periodStartDay,
    clock: clock,
  );
  while (period != null && !isFinal(period, nowUtcMs, clock)) {
    period = previous(period);
  }

  var streak = 0;
  while (period != null &&
      isSurvived(
        budget,
        period,
        limits: limits,
        resets: resets,
        ledger: ledger,
        periodStartDay: periodStartDay,
        clock: clock,
        nowUtcMs: nowUtcMs,
      )) {
    streak++;
    period = previous(period);
  }
  return streak;
}

bool _hasResetAt(Budget budget, Iterable<BudgetReset> resets, int utcMs) {
  for (final reset in resets) {
    if (reset.budgetId == budget.id && reset.at == utcMs) return true;
  }
  return false;
}
