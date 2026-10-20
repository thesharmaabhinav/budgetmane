import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/budget/model/budget.dart';
import '../../domain/budget/model/budget_limit.dart';
import '../../domain/budget/model/budget_reset.dart';
import '../../domain/budget/model/budget_card_data.dart';
import '../../domain/budget/model/budget_view.dart';
import '../../domain/budget/rules/budget_period.dart';
import '../../domain/budget/rules/display.dart';
import '../../domain/budget/rules/hp.dart';
import '../../domain/budget/rules/hp_ratio.dart';
import '../../domain/budget/rules/max_hp.dart';
import '../../domain/budget/rules/net_spend.dart';
import '../../domain/budget/rules/overall_health.dart';
import '../../domain/budget/rules/period_limit.dart';
import '../../domain/game/model/game_snapshot.dart';
import '../../domain/game/rules/period_status.dart';
import '../../domain/game/rules/terms.dart';
import '../../domain/ledger/model/category.dart';
import '../../domain/ledger/model/transaction.dart';
import '../../domain/time/model/clock.dart';
import '../../domain/time/model/time_range.dart';
import '../../domain/time/rules/local_time.dart';
import '../game_snapshot_provider.dart';
import '../transactions/transactions_provider.dart';
import 'budget_detail_provider.dart';
import 'ended_budgets_provider.dart';

/// One [BudgetView] per budget of the [gameSnapshotProvider] snapshot, in
/// the snapshot's budget order, active and ended. Loading and errors pass
/// through, and a rule that throws becomes an error.
final budgetViewsProvider = Provider<AsyncValue<List<BudgetView>>>(
  (ref) => ref.watch(gameSnapshotProvider).whenData(deriveBudgetViews),
);

/// The mean `hpRatio` over active budgets with a current period, or null
/// when there are none (`overallHealth`), for the [gameSnapshotProvider]
/// snapshot.
final overallHealthProvider = Provider<AsyncValue<double?>>(
  (ref) => ref.watch(gameSnapshotProvider).whenData(deriveOverallHealth),
);

/// The [BudgetView]s of [snapshot]. Derived in memory and never stored
/// (AD-2); repeated calls on the same snapshot share one [MaxHpMemo].
List<BudgetView> deriveBudgetViews(GameSnapshot snapshot) {
  final index = _indexOf(snapshot);
  return List.unmodifiable([
    for (final budget in snapshot.budgets) _viewOf(snapshot, index, budget),
  ]);
}

/// The overall health of [snapshot] (`overallHealth`), sharing the
/// snapshot's [MaxHpMemo] with [deriveBudgetViews]. Budgets with no limit
/// version yet (see [deriveBudgetViews]) are left out.
double? deriveOverallHealth(GameSnapshot snapshot) {
  final index = _indexOf(snapshot);
  return overallHealth(
    [
      for (final b in snapshot.budgets)
        if (index.limitsByBudget.containsKey(b.id)) b,
    ],
    limits: snapshot.limits,
    resets: snapshot.resets,
    ledger: snapshot.transactions,
    periodStartDay: snapshot.settings.periodStartDay,
    clock: snapshot.clock,
    nowUtcMs: snapshot.nowUtcMs,
    memo: index.memo,
  );
}

