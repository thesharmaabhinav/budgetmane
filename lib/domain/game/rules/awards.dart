// Award conditions (FR29, AD-8), judged on read over one GameSnapshot.
//
// Built only on the game terms in `terms.dart` and the level curve; every
// amount stays inside those terms, so this file reads only counts, dates,
// flags and ratios. Every threshold comes from `GameCatalog`. Unlocks are
// sticky: this only says which awards hold now, and the evaluator never
// revokes one that stops holding.

import '../../budget/model/budget.dart';
import '../../budget/model/budget_limit.dart';
import '../../budget/model/budget_reset.dart';
import '../../budget/rules/budget_period.dart';
import '../../ledger/model/transaction.dart';
import '../../ledger/rules/counted.dart';
import '../../time/model/clock.dart';
import '../../time/model/time_range.dart';
import '../model/catalog.dart';
import '../model/game_snapshot.dart';
import 'level.dart';
import 'terms.dart';

/// The ids of the awards whose condition holds for [snapshot] at
/// `snapshot.nowUtcMs`, with [totalXp] its total XP, in
/// `GameCatalog.awardIds` order.
///
/// - `first-log`: some transaction [isCounted].
/// - `first-budget`: some budget exists, active or ended.
/// - `first-sms`: some counted transaction [isImported].
/// - `log-streak-N`: [logStreak] is at least N.
/// - `level-N`: `level(totalXp)` is at least N.
/// - `period-streak-N`: some budget's [periodStreak] is at least N.
/// - `survivor`, `untouched`, `comeback`: each budget's periods are walked
///   newest to oldest, from its period at now (or at `endedAt − 1`) back to
///   its first, and only periods that are [isFinal] are judged:
///   - `survivor`: some period [isSurvived];
///   - `untouched`: some survived period has a [survivalHpRatio] of at least
///     `GameCatalog.untouchedMinHpRatio`;
///   - `comeback`: some survived period p has a previous period q
///     (`budgetPeriodAt(p.start − 1)`) whose [survivalHpRatio] is below 0.
/// - `full-house`: walking windows as `totalXp` does, from the window of the
///   earliest `startedAt` to the one containing now, some [isFinal] window
///   has at least `GameCatalog.fullHouseMinEligible` [isEligible] budgets
///   and every one of them has its period at the window's start
///   [isSurvived].
///
/// Survival terms read the grace-cut ledger, so a row created after a
/// period's grace never unlocks anything for that period.
///
/// Throws [ArgumentError] when [totalXp] is negative, and [StateError] when
/// a needed limit version is missing.
Set<String> eligibleAwards(GameSnapshot snapshot, int totalXp) {
  final reached = level(totalXp);
  final clock = snapshot.clock;
  final now = snapshot.nowUtcMs;
  final periodStartDay = snapshot.settings.periodStartDay;
  final inputs = [
    for (final budget in snapshot.budgets) _BudgetInputs.of(budget, snapshot),
  ];

  final held = <String>{};

  if (snapshot.transactions.any(isCounted)) held.add('first-log');
  if (snapshot.budgets.isNotEmpty) held.add('first-budget');
  if (snapshot.transactions.any((t) => isCounted(t) && isImported(t))) {
    held.add('first-sms');
  }

  final logs = logStreak(snapshot);
  for (final MapEntry(key: id, value: n)
      in GameCatalog.logStreakAwards.entries) {
    if (logs >= n) held.add(id);
  }

  for (final MapEntry(key: id, value: n) in GameCatalog.levelAwards.entries) {
    if (reached >= n) held.add(id);
  }

  var bestPeriodStreak = 0;
  var survivor = false;
  var untouched = false;
  var comeback = false;
  for (final input in inputs) {
    final streak = periodStreak(
      input.budget,
      limits: input.limits,
      resets: input.resets,
      ledger: input.ledger,
      periodStartDay: periodStartDay,
      clock: clock,
      nowUtcMs: now,
    );
    if (streak > bestPeriodStreak) bestPeriodStreak = streak;
    if (survivor && untouched && comeback) continue;
    final found = _periodAwards(
      input,
      nowUtcMs: now,
      periodStartDay: periodStartDay,
      clock: clock,
    );
    survivor |= found.survivor;
    untouched |= found.untouched;
    comeback |= found.comeback;
  }
  for (final MapEntry(key: id, value: n)
      in GameCatalog.periodStreakAwards.entries) {
    if (bestPeriodStreak >= n) held.add(id);
  }
  if (survivor) held.add('survivor');
  if (untouched) held.add('untouched');
  if (comeback) held.add('comeback');

  if (_fullHouse(
    inputs,
    nowUtcMs: now,
    periodStartDay: periodStartDay,
    clock: clock,
  )) {
    held.add('full-house');
  }

  return {
    for (final id in GameCatalog.awardIds)
      if (held.contains(id)) id,
  };
}

