// Total XP (FR26), derived from the ledger on read and never stored (AD-2).
//
// Built only on the game terms in `terms.dart`; every amount stays inside
// those terms, so this file reads only counts, dates and flags (AD-8). The
// numbers come from `GameCatalog`.

import '../../budget/model/budget.dart';
import '../../budget/model/budget_limit.dart';
import '../../budget/model/budget_reset.dart';
import '../../budget/rules/budget_period.dart';
import '../../budget/rules/max_hp.dart';
import '../../ledger/model/transaction.dart';
import '../../time/model/clock.dart';
import '../../time/model/time_range.dart';
import '../../time/rules/local_time.dart';
import '../model/catalog.dart';
import '../model/game_snapshot.dart';
import 'terms.dart';

/// The total XP of [snapshot] at [nowUtcMs]: the sum of the four catalog
/// sources.
///
/// - **Day logged:** `dayLoggedXp` per [loggedDayCount].
/// - **Day under budget:** for each window from the one containing the
///   earliest `startedAt` to the one containing [nowUtcMs], with E its
///   eligible budgets ([isEligible]), each local date d of it that
///   [isDayOver] adds `(dayUnderBudgetXp × u) ~/ |E|`, where u counts the
///   budgets of E for which [isDayUnderBudget] holds on d.
/// - **Period close:** once the window [isFinal], with s the budgets of E
///   whose period at the window's start [isSurvived], it adds
///   `(periodCloseXp × s) ~/ |E|`.
/// - **Clean sweep:** once the window [isFinal], `cleanSweepXp` when
///   `|E| ≥ cleanSweepMinEligible` and `s == |E|`.
///
/// A window with no eligible budget adds nothing. XP scales with the share of
/// eligible budgets, never their count, so it cannot be farmed by adding,
/// resetting or ending budgets. A window reads only rows whose game time is
/// before its `graceEnd` (the window cut in [isEligible] and
/// [isDayUnderBudget], as in [isSurvived]), so a row created after a
/// window's `graceEnd` never changes that window's XP. Such a row may still
/// affect a window that is not yet final through carry, as any correction
/// does, and edits to counted rows still apply to every window. Corrections
/// to the ledger may lower XP.
///
/// Day-under-budget XP for a date is dated to the end of that date. Period
/// close and clean sweep are dated to the first local day of the new window
/// (`window.end` of the closing window) and count only once the closing
/// window [isFinal], so nothing is granted during its grace.
///
/// [nowUtcMs] must be at or after the game time of every row in [snapshot];
/// callers normally pass `snapshot.nowUtcMs`, which is not read. It decides
/// which days are over and which windows are final, but the window terms
/// still read every row, so this is not an "as of a past instant" query.
///
/// Throws [StateError] when a needed limit version is missing.
int totalXp(GameSnapshot snapshot, int nowUtcMs) {
  final clock = snapshot.clock;
  final periodStartDay = snapshot.settings.periodStartDay;
  var xp =
      GameCatalog.dayLoggedXp *
      loggedDayCount(snapshot.transactions, nowUtcMs, clock);

  final budgets = snapshot.budgets;
  if (budgets.isEmpty) return xp;

  final inputs = [
    for (final budget in budgets) _BudgetInputs.of(budget, snapshot),
  ];
  var earliest = budgets.first.startedAt;
  for (final budget in budgets) {
    if (budget.startedAt < earliest) earliest = budget.startedAt;
  }

  var span = window(earliest, periodStartDay: periodStartDay, clock: clock);
  while (span.startUtcMs <= nowUtcMs) {
    final eligible = [
      for (final input in inputs)
        if (isEligible(
          input.budget,
          span,
          resets: input.resets,
          ledger: input.ledger,
          periodStartDay: periodStartDay,
          clock: clock,
        ))
          input,
    ];
    if (eligible.isNotEmpty) {
      xp += _dayUnderBudgetXp(
        eligible,
        span,
        nowUtcMs: nowUtcMs,
        periodStartDay: periodStartDay,
        clock: clock,
      );
      xp += _closeXp(
        eligible,
        span,
        nowUtcMs: nowUtcMs,
        periodStartDay: periodStartDay,
        clock: clock,
      );
    }
    span = window(span.endUtcMs, periodStartDay: periodStartDay, clock: clock);
  }
  return xp;
}