/// The [BudgetDetail] of the budget [budgetId] in [snapshot], with its
/// category from [categories], sharing the snapshot's [MaxHpMemo] with
/// [deriveBudgetViews]. Null when the budget is missing, ended, has no
/// current period or its category is unknown. Local dates come from
/// `localWallClock`. Derived in memory and never stored (AD-2).
///
/// Throws [StateError] when a needed limit version is missing.
BudgetDetail? deriveBudgetDetail(
  GameSnapshot snapshot,
  String budgetId,
  Iterable<Category> categories,
) {
  final b = snapshot.budgets.where((b) => b.id == budgetId).firstOrNull;
  if (b == null || !b.isActive) return null;
  final category = categories.where((c) => c.id == b.categoryId).firstOrNull;
  if (category == null) return null;

  final index = _indexOf(snapshot);
  final view = _viewOf(snapshot, index, b);
  final period = view.period;
  if (period == null) return null;

  final ledger = index.ledgerByCategory[b.categoryId] ?? const <Transaction>[];
  final limits = index.limitsByBudget[b.id] ?? const <BudgetLimit>[];
  final resets = index.resetsByBudget[b.id] ?? const <BudgetReset>[];
  final periodStartDay = snapshot.settings.periodStartDay;
  final clock = snapshot.clock;

  final card = BudgetCardData(
    view: view,
    category: category,
    daysLeft: daysLeftInPeriod(period, snapshot.nowUtcMs, clock),
    band: hpBandOf(view.hpRatio!),
  );

  LocalDates? carriedFrom;
  if ((view.carried?.amountMinor ?? 0) > 0) {
    final previous = budgetPeriodAt(
      b,
      resets,
      period.startUtcMs - 1,
      periodStartDay: periodStartDay,
      clock: clock,
    );
    if (previous != null) carriedFrom = _localDates(previous, clock);
  }

  final past = pastPeriods(
    b,
    limits: limits,
    resets: resets,
    ledger: ledger,
    periodStartDay: periodStartDay,
    clock: clock,
    nowUtcMs: snapshot.nowUtcMs,
    memo: index.memo,
  );

  final endedAt = b.endedAt;
  final notCounted = [
    for (final t in ledger)
      if (needsRate(t, b) &&
          b.startedAt <= t.occurredAt &&
          (endedAt == null || t.occurredAt < endedAt))
        t,
  ]..sort(_newestFirst);

  return BudgetDetail(
    card: card,
    periodDates: _localDates(period, clock),
    carriedFrom: carriedFrom,
    past: List.unmodifiable([
      for (final p in past) PastPeriodItem(p, _localDates(p.period, clock)),
    ]),
    notCounted: List.unmodifiable([
      for (final t in notCounted)
        TransactionListItem(t, localWallClock(t.occurredAt, clock)),
    ]),
  );
}

/// The [EndedBudgetItem]s of [snapshot]: every ended budget whose category
/// is in [categories], newest `endedAt` first, then id. Local dates come
/// from `localWallClock`. Derived in memory and never stored (AD-2).
List<EndedBudgetItem> deriveEndedBudgets(
  GameSnapshot snapshot,
  Iterable<Category> categories,
) {
  final byId = {for (final c in categories) c.id: c};
  final items = <EndedBudgetItem>[
    for (final b in snapshot.budgets)
      if (!b.isActive)
        if (byId[b.categoryId] case final category?)
          _endedItem(b, category, snapshot.clock),
  ]..sort(_newestEndedFirst);
  return List.unmodifiable(items);
}

/// The [EndedBudgetDetail] of the budget [budgetId] in [snapshot], with its
/// category from [categories] and its periods up to `endedAt` (newest
/// first), sharing the snapshot's [MaxHpMemo] with [deriveBudgetViews]. Null
/// when the budget is missing, active or its category is unknown. Derived in
/// memory and never stored (AD-2).
///
/// Throws [StateError] when a needed limit version is missing.
EndedBudgetDetail? deriveEndedBudgetDetail(
  GameSnapshot snapshot,
  String budgetId,
  Iterable<Category> categories,
) {
  final b = snapshot.budgets.where((b) => b.id == budgetId).firstOrNull;
  if (b == null || b.isActive) return null;
  final category = categories.where((c) => c.id == b.categoryId).firstOrNull;
  if (category == null) return null;

  final index = _indexOf(snapshot);
  final clock = snapshot.clock;
  final past = pastPeriods(
    b,
    limits: index.limitsByBudget[b.id] ?? const <BudgetLimit>[],
    resets: index.resetsByBudget[b.id] ?? const <BudgetReset>[],
    ledger: index.ledgerByCategory[b.categoryId] ?? const <Transaction>[],
    periodStartDay: snapshot.settings.periodStartDay,
    clock: clock,
    nowUtcMs: snapshot.nowUtcMs,
    memo: index.memo,
  );
  return EndedBudgetDetail(
    item: _endedItem(b, category, clock),
    past: List.unmodifiable([
      for (final p in past) PastPeriodItem(p, _localDates(p.period, clock)),
    ]),
  );
}

EndedBudgetItem _endedItem(Budget b, Category category, Clock clock) {
  final first = _localDate(b.startedAt, clock);
  final last = _localDate(b.endedAt! - 1, clock);
  return EndedBudgetItem(
    budget: b,
    category: category,
    life: LocalDates(first, last.isBefore(first) ? first : last),
  );
}

/// Newest `endedAt` first, then id.
int _newestEndedFirst(EndedBudgetItem a, EndedBudgetItem b) {
  final byEnded = b.budget.endedAt!.compareTo(a.budget.endedAt!);
  return byEnded != 0 ? byEnded : a.budget.id.compareTo(b.budget.id);
}

