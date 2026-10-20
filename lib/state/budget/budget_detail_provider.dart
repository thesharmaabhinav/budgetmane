import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/budget/model/budget_card_data.dart';
import '../../domain/budget/model/past_period.dart';
import '../categories/categories_provider.dart';
import '../game_snapshot_provider.dart';
import '../transactions/transactions_provider.dart';
import 'budget_views_provider.dart';

/// The first and last local dates of a period, as local [DateTime]s at
/// midnight, for `DateFormat`. Only their year, month and day are meaningful.
final class LocalDates {
  const LocalDates(this.first, this.last);

  final DateTime first;
  final DateTime last;

  @override
  bool operator ==(Object other) =>
      other is LocalDates && other.first == first && other.last == last;

  @override
  int get hashCode => Object.hash(first, last);

  @override
  String toString() => 'LocalDates($first, $last)';
}

/// One closed period with its local dates.
final class PastPeriodItem {
  const PastPeriodItem(this.period, this.dates);

  final PastPeriod period;
  final LocalDates dates;

  @override
  bool operator ==(Object other) =>
      other is PastPeriodItem && other.period == period && other.dates == dates;

  @override
  int get hashCode => Object.hash(period, dates);

  @override
  String toString() => 'PastPeriodItem($period, $dates)';
}

/// Everything Budget detail shows for one active budget with a current
/// period. Derived in memory from the game snapshot and never stored (AD-2).
final class BudgetDetail {
  const BudgetDetail({
    required this.card,
    required this.periodDates,
    required this.carriedFrom,
    required this.past,
    required this.notCounted,
  });

  /// The budget's card data, as `budgetCardsProvider` builds it.
  final BudgetCardData card;

  /// The current period's first and last local dates.
  final LocalDates periodDates;

  /// The previous period's first and last local dates when debt is carried
  /// from it, else null.
  final LocalDates? carriedFrom;

  /// The closed periods, newest first.
  final List<PastPeriodItem> past;

  /// Counted rows in the budget's category and life that need a rate to
  /// count toward it, newest first.
  final List<TransactionListItem> notCounted;

  @override
  String toString() =>
      'BudgetDetail(${card.category.name}, $periodDates, carried from '
      '$carriedFrom, ${past.length} past, ${notCounted.length} not counted)';
}

/// The [BudgetDetail] of the budget with the given id, from the
/// [gameSnapshotProvider] snapshot and the categories. Null when the budget
/// is missing, ended or has no current period. Loading and errors pass
/// through, and a rule that throws becomes an error.
final budgetDetailProvider = Provider.autoDispose
    .family<AsyncValue<BudgetDetail?>, String>((ref, budgetId) {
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
        return AsyncData(deriveBudgetDetail(s, budgetId, c));
      } on Object catch (error, stackTrace) {
        return AsyncError(error, stackTrace);
      }
    });
