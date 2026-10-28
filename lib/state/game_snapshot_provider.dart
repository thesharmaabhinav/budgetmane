import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/budget/model/budget.dart';
import '../domain/budget/model/budget_limit.dart';
import '../domain/budget/model/budget_reset.dart';
import '../domain/budget/rules/budget_period.dart';
import '../domain/game/model/game_snapshot.dart';
import '../domain/ledger/model/transaction.dart';
import '../domain/ledger/rules/counted.dart';
import '../domain/time/model/time_range.dart';
import 'budget/budget_repository_provider.dart';
import 'clock_provider.dart';
import 'clock_tick_provider.dart';
import 'settings/settings_provider.dart';
import 'transactions/transactions_provider.dart';

// A failed read of a local database is not expected to recover, so none of
// these streams is retried: the error reaches the snapshot at once.

final _countedTransactionsProvider = StreamProvider<List<Transaction>>(
  retry: (_, _) => null,
  (ref) => ref
      .watch(transactionRepositoryProvider)
      .watchAll()
      .map(
        (ledger) => [
          for (final t in ledger)
            if (isCounted(t)) t,
        ],
      ),
);

final _budgetsProvider = StreamProvider<List<Budget>>(
  retry: (_, _) => null,
  (ref) => ref.watch(budgetRepositoryProvider).watchBudgets(),
);

final _limitsProvider = StreamProvider<List<BudgetLimit>>(
  retry: (_, _) => null,
  (ref) => ref.watch(budgetRepositoryProvider).watchLimits(),
);

final _resetsProvider = StreamProvider<List<BudgetReset>>(
  retry: (_, _) => null,
  (ref) => ref.watch(budgetRepositoryProvider).watchResets(),
);

/// The single [GameSnapshot] every budget and game value derives from
/// (AD-8). This is the only place that builds one.
///
/// It re-emits on every change to the transactions, budgets, budget_limits
/// and budget_resets tables (drift watch streams), on every [settingsProvider]
/// change, and on every [clockTickProvider] tick (local midnight, app resume,
/// device time changes). Its "now" is [snapshotNowUtcMs]: the tick, moved up
/// to the latest budget write so a reset or a new budget takes effect at
/// once. It is loading until every stream has emitted, and
/// again while any of them reloads (for example after a restore invalidates
/// the database provider), so a loaded snapshot never holds rows from a
/// replaced database. It is an error as soon as any of them fails; nothing
/// is retried. Nothing derived is stored (AD-2).
final gameSnapshotProvider = Provider<AsyncValue<GameSnapshot>>((ref) {
  final transactions = ref.watch(_countedTransactionsProvider);
  final budgets = ref.watch(_budgetsProvider);
  final limits = ref.watch(_limitsProvider);
  final resets = ref.watch(_resetsProvider);
  final settings = ref.watch(settingsProvider);
  final tickUtcMs = ref.watch(clockTickProvider);
  final clock = ref.watch(clockProvider);

  for (final source in <AsyncValue<Object?>>[
    transactions,
    budgets,
    limits,
    resets,
  ]) {
    if (source.hasError) {
      return AsyncError(source.error!, source.stackTrace ?? StackTrace.empty);
    }
  }
  // A stream rebuilt after its database was swapped (AD-11 restore) is
  // loading while it still holds the old rows: never publish those.
  for (final source in <AsyncValue<Object?>>[
    transactions,
    budgets,
    limits,
    resets,
  ]) {
    if (source.isLoading) return const AsyncLoading();
  }
  final t = transactions.value;
  final b = budgets.value;
  final l = limits.value;
  final r = resets.value;
  if (t == null || b == null || l == null || r == null) {
    return const AsyncLoading();
  }

  try {
    final nowUtcMs = snapshotNowUtcMs(
      tickUtcMs,
      clock.nowUtcMs(),
      budgets: b,
      limits: l,
      resets: r,
    );
    final periods = <String, TimeRange>{};
    for (final budget in b) {
      final period = budgetPeriodAt(
        budget,
        r,
        nowUtcMs,
        periodStartDay: settings.periodStartDay,
        clock: clock,
      );
      if (period != null) periods[budget.id] = period;
    }
    return AsyncData(
      GameSnapshot(
        transactions: t,
        budgets: b,
        limits: l,
        resets: r,
        periods: periods,
        settings: settings,
        nowUtcMs: nowUtcMs,
        clock: clock,
      ),
    );
  } on Object catch (error, stackTrace) {
    return AsyncError(error, stackTrace);
  }
});

/// The snapshot's "now": the latest of [tickUtcMs] and every budget write
/// stamp (`startedAt`, `endedAt`, `effectiveFrom`, reset `at`) at or before
/// [clockNowUtcMs].
///
/// The tick moves only at local midnight, on resume and on time changes, but
/// budget writes are stamped with the real clock, so a reset or a new budget
/// is later than the tick until it next moves. A stamp after the clock, from
/// a restored backup made on a device whose clock ran ahead, is ignored, so
/// it never pulls "now" into the future. Nothing is deleted from these tables,
/// so on one database this never moves backwards while the clock does not.
int snapshotNowUtcMs(
  int tickUtcMs,
  int clockNowUtcMs, {
  required Iterable<Budget> budgets,
  required Iterable<BudgetLimit> limits,
  required Iterable<BudgetReset> resets,
}) {
  var now = tickUtcMs;
  void take(int stampUtcMs) {
    if (stampUtcMs > now && stampUtcMs <= clockNowUtcMs) now = stampUtcMs;
  }

  for (final budget in budgets) {
    take(budget.startedAt);
    final endedAt = budget.endedAt;
    if (endedAt != null) take(endedAt);
  }
  for (final limit in limits) {
    take(limit.effectiveFrom);
  }
  for (final reset in resets) {
    take(reset.at);
  }
  return now;
}
