import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/budget/model/budget.dart';
import '../../domain/ledger/model/category.dart';
import '../categories/categories_provider.dart';
import '../game_snapshot_provider.dart';
import 'budget_detail_provider.dart';
import 'budget_views_provider.dart';

/// One ended budget with its category and the local dates of its life.
final class EndedBudgetItem {
  const EndedBudgetItem({
    required this.budget,
    required this.category,
    required this.life,
  });

  final Budget budget;
  final Category category;

  /// The first local date of `startedAt` and the last local date of
  /// `endedAt − 1`; [LocalDates.last] is never before [LocalDates.first].
  final LocalDates life;

  @override
  bool operator ==(Object other) =>
      other is EndedBudgetItem &&
      other.budget == budget &&
      other.category == category &&
      other.life == life;

  @override
  int get hashCode => Object.hash(budget, category, life);

  @override
  String toString() => 'EndedBudgetItem(${category.name}, $life)';
}

/// What the read-only detail of an ended budget shows. Derived in memory
/// from the game snapshot and never stored (AD-2).
final class EndedBudgetDetail {
  const EndedBudgetDetail({required this.item, required this.past});

  final EndedBudgetItem item;

  /// Its periods up to `endedAt`, newest first.
  final List<PastPeriodItem> past;

  @override
  String toString() => 'EndedBudgetDetail($item, ${past.length} past)';
}

/// Every ended budget with a known category, newest `endedAt` first, then
/// id, from the [gameSnapshotProvider] snapshot and the categories. Loading
/// and errors pass through, and a rule that throws becomes an error.
final endedBudgetsProvider = Provider<AsyncValue<List<EndedBudgetItem>>>((ref) {
  final snapshot = ref.watch(gameSnapshotProvider);
  final categories = ref.watch(categoriesProvider);
  for (final source in <AsyncValue<Object?>>[snapshot, categories]) {
    if (source.hasError) {
      return AsyncError(source.error!, source.stackTrace ?? StackTrace.empty);
    }
  }
  final s = snapshot.value;
  final c = categories.value;
  if (s == null || c == null) return const AsyncLoading();
  try {
    return AsyncData(deriveEndedBudgets(s, c));
  } on Object catch (error, stackTrace) {
    return AsyncError(error, stackTrace);
  }
});

/// The [EndedBudgetDetail] of the budget with the given id. Null when the
/// budget is missing, active or its category is unknown. Loading and errors
/// pass through, and a rule that throws becomes an error.
final endedBudgetDetailProvider = Provider.autoDispose
    .family<AsyncValue<EndedBudgetDetail?>, String>((ref, budgetId) {
      final snapshot = ref.watch(gameSnapshotProvider);
      final categories = ref.watch(categoriesProvider);
      for (final source in <AsyncValue<Object?>>[snapshot, categories]) {
        if (source.hasError) {
          return AsyncError(
            source.error!,
            source.stackTrace ?? StackTrace.empty,
          );
        }
      }
      final s = snapshot.value;
      final c = categories.value;
      if (s == null || c == null) return const AsyncLoading();
      try {
        return AsyncData(deriveEndedBudgetDetail(s, budgetId, c));
      } on Object catch (error, stackTrace) {
        return AsyncError(error, stackTrace);
      }
    });
