import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../domain/budget/model/budget.dart';
import '../../domain/budget/model/budget_limit.dart';
import '../../domain/budget/model/budget_reset.dart';
import '../../domain/errors/model/domain_error.dart';
import '../../domain/money/model/money.dart';
import '../../domain/time/model/clock.dart';
import '../db/app_database.dart';
import '../errors/budget_errors.dart';
import '../errors/category_errors.dart';
import '../errors/data_error.dart';

/// The only writer of the `budgets`, `budget_limits` and `budget_resets`
/// tables (AD-3). It reads `categories` but never writes it.
///
/// Every timestamp is the injected [Clock]'s "now" at call time; no method
/// takes one. Limits and resets are insert-only, and nothing is deleted:
/// [end] sets `endedAt`. Every check runs inside the write's
/// `db.transaction`. Refusals of a value are typed `DomainError`s; refusals
/// of a row state and storage failures are [DataError]s. A refused call
/// writes nothing.
class BudgetRepository {
  BudgetRepository(this._db, this._uuid, this._clock);

  final AppDatabase _db;
  final Uuid _uuid;
  final Clock _clock;

  /// Every budget, ended ones included, ordered by `startedAt`, then id.
  Stream<List<Budget>> watchBudgets() =>
      (_db.select(_db.budgets)..orderBy([
            (b) => OrderingTerm(expression: b.startedAt),
            (b) => OrderingTerm(expression: b.id),
          ]))
          .watch()
          .map((rows) => [for (final r in rows) _toBudget(r)]);

  /// Every limit version of every budget, ordered by `effectiveFrom`, then
  /// insertion order.
  Stream<List<BudgetLimit>> watchLimits() =>
      (_db.select(_db.budgetLimits)..orderBy([
            (l) => OrderingTerm(expression: l.effectiveFrom),
            (_) => OrderingTerm(expression: _rowid),
          ]))
          .watch()
          .map((rows) => [for (final r in rows) _toLimit(r)]);

  /// Every reset of every budget, ordered by `at`, then insertion order.
  Stream<List<BudgetReset>> watchResets() =>
      (_db.select(_db.budgetResets)..orderBy([
            (r) => OrderingTerm(expression: r.at),
            (_) => OrderingTerm(expression: _rowid),
          ]))
          .watch()
          .map(
            (rows) => [
              for (final r in rows) BudgetReset(budgetId: r.budgetId, at: r.at),
            ],
          );

  /// Starts a budget on [categoryId] in [limit]'s currency, with [limit] as
  /// its first limit version, both from now.
  ///
  /// Throws `InvalidAmountError` when [limit] is not above 0, and a
  /// [DataError] of [CategoryNotFound], [CategoryArchived] or
  /// [BudgetAlreadyActive].
  Future<Budget> create({
    required String categoryId,
    required Money limit,
    required bool carryPenalty,
  }) {
    final now = _clock.nowUtcMs();
    return _guard(() async {
      final budget = Budget(
        id: _uuid.v4(),
        categoryId: categoryId,
        currency: limit.currency,
        carryPenalty: carryPenalty,
        startedAt: now,
      );
      final first = BudgetLimit(
        budgetId: budget.id,
        limit: limit,
        effectiveFrom: now,
        budgetCurrency: budget.currency,
      );
      return _db.transaction(() async {
        final categoryRow = await _db
            .customSelect(
              'SELECT archived_at FROM categories WHERE id = ?',
              variables: [Variable.withString(categoryId)],
              readsFrom: {_db.categories},
            )
            .getSingleOrNull();
        if (categoryRow == null) {
          throw DataError(CategoryNotFound(categoryId));
        }
        if (categoryRow.read<int?>('archived_at') != null) {
          throw DataError(CategoryArchived(categoryId));
        }
        final active =
            await (_db.select(_db.budgets)..where(
                  (b) => b.categoryId.equals(categoryId) & b.endedAt.isNull(),
                ))
                .get();
        if (active.isNotEmpty) {
          throw DataError(BudgetAlreadyActive(categoryId));
        }
        await _db
            .into(_db.budgets)
            .insert(
              BudgetsCompanion.insert(
                id: budget.id,
                categoryId: budget.categoryId,
                currency: budget.currency,
                carryPenalty: budget.carryPenalty,
                startedAt: budget.startedAt,
              ),
            );
        await _insertLimit(first);
        return budget;
      });
    });
  }

