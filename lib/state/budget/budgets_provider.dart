import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/budget/model/budget.dart';
import '../../domain/budget/model/budget_card_data.dart';
import '../../domain/budget/model/budget_limit.dart';
import '../../domain/budget/model/budget_reset.dart';
import '../../domain/budget/rules/display.dart';
import '../../domain/errors/model/domain_error.dart';
import '../../domain/errors/model/invalid_amount_error.dart';
import '../../domain/errors/model/too_many_decimals_error.dart';
import '../../domain/ledger/model/category.dart';
import '../../domain/ledger/rules/category_picker_order.dart';
import '../../domain/money/model/money.dart';
import '../../domain/money/rules/parse_money.dart';
import '../categories/categories_provider.dart';
import '../game_snapshot_provider.dart';
import 'budget_repository_provider.dart';
import 'budget_views_provider.dart';

/// Thrown by [BudgetsNotifier.create], [BudgetsNotifier.parseLimit] and
/// [BudgetsNotifier.updateLimit] when the input is refused; it lists
/// every refused field. Nothing is written.
final class BudgetInputError implements Exception {
  const BudgetInputError({this.categoryMissing = false, this.limit});

  /// No category was picked.
  final bool categoryMissing;

  /// `InvalidAmountError`, `TooManyDecimalsError` or `InvalidCurrencyError`
  /// for the limit, or null when it is fine.
  final DomainError? limit;

  bool get isEmpty => !categoryMissing && limit == null;

  @override
  String toString() =>
      'BudgetInputError(categoryMissing: $categoryMissing, limit: $limit)';
}

/// Runs the budget commands. The UI creates budgets only through it.
final budgetsProvider = NotifierProvider<BudgetsNotifier, void>(
  BudgetsNotifier.new,
);

class BudgetsNotifier extends Notifier<void> {
  @override
  void build() {}

  /// Starts a budget on [categoryId] with a first limit of [amountText],
  /// parsed exactly in [currency], from now.
  ///
  /// Throws a [BudgetInputError] listing every refused field, and a
  /// `DataError` when the write is refused in storage (for example
  /// `BudgetAlreadyActive`) or fails. Either way nothing is written.
  Future<Budget> create({
    required String? categoryId,
    required String amountText,
    required String currency,
    required bool carryPenalty,
  }) async {
    Money? limit;
    DomainError? limitError;
    try {
      limit = parseMoney(amountText, currency);
    } on DomainError catch (e) {
      limitError = e;
    }
    final input = BudgetInputError(
      categoryMissing: categoryId == null,
      limit: limitError,
    );
    if (!input.isEmpty) throw input;

    try {
      return await ref
          .read(budgetRepositoryProvider)
          .create(
            categoryId: categoryId!,
            limit: limit!,
            carryPenalty: carryPenalty,
          );
    } on InvalidAmountError catch (e) {
      throw BudgetInputError(limit: e);
    } on TooManyDecimalsError catch (e) {
      throw BudgetInputError(limit: e);
    }
  }

  /// [amountText] parsed exactly as a limit in [currency].
  ///
  /// Throws a [BudgetInputError] with the refused `limit`; nothing is
  /// written.
  Money parseLimit(String amountText, String currency) {
    try {
      return parseMoney(amountText, currency);
    } on DomainError catch (e) {
      throw BudgetInputError(limit: e);
    }
  }

  /// Adds a limit version of [limit] to [budgetId] from now; past periods
  /// keep their old limit.
  ///
  /// Throws a [BudgetInputError] when [limit] is not above 0 or has too many
  /// decimals, and a `DataError` when the budget is missing or ended, or the
  /// write fails. Either way nothing is written.
  Future<BudgetLimit> updateLimit(String budgetId, Money limit) async {
    try {
      return await ref
          .read(budgetRepositoryProvider)
          .updateLimit(budgetId, limit);
    } on InvalidAmountError catch (e) {
      throw BudgetInputError(limit: e);
    } on TooManyDecimalsError catch (e) {
      throw BudgetInputError(limit: e);
    }
  }

  /// Resets [budgetId] now, starting a fresh bar. There is no back-dating.
  ///
  /// Throws a `DataError` when the budget is missing or ended, or the write
  /// fails.
  Future<BudgetReset> reset(String budgetId) =>
      ref.read(budgetRepositoryProvider).reset(budgetId);

  /// Ends [budgetId] now; its history is kept and its category is free
  /// again.
  ///
  /// Throws a `DataError` when the budget is missing or ended, or the write
  /// fails.
  Future<Budget> end(String budgetId) =>
      ref.read(budgetRepositoryProvider).end(budgetId);