/// Day-under-budget XP of window [span] for its [eligible] budgets: each
/// local date of [span] that is over at [nowUtcMs] adds
/// `(dayUnderBudgetXp × u) ~/ |E|`.
///
/// Each budget gets one [MaxHpMemo] for this window only, because the
/// window cut makes the ledger [isDayUnderBudget] reads differ per window.
int _dayUnderBudgetXp(
  List<_BudgetInputs> eligible,
  TimeRange span, {
  required int nowUtcMs,
  required int periodStartDay,
  required Clock clock,
}) {
  final memos = List<MaxHpMemo>.generate(eligible.length, (_) => {});
  final first = localWallClock(span.startUtcMs, clock);
  var xp = 0;
  for (var i = 0; ; i++) {
    final day = localMidnightUtcMs(
      first.year,
      first.month,
      first.day + i,
      clock,
    );
    if (day >= span.endUtcMs || !isDayOver(day, nowUtcMs, clock)) break;
    var under = 0;
    for (var b = 0; b < eligible.length; b++) {
      final input = eligible[b];
      if (isDayUnderBudget(
        input.budget,
        day,
        limits: input.limits,
        resets: input.resets,
        ledger: input.ledger,
        periodStartDay: periodStartDay,
        clock: clock,
        memo: memos[b],
      )) {
        under++;
      }
    }
    xp += (GameCatalog.dayUnderBudgetXp * under) ~/ eligible.length;
  }
  return xp;
}

/// Period-close and clean-sweep XP of window [span] for its [eligible]
/// budgets. Both are dated to the first local day of the new window
/// (`span.end`) and count only once [span] [isFinal], so nothing is granted
/// during its grace.
int _closeXp(
  List<_BudgetInputs> eligible,
  TimeRange span, {
  required int nowUtcMs,
  required int periodStartDay,
  required Clock clock,
}) {
  if (!isFinal(span, nowUtcMs, clock)) return 0;
  var survived = 0;
  for (final input in eligible) {
    // Not null: an eligible budget has a period at the window's start.
    final period = budgetPeriodAt(
      input.budget,
      input.resets,
      span.startUtcMs,
      periodStartDay: periodStartDay,
      clock: clock,
    )!;
    if (isSurvived(
      input.budget,
      period,
      limits: input.limits,
      resets: input.resets,
      ledger: input.ledger,
      periodStartDay: periodStartDay,
      clock: clock,
      nowUtcMs: nowUtcMs,
    )) {
      survived++;
    }
  }
  var xp = (GameCatalog.periodCloseXp * survived) ~/ eligible.length;
  if (eligible.length >= GameCatalog.cleanSweepMinEligible &&
      survived == eligible.length) {
    xp += GameCatalog.cleanSweepXp;
  }
  return xp;
}

/// One budget with only the snapshot rows its terms read: the transactions
/// in its category and its own limits and resets.
///
/// Every term filters by `categoryId` and budget id, so the results are the
/// same as with the full snapshot, at a fraction of the cost.
final class _BudgetInputs {
  _BudgetInputs(this.budget, this.ledger, this.limits, this.resets);

  factory _BudgetInputs.of(Budget budget, GameSnapshot snapshot) =>
      _BudgetInputs(
        budget,
        [
          for (final t in snapshot.transactions)
            if (t.categoryId == budget.categoryId) t,
        ],
        [
          for (final l in snapshot.limits)
            if (l.budgetId == budget.id) l,
        ],
        [
          for (final r in snapshot.resets)
            if (r.budgetId == budget.id) r,
        ],
      );

  final Budget budget;
  final List<Transaction> ledger;
  final List<BudgetLimit> limits;
  final List<BudgetReset> resets;
}