  /// Adds a limit version of [limit] to [budgetId] from now; earlier
  /// versions are kept.
  ///
  /// Throws `CurrencyMismatchError` when [limit] is not in the budget's
  /// currency, `InvalidAmountError` when it is not above 0, and a
  /// [DataError] of [BudgetNotFound] or [BudgetEnded]. A second version at
  /// the same millisecond fails with a [DataError] and keeps the first.
  Future<BudgetLimit> updateLimit(String budgetId, Money limit) {
    final now = _clock.nowUtcMs();
    return _guard(
      () => _db.transaction(() async {
        final budget = await _active(budgetId);
        final version = BudgetLimit(
          budgetId: budget.id,
          limit: limit,
          effectiveFrom: now,
          budgetCurrency: budget.currency,
        );
        await _insertLimit(version);
        return version;
      }),
    );
  }

  /// Resets [budgetId] now, starting a new period.
  ///
  /// Throws a [DataError] of [BudgetNotFound] or [BudgetEnded]. A second
  /// reset at the same millisecond fails with a [DataError] and keeps the
  /// first.
  Future<BudgetReset> reset(String budgetId) {
    final now = _clock.nowUtcMs();
    return _guard(
      () => _db.transaction(() async {
        final budget = await _active(budgetId);
        final reset = BudgetReset(budgetId: budget.id, at: now);
        await _db
            .into(_db.budgetResets)
            .insert(
              BudgetResetsCompanion.insert(
                budgetId: reset.budgetId,
                at: reset.at,
              ),
            );
        return reset;
      }),
    );
  }

  /// Ends [budgetId] now; its history is kept and its category can get a new
  /// budget.
  ///
  /// Throws a [DataError] of [BudgetNotFound] or [BudgetEnded].
  Future<Budget> end(String budgetId) {
    final now = _clock.nowUtcMs();
    return _guard(
      () => _db.transaction(() async {
        final budget = await _active(budgetId);
        final ended = Budget(
          id: budget.id,
          categoryId: budget.categoryId,
          currency: budget.currency,
          carryPenalty: budget.carryPenalty,
          startedAt: budget.startedAt,
          endedAt: now,
        );
        await _update(budget.id, BudgetsCompanion(endedAt: Value(now)));
        return ended;
      }),
    );
  }

  /// Turns penalty carry on or off for [budgetId].
  ///
  /// Throws a [DataError] of [BudgetNotFound] or [BudgetEnded].
  Future<Budget> setCarryPenalty(String budgetId, bool carryPenalty) => _guard(
    () => _db.transaction(() async {
      final budget = await _active(budgetId);
      final next = Budget(
        id: budget.id,
        categoryId: budget.categoryId,
        currency: budget.currency,
        carryPenalty: carryPenalty,
        startedAt: budget.startedAt,
      );
      await _update(
        budget.id,
        BudgetsCompanion(carryPenalty: Value(carryPenalty)),
      );
      return next;
    }),
  );

  static const _rowid = CustomExpression<int>('rowid');

  /// The active budget [id], or a [DataError] of [BudgetNotFound] or
  /// [BudgetEnded].
  Future<Budget> _active(String id) async {
    final row = await (_db.select(
      _db.budgets,
    )..where((b) => b.id.equals(id))).getSingleOrNull();
    if (row == null) throw DataError(BudgetNotFound(id));
    final budget = _toBudget(row);
    if (!budget.isActive) throw DataError(BudgetEnded(id));
    return budget;
  }

  Future<void> _insertLimit(BudgetLimit l) => _db
      .into(_db.budgetLimits)
      .insert(
        BudgetLimitsCompanion.insert(
          budgetId: l.budgetId,
          limitMinor: l.limit.amountMinor,
          currency: l.limit.currency,
          effectiveFrom: l.effectiveFrom,
        ),
      );

  Future<void> _update(String id, BudgetsCompanion changes) =>
      (_db.update(_db.budgets)..where((b) => b.id.equals(id))).write(changes);

  static Budget _toBudget(BudgetRow r) => Budget(
    id: r.id,
    categoryId: r.categoryId,
    currency: r.currency,
    carryPenalty: r.carryPenalty,
    startedAt: r.startedAt,
    endedAt: r.endedAt,
  );

  static BudgetLimit _toLimit(BudgetLimitRow r) => BudgetLimit(
    budgetId: r.budgetId,
    limit: Money(r.limitMinor, r.currency),
    effectiveFrom: r.effectiveFrom,
    budgetCurrency: r.currency,
  );

  /// Runs [body], rethrowing storage exceptions as [DataError]. Domain
  /// errors, [DataError]s and Dart [Error]s (bugs) pass through unwrapped.
  Future<T> _guard<T>(Future<T> Function() body) async {
    try {
      return await body();
    } on DomainError {
      rethrow;
    } on DataError {
      rethrow;
    } on Exception catch (error, stackTrace) {
      throw DataError(error, stackTrace);
    }
  }
}