/// Whether one budget's final periods unlock `survivor`, `untouched` and
/// `comeback`, walking newest to oldest. Stops once all three are found.
({bool survivor, bool untouched, bool comeback}) _periodAwards(
  _BudgetInputs input, {
  required int nowUtcMs,
  required int periodStartDay,
  required Clock clock,
}) {
  final budget = input.budget;
  TimeRange? at(int utcMs) => budgetPeriodAt(
    budget,
    input.resets,
    utcMs,
    periodStartDay: periodStartDay,
    clock: clock,
  );
  double ratioOf(TimeRange p) => survivalHpRatio(
    budget,
    p,
    limits: input.limits,
    resets: input.resets,
    ledger: input.ledger,
    periodStartDay: periodStartDay,
    clock: clock,
  );

  var survivor = false;
  var untouched = false;
  var comeback = false;
  final endedAt = budget.endedAt;
  for (
    var p = at(endedAt == null ? nowUtcMs : endedAt - 1);
    p != null && !(survivor && untouched && comeback);
    p = at(p.startUtcMs - 1)
  ) {
    if (!isFinal(p, nowUtcMs, clock)) continue;
    if (!isSurvived(
      budget,
      p,
      limits: input.limits,
      resets: input.resets,
      ledger: input.ledger,
      periodStartDay: periodStartDay,
      clock: clock,
      nowUtcMs: nowUtcMs,
    )) {
      continue;
    }
    survivor = true;
    if (!untouched && ratioOf(p) >= GameCatalog.untouchedMinHpRatio) {
      untouched = true;
    }
    if (!comeback) {
      final q = at(p.startUtcMs - 1);
      if (q != null && ratioOf(q) < 0) comeback = true;
    }
  }
  return (survivor: survivor, untouched: untouched, comeback: comeback);
}

/// Whether some final window, from the one containing the earliest
/// `startedAt` to the one containing [nowUtcMs], has at least
/// `GameCatalog.fullHouseMinEligible` eligible budgets that all survived
/// their period at the window's start.
bool _fullHouse(
  List<_BudgetInputs> inputs, {
  required int nowUtcMs,
  required int periodStartDay,
  required Clock clock,
}) {
  if (inputs.length < GameCatalog.fullHouseMinEligible) return false;
  var earliest = inputs.first.budget.startedAt;
  for (final input in inputs) {
    if (input.budget.startedAt < earliest) earliest = input.budget.startedAt;
  }

  var span = window(earliest, periodStartDay: periodStartDay, clock: clock);
  // Windows are walked oldest first, so the first one that is not final
  // ends the walk: every later one is not final either.
  while (span.startUtcMs <= nowUtcMs && isFinal(span, nowUtcMs, clock)) {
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
    if (eligible.length >= GameCatalog.fullHouseMinEligible &&
        eligible.every(
          (input) => isSurvived(
            input.budget,
            // Not null: an eligible budget has a period at the window's
            // start.
            budgetPeriodAt(
              input.budget,
              input.resets,
              span.startUtcMs,
              periodStartDay: periodStartDay,
              clock: clock,
            )!,
            limits: input.limits,
            resets: input.resets,
            ledger: input.ledger,
            periodStartDay: periodStartDay,
            clock: clock,
            nowUtcMs: nowUtcMs,
          ),
        )) {
      return true;
    }
    span = window(span.endUtcMs, periodStartDay: periodStartDay, clock: clock);
  }
  return false;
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
