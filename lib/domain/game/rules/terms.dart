// Game terms (AD-8), defined once here and built on the budget rules of
// Stories 2.2 and 2.3.
//
// Period terms (Story 2.4): game time, grace, finality, boundaries, survival
// and `periodStreak`. Game time is `capturedAt ?? createdAt` ([gameTime]);
// survival is judged on it, never on `occurredAt`. A period is pending until
// its [graceEnd]: it is not final, not survived and skipped by
// `periodStreak`.
//
// XP and award terms (Story 4.1): window, eligible budget, day under budget,
// day logged, `logStreak` and `isImported`. "Day logged" uses `createdAt`,
// not game time; day counts use local dates, so they are DST-safe.
//
// Window cut (Story 4.2): like survival, a window's eligibility and its
// days under budget read only rows whose game time is before the window's
// [graceEnd]. Rows created after a window's [graceEnd] never change that
// window's XP terms; they may still affect a window that is not yet final
// through carry, as any correction does. Edits to counted rows (their
// `occurredAt`, category or amount) still apply to every window.
//
// Award term (Story 4.4): [survivalHpRatio], the ratio a period closed with
// on the survival ledger, so award rules never read an amount.
//
// XP dating (Story 4.2): [isDayOver] and [loggedDayCount]. Day-under-budget
// XP for a date counts only once the date is over; day-logged XP counts
// today at once. None of these terms is defined elsewhere, and none is
// persisted (AD-2).

import '../../budget/model/budget.dart';
import '../../budget/model/budget_limit.dart';
import '../../budget/model/budget_reset.dart';
import '../../budget/rules/budget_period.dart';
import '../../budget/rules/hp_ratio.dart';
import '../../budget/rules/max_hp.dart';
import '../../budget/rules/net_spend.dart';
import '../../budget/rules/period_limit.dart';
import '../../ledger/model/transaction.dart';
import '../../ledger/model/transaction_direction.dart';
import '../../ledger/model/transaction_origin.dart';
import '../../ledger/rules/counted.dart';
import '../../money/model/money.dart';
import '../../time/model/clock.dart';
import '../../time/model/time_range.dart';
import '../../time/rules/calendar_boundaries.dart';
import '../../time/rules/local_time.dart';
import '../model/game_snapshot.dart';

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
}) => _survival(
  budget,
  period,
  limits: limits,
  resets: resets,
  ledger: ledger,
  periodStartDay: periodStartDay,
  clock: clock,
).hp;

/// The HP ratio that [period] of [budget] closed with (AD-7, AD-8):
/// `hpRatio(survivalHp, survivalMax)`, over the same grace-cut survival
/// ledger and survival max HP as [survivalHp], clamped to [-1, 1] as AD-7's
/// `hpRatio` is.
///
/// It is negative iff [survivalHp] is below 0. With a survival max HP of 0 it
/// is -1 when [survivalHp] is negative, else 0. It lets award rules read how
/// a period closed without reading an amount.
///
/// Precondition: [period] must be one returned by `budgetPeriodAt` for the
/// same [budget], [resets], [periodStartDay] and [clock].
///
/// Throws [StateError] when a needed limit version is missing.
double survivalHpRatio(
  Budget budget,
  TimeRange period, {
  required Iterable<BudgetLimit> limits,
  required Iterable<BudgetReset> resets,
  required Iterable<Transaction> ledger,
  required int periodStartDay,
  required Clock clock,
}) {
  final survival = _survival(
    budget,
    period,
    limits: limits,
    resets: resets,
    ledger: ledger,
    periodStartDay: periodStartDay,
    clock: clock,
  );
  return hpRatio(survival.hp, survival.max);
}

