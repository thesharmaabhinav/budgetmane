import '../../budget/model/budget.dart';
import '../../budget/model/budget_limit.dart';
import '../../budget/model/budget_reset.dart';
import '../../ledger/model/transaction.dart';
import '../../settings/model/app_settings.dart';
import '../../time/model/clock.dart';
import '../../time/model/time_range.dart';

/// Everything the budget and game rules read, at one instant (AD-8).
///
/// Built only by `gameSnapshotProvider` in `lib/state/`; a test enforces
/// that no other code under `lib/` calls this constructor (tests may). Epic 4 extends this type and
/// never adds a second one. Every field is filled even where Epic 2 does not
/// read it. Nothing here is persisted (AD-2).
final class GameSnapshot {
  /// Copies every collection into an unmodifiable one.
  GameSnapshot({
    required Iterable<Transaction> transactions,
    required Iterable<Budget> budgets,
    required Iterable<BudgetLimit> limits,
    required Iterable<BudgetReset> resets,
    required Map<String, TimeRange> periods,
    required this.settings,
    required this.nowUtcMs,
    required this.clock,
  }) : transactions = List.unmodifiable(transactions),
       budgets = List.unmodifiable(budgets),
       limits = List.unmodifiable(limits),
       resets = List.unmodifiable(resets),
       periods = Map.unmodifiable(periods);

  /// Counted rows only (`isCounted`), as full models: `createdAt`,
  /// `capturedAt`, `origin`, `status`, `occurredAt`, amounts and category
  /// included.
  final List<Transaction> transactions;

  /// Every budget, active and ended, ordered by `startedAt`, then id.
  final List<Budget> budgets;

  /// Every limit version, in `(effectiveFrom, rowid)` order.
  final List<BudgetLimit> limits;

  /// Every reset, in `(at, rowid)` order.
  final List<BudgetReset> resets;

  /// The current period at [nowUtcMs] of each budget that has one, by
  /// budget id.
  final Map<String, TimeRange> periods;

  final AppSettings settings;

  /// "Now" for this snapshot, in UTC epoch ms: the clock tick, moved up to
  /// the latest budget write.
  final int nowUtcMs;

  /// Used only for the local time zone; "now" is [nowUtcMs].
  final Clock clock;

  @override
  String toString() =>
      'GameSnapshot(${transactions.length} transactions, '
      '${budgets.length} budgets, now $nowUtcMs)';
}
