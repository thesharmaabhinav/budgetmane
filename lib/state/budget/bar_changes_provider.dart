import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/budget/model/bar_change.dart';
import '../../domain/budget/model/budget_view.dart';
import '../../domain/budget/rules/bar_changes.dart';
import '../../domain/game/model/game_snapshot.dart';
import '../game_snapshot_provider.dart';
import 'budget_views_provider.dart';

/// The ids of transactions the user edited, deleted or restored this
/// session and whose change no snapshot diff has consumed yet. Marked by
/// `TransactionsNotifier` before each write, so the change is tagged
/// [ChangeOrigin.user] even on an imported row. In memory only (AD-2).
final userLedgerEditsProvider = Provider<Set<String>>((ref) => <String>{});

/// The bar changes of one game snapshot against the one before it.
final class BarChangeBatch {
  BarChangeBatch({
    required this.seq,
    required Iterable<BarChange> changes,
    required Map<String, int> activePeriodStarts,
  }) : changes = List.unmodifiable(changes),
       activePeriodStarts = Map.unmodifiable(activePeriodStarts);

  /// 0 for the baseline, then one more per snapshot.
  final int seq;

  final List<BarChange> changes;

  /// The current period start of every active budget with a period, by
  /// budget id: a pending drop whose budget is missing here, or has another
  /// start, is stale.
  final Map<String, int> activePeriodStarts;

  @override
  String toString() =>
      'BarChangeBatch($seq, ${changes.length} changes, '
      '${activePeriodStarts.length} active)';
}

/// The [BarChangeBatch] of each new [gameSnapshotProvider] snapshot.
///
/// The previous snapshot is held in memory only, so the first snapshot, on
/// a cold start, is the baseline (seq 0, no changes) and never animates.
/// Every later snapshot publishes the next seq, even with no changes.
/// Loading and errors keep the last baseline.
final barChangesProvider = NotifierProvider<BarChangesNotifier, BarChangeBatch>(
  BarChangesNotifier.new,
);

class BarChangesNotifier extends Notifier<BarChangeBatch> {
  GameSnapshot? _snapshot;
  List<BudgetView>? _views;

  @override
  BarChangeBatch build() {
    _snapshot = null;
    _views = null;
    ref.listen(gameSnapshotProvider, (_, next) => _onSnapshot(next));
    final current = ref.read(gameSnapshotProvider);
    if (current case AsyncData(:final value)) {
      final views = _viewsOf(value);
      if (views != null) {
        _snapshot = value;
        _views = views;
        return _batch(0, const [], views);
      }
    }
    return _batch(0, const [], const []);
  }

  void _onSnapshot(AsyncValue<GameSnapshot> next) {
    if (next case AsyncData(:final value)) {
      if (identical(value, _snapshot)) return;
      final views = _viewsOf(value);
      if (views == null) return;
      final before = _snapshot;
      final beforeViews = _views;
      _snapshot = value;
      _views = views;
      if (before == null || beforeViews == null) {
        state = _batch(0, const [], views);
        return;
      }
      final edits = ref.read(userLedgerEditsProvider);
      final changes = barChanges(
        beforeViews,
        views,
        before.transactions,
        value.transactions,
        edits,
      );
      _consume(edits, before, value);
      state = _batch(state.seq + 1, changes, views);
    }
  }

  /// The views of [snapshot], or null when a rule throws.
  List<BudgetView>? _viewsOf(GameSnapshot snapshot) {
    try {
      return deriveBudgetViews(snapshot);
    } on Object {
      return null;
    }
  }

  /// Removes from [edits] the ids whose row differs between the snapshots.
  void _consume(Set<String> edits, GameSnapshot before, GameSnapshot after) {
    if (edits.isEmpty) return;
    final rowsBefore = {for (final t in before.transactions) t.id: t};
    final rowsAfter = {for (final t in after.transactions) t.id: t};
    edits.removeWhere((id) => rowsBefore[id] != rowsAfter[id]);
  }

  BarChangeBatch _batch(
    int seq,
    List<BarChange> changes,
    List<BudgetView> views,
  ) => BarChangeBatch(
    seq: seq,
    changes: changes,
    activePeriodStarts: {
      for (final v in views)
        if (v.budget.isActive && v.hasPeriod) v.budget.id: v.period!.startUtcMs,
    },
  );
}

/// [earlier] and then [later], two not-yet-played changes of one bar, as
/// one (`mergeBarChanges`). For the UI's damage queue, which reaches domain
/// rules only through `state/` (AD-1).
BarChange mergePendingBarChanges(BarChange earlier, BarChange later) =>
    mergeBarChanges(earlier, later);