/// The survival max HP of [period] ([_survivalMax]) and its HP
/// (`max − netSpend`), both over the rows of [ledger] whose game time is
/// before `graceEnd(period)`. Shared by [survivalHp] and [survivalHpRatio].
///
/// Throws [StateError] when a needed limit version is missing.
({Money max, Money hp}) _survival(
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

  final survivalMax = _survivalMax(
    budget,
    period,
    limits: limits,
    resets: resets,
    ledger: survivalLedger,
    periodStartDay: periodStartDay,
    clock: clock,
  );
  return (
    max: survivalMax,
    hp: survivalMax - netSpend(budget, period, survivalLedger),
  );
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

/// The window containing [utcMs] (AD-8): from the calendar boundary at or
/// before it to the next one, the same span as [periodContaining].
///
/// Throws `InvalidPeriodStartDayError` when [periodStartDay] is outside
/// 1–31.
TimeRange window(
  int utcMs, {
  required int periodStartDay,
  required Clock clock,
}) => periodContaining(utcMs, periodStartDay, clock);

/// Whether [budget] is eligible in the window [span] (AD-8).
///
/// True iff all of these hold:
/// - it was active at `span.start`: `startedAt ≤ span.start` and `endedAt`
///   is null or after `span.start`;
/// - its period at `span.start` [startedOnBoundary], so a reset at
///   `span.start` makes it ineligible while a `startedAt` there does not;
/// - [ledger] has at least one [isCounted] debit in its category whose
///   `occurredAt` is in [span] and whose game time ([gameTime]) is before
///   `graceEnd(span)` (the window cut).
///
/// Later resets and an `endedAt` inside [span] do not change it. Nor does a
/// debit added after [span] is final, even one back-dated into it. It reads
/// no amounts or currencies.
///
/// Precondition: [span] must be one returned by [window] for the same
/// [periodStartDay] and [clock].
bool isEligible(
  Budget budget,
  TimeRange span, {
  required Iterable<BudgetReset> resets,
  required Iterable<Transaction> ledger,
  required int periodStartDay,
  required Clock clock,
}) {
  final start = span.startUtcMs;
  // Null before `startedAt` and at or after `endedAt`.
  final period = budgetPeriodAt(
    budget,
    resets,
    start,
    periodStartDay: periodStartDay,
    clock: clock,
  );
  if (period == null ||
      !startedOnBoundary(
        budget,
        resets,
        period,
        periodStartDay: periodStartDay,
        clock: clock,
      )) {
    return false;
  }
  final cutoff = graceEnd(span, clock);
  for (final t in ledger) {
    if (isCounted(t) &&
        t.direction == TransactionDirection.debit &&
        t.categoryId == budget.categoryId &&
        span.contains(t.occurredAt) &&
        gameTime(t) < cutoff) {
      return true;
    }
  }
  return false;
}

/// Whether [budget] was under budget on the local date d of [dayUtcMs]
/// (AD-8), which may be any instant on d.
///
/// With w the [window] containing d and p the budget's period at `w.start`,
/// it is false when p is null or `p.end` is before the end of d (local
/// midnight after d), so a reset or `endedAt` on or before d makes d and
/// every later day of w false. Otherwise it is true iff
/// `netSpend(p.start → end of d) × periodDays ≤ dayMaxHp × elapsedDays`,
/// where `periodDays` is the number of local dates in w, `elapsedDays` counts
/// local dates from `w.start` through d inclusive, and `dayMaxHp` is the
/// survival max HP:
/// `max(0, min(limit at p.start, periodLimit(p)) − carriedPenalty(p))`. The
/// comparison is exact integer maths, so with `dayMaxHp` 0 the day is under
/// budget iff the net spend is 0.
///
/// Both the net spend and `dayMaxHp` (its carry) read only the rows of
/// [ledger] whose game time ([gameTime]) is before `graceEnd(w)` (the window
/// cut). While w is open or in grace that is every row created so far; once
/// w is final, rows added later, such as a back-dated credit, never change
/// its days.
///
/// It does not check eligibility, so a budget reset at `w.start` still has
/// its days judged; callers combine it with [isEligible]. Nor does it check
/// whether d has ended, so today or a future day with no spend is true; XP
/// counts d only after it ends (Story 4.2).
///
/// [memo] is passed on to [carriedPenalty]; see [MaxHpMemo] for its scope.
/// Because the cut ledger differs per window, a memo is valid only for calls
/// on days of the same window w; use a fresh one for each window.
///
/// Throws [StateError] when a needed limit version is missing.
bool isDayUnderBudget(
  Budget budget,
  int dayUtcMs, {
  required Iterable<BudgetLimit> limits,
  required Iterable<BudgetReset> resets,
  required Iterable<Transaction> ledger,
  required int periodStartDay,
  required Clock clock,
  MaxHpMemo? memo,
}) {
  final w = window(dayUtcMs, periodStartDay: periodStartDay, clock: clock);
  final period = budgetPeriodAt(
    budget,
    resets,
    w.startUtcMs,
    periodStartDay: periodStartDay,
    clock: clock,
  );
  if (period == null) return false;
  final day = _localDate(dayUtcMs, clock);
  final endOfDay = localMidnightUtcMs(day.year, day.month, day.day + 1, clock);
  if (period.endUtcMs < endOfDay) return false;

  final firstDate = _localDate(w.startUtcMs, clock);
  final periodDays = _daysBetween(firstDate, _localDate(w.endUtcMs, clock));
  final elapsedDays = _daysBetween(firstDate, day) + 1;

  final cutoff = graceEnd(w, clock);
  final cutLedger = [
    for (final t in ledger)
      if (gameTime(t) < cutoff) t,
  ];
  final dayMaxHp = _survivalMax(
    budget,
    period,
    limits: limits,
    resets: resets,
    ledger: cutLedger,
    periodStartDay: periodStartDay,
    clock: clock,
    memo: memo,
  );
  final spend = netSpend(
    budget,
    TimeRange(period.startUtcMs, endOfDay),
    cutLedger,
  );
  return BigInt.from(spend.amountMinor) * BigInt.from(periodDays) <=
      BigInt.from(dayMaxHp.amountMinor) * BigInt.from(elapsedDays);
}

/// Whether the local date of [dayUtcMs] is logged (AD-8): some [isCounted]
/// row of [ledger], in any direction, has its `createdAt` on that local date.
///
/// `occurredAt`, `capturedAt` and origin are ignored, so imported and
/// auto-added rows count.
bool isDayLogged(int dayUtcMs, Iterable<Transaction> ledger, Clock clock) {
  final day = _localDate(dayUtcMs, clock);
  for (final t in ledger) {
    if (_loggedDate(t, clock) == day) return true;
  }
  return false;
}

/// The number of consecutive logged local dates ([isDayLogged]) ending today
/// or yesterday, at `snapshot.nowUtcMs` (AD-8).
///
/// The count starts at today when it is logged, else at yesterday, and walks
/// back to the first date that is not logged. Returns 0 when neither today
/// nor yesterday is logged. Derived on read, never stored (AD-2).
int logStreak(GameSnapshot snapshot) {
  final clock = snapshot.clock;
  final logged = <DateTime>{
    for (final t in snapshot.transactions) ?_loggedDate(t, clock),
  };
  var day = _localDate(snapshot.nowUtcMs, clock);
  if (!logged.contains(day)) day = _previousDate(day);
  var streak = 0;
  while (logged.contains(day)) {
    streak++;
    day = _previousDate(day);
  }
  return streak;
}

/// Whether the local date d of [dayUtcMs] is over at [nowUtcMs] (AD-8): the
/// local midnight after d is at or before [nowUtcMs].
///
/// Day-under-budget XP for d counts only once d is over, so today never earns
/// it early. DST is resolved by [localMidnightUtcMs].
bool isDayOver(int dayUtcMs, int nowUtcMs, Clock clock) {
  final day = _localDate(dayUtcMs, clock);
  return localMidnightUtcMs(day.year, day.month, day.day + 1, clock) <=
      nowUtcMs;
}

/// The number of distinct local dates logged by [ledger] ([isDayLogged]) up
/// to and including the local date of [nowUtcMs] (AD-8).
///
/// Day-logged XP counts today at once. Dates are keyed on `createdAt`, so
/// back-dating earns nothing, and deleting the last row created on a date
/// removes that date.
int loggedDayCount(Iterable<Transaction> ledger, int nowUtcMs, Clock clock) {
  final today = _localDate(nowUtcMs, clock);
  final dates = <DateTime>{
    for (final t in ledger)
      if (_loggedDate(t, clock) case final date? when !date.isAfter(today))
        date,
  };
  return dates.length;
}

/// Whether [t] was imported (AD-8): it came from an SMS or a paste.
bool isImported(Transaction t) => switch (t.origin) {
  TransactionOrigin.sms || TransactionOrigin.paste => true,
  TransactionOrigin.manual => false,
};

/// `max(0, min(limit at period.start, periodLimit(period)) − carried)`: the
/// survival max HP of [period], with carry computed over [ledger].
///
/// Throws [StateError] when a needed limit version is missing.
Money _survivalMax(
  Budget budget,
  TimeRange period, {
  required Iterable<BudgetLimit> limits,
  required Iterable<BudgetReset> resets,
  required Iterable<Transaction> ledger,
  required int periodStartDay,
  required Clock clock,
  MaxHpMemo? memo,
}) {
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
    ledger: ledger,
    periodStartDay: periodStartDay,
    clock: clock,
    memo: memo,
  );
  final zero = Money(0, budget.currency);
  final shrunk = survivalLimit - carried;
  return shrunk < zero ? zero : shrunk;
}

/// The local date of [utcMs] as UTC midnight of that date: a key that two
/// instants share iff they fall on the same local date.
DateTime _localDate(int utcMs, Clock clock) {
  final local = localWallClock(utcMs, clock);
  return DateTime.utc(local.year, local.month, local.day);
}

/// The local date that [t] logs, a key from [_localDate]: that of its
/// `createdAt` when it [isCounted], else null. The one "day logged" row test.
DateTime? _loggedDate(Transaction t, Clock clock) =>
    isCounted(t) ? _localDate(t.createdAt, clock) : null;

/// The date before [date], a key from [_localDate].
DateTime _previousDate(DateTime date) =>
    DateTime.utc(date.year, date.month, date.day - 1);

/// Whole dates from [from] to [to], both keys from [_localDate]. UTC has no
/// DST, so the difference is an exact number of days.
int _daysBetween(DateTime from, DateTime to) => to.difference(from).inDays;

bool _hasResetAt(Budget budget, Iterable<BudgetReset> resets, int utcMs) {
  for (final reset in resets) {
    if (reset.budgetId == budget.id && reset.at == utcMs) return true;
  }
  return false;
}