  /// Turns penalty carry on or off for [budgetId]. Bars update through the
  /// game snapshot.
  ///
  /// Throws a `DataError` when the budget is missing or ended, or the write
  /// fails.
  Future<Budget> setCarryPenalty(String budgetId, bool carryPenalty) => ref
      .read(budgetRepositoryProvider)
      .setCarryPenalty(budgetId, carryPenalty);
}

/// One [BudgetCardData] per active budget with a current period, ordered by
/// category name (ignoring case), from the [gameSnapshotProvider] snapshot.
/// Ended budgets are left out. Loading and errors pass through.
final budgetCardsProvider = Provider<AsyncValue<List<BudgetCardData>>>((ref) {
  final snapshot = ref.watch(gameSnapshotProvider);
  final views = ref.watch(budgetViewsProvider);
  final categories = ref.watch(categoriesProvider);
  for (final source in <AsyncValue<Object?>>[snapshot, views, categories]) {
    if (source.hasError) {
      return AsyncError(source.error!, source.stackTrace ?? StackTrace.empty);
    }
  }
  final s = snapshot.value;
  final v = views.value;
  final c = categories.value;
  if (s == null || v == null || c == null) return const AsyncLoading();

  final byId = {for (final category in c) category.id: category};
  final cards = <BudgetCardData>[
    for (final view in v)
      if (view.budget.isActive && view.hasPeriod)
        if (byId[view.budget.categoryId] case final category?)
          BudgetCardData(
            view: view,
            category: category,
            daysLeft: daysLeftInPeriod(view.period!, s.nowUtcMs, s.clock),
            band: hpBandOf(view.hpRatio!),
          ),
  ]..sort(_byCategoryName);
  return AsyncData(List.unmodifiable(cards));
});

int _byCategoryName(BudgetCardData a, BudgetCardData b) {
  final byName = a.category.name.toLowerCase().compareTo(
    b.category.name.toLowerCase(),
  );
  return byName != 0 ? byName : a.category.id.compareTo(b.category.id);
}

/// The unarchived categories with no active budget, sorted by name: what
/// the Budget sheet's category picker offers. Loading and errors pass
/// through.
final budgetableCategoriesProvider = Provider<AsyncValue<List<Category>>>((
  ref,
) {
  final categories = ref.watch(activeCategoriesProvider);
  final snapshot = ref.watch(gameSnapshotProvider);
  for (final source in <AsyncValue<Object?>>[categories, snapshot]) {
    if (source.hasError) {
      return AsyncError(source.error!, source.stackTrace ?? StackTrace.empty);
    }
  }
  final c = categories.value;
  final s = snapshot.value;
  if (c == null || s == null) return const AsyncLoading();
  final budgeted = {
    for (final b in s.budgets)
      if (b.isActive) b.categoryId,
  };
  return AsyncData(
    List.unmodifiable([
      for (final category in c)
        if (!budgeted.contains(category.id)) category,
    ]),
  );
});

/// The categoryIds of the active budgets: what the review card's category
/// picker lists first. Loading and errors pass through.
final budgetedCategoryIdsProvider = Provider<AsyncValue<Set<String>>>((ref) {
  final snapshot = ref.watch(gameSnapshotProvider);
  if (snapshot.hasError) {
    return AsyncError(snapshot.error!, snapshot.stackTrace ?? StackTrace.empty);
  }
  final s = snapshot.value;
  if (s == null) return const AsyncLoading();
  return AsyncData(
    Set.unmodifiable({
      for (final b in s.budgets)
        if (b.isActive) b.categoryId,
    }),
  );
});

/// What the review card's category picker offers for a row whose category
/// is the argument: the unarchived categories plus that one, those with an
/// active budget first, each group sorted by name (`categoryPickerOrder`).
/// Loading and errors pass through.
final categoryPickerProvider = Provider.autoDispose
    .family<
      AsyncValue<({List<Category> budgeted, List<Category> others})>,
      String
    >((ref, currentId) {
      final categories = ref.watch(categoriesProvider);
      final budgeted = ref.watch(budgetedCategoryIdsProvider);
      for (final source in <AsyncValue<Object?>>[categories, budgeted]) {
        if (source.hasError) {
          return AsyncError(
            source.error!,
            source.stackTrace ?? StackTrace.empty,
          );
        }
      }
      final c = categories.value;
      final b = budgeted.value;
      if (c == null || b == null) return const AsyncLoading();
      return AsyncData(categoryPickerOrder(c, b, currentId));
    });