/// The local date of [utcMs], as a local [DateTime] at midnight.
DateTime _localDate(int utcMs, Clock clock) {
  final wall = localWallClock(utcMs, clock);
  return DateTime(wall.year, wall.month, wall.day);
}

/// The first and last local dates of [period].
LocalDates _localDates(TimeRange period, Clock clock) => LocalDates(
  _localDate(period.startUtcMs, clock),
  _localDate(period.endUtcMs - 1, clock),
);

/// Newest `occurredAt` first, then newest `createdAt`, then id.
int _newestFirst(Transaction a, Transaction b) {
  final byOccurred = b.occurredAt.compareTo(a.occurredAt);
  if (byOccurred != 0) return byOccurred;
  final byCreated = b.createdAt.compareTo(a.createdAt);
  return byCreated != 0 ? byCreated : a.id.compareTo(b.id);
}

BudgetView _viewOf(GameSnapshot snapshot, _SnapshotIndex index, Budget b) {
  // Each rule ignores rows, limits and resets of other budgets and
  // categories, so handing it only this budget's share gives the same
  // result faster.
  final ledger = index.ledgerByCategory[b.categoryId] ?? const <Transaction>[];
  final limits = index.limitsByBudget[b.id] ?? const <BudgetLimit>[];
  final resets = index.resetsByBudget[b.id] ?? const <BudgetReset>[];
  final periodStartDay = snapshot.settings.periodStartDay;
  final clock = snapshot.clock;

  // Right after `create`, the budgets stream can arrive before the limits
  // stream. A budget with no limit version yet has no current period.
  if (limits.isEmpty) return BudgetView(budget: b, periodStreak: 0);

  final streak = periodStreak(
    b,
    limits: limits,
    resets: resets,
    ledger: ledger,
    periodStartDay: periodStartDay,
    clock: clock,
    nowUtcMs: snapshot.nowUtcMs,
  );
  final period = snapshot.periods[b.id];
  if (!b.isActive || period == null) {
    return BudgetView(budget: b, periodStreak: streak);
  }

  final limit = periodLimit(b, limits, period);
  if (limit == null) {
    throw StateError('Budget ${b.id} has no limit for $period');
  }
  final max = maxHp(
    b,
    period,
    limits: limits,
    resets: resets,
    ledger: ledger,
    periodStartDay: periodStartDay,
    clock: clock,
    memo: index.memo,
  );
  final carried = carriedPenalty(
    b,
    period,
    limits: limits,
    resets: resets,
    ledger: ledger,
    periodStartDay: periodStartDay,
    clock: clock,
    memo: index.memo,
  );
  final spent = netSpend(b, period, ledger);
  final health = hp(max, spent);
  return BudgetView(
    budget: b,
    period: period,
    limit: limit,
    maxHp: max,
    netSpend: spent,
    hp: health,
    hpRatio: hpRatio(health, max),
    carried: carried,
    periodStreak: streak,
  );
}

/// Per-snapshot groupings and the snapshot's one [MaxHpMemo], built once and
/// dropped with the snapshot.
final class _SnapshotIndex {
  _SnapshotIndex(GameSnapshot snapshot)
    : ledgerByCategory = _groupBy(snapshot.transactions, (t) => t.categoryId),
      limitsByBudget = _groupBy(snapshot.limits, (l) => l.budgetId),
      resetsByBudget = _groupBy(snapshot.resets, (r) => r.budgetId);

  final Map<String, List<Transaction>> ledgerByCategory;

  /// In the snapshot's `(effectiveFrom, rowid)` order, which `periodLimit`
  /// relies on for ties.
  final Map<String, List<BudgetLimit>> limitsByBudget;
  final Map<String, List<BudgetReset>> resetsByBudget;
  final MaxHpMemo memo = {};
}

final Expando<_SnapshotIndex> _indexes = Expando('snapshot index');

_SnapshotIndex _indexOf(GameSnapshot snapshot) =>
    _indexes[snapshot] ??= _SnapshotIndex(snapshot);

/// Groups [items] by [key], keeping their order within each group.
Map<String, List<T>> _groupBy<T>(Iterable<T> items, String Function(T) key) {
  final groups = <String, List<T>>{};
  for (final item in items) {
    (groups[key(item)] ??= <T>[]).add(item);
  }
  return groups;
}
