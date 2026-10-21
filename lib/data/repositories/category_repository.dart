import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../domain/errors/model/domain_error.dart';
import '../../domain/ledger/model/category.dart';
import '../../domain/ledger/model/category_seed.dart';
import '../../domain/ledger/rules/category_rules.dart';
import '../db/app_database.dart';
import '../errors/category_errors.dart';
import '../errors/data_error.dart';

/// The only writer of the `categories` table (AD-3).
///
/// Every check runs inside the write's `db.transaction`. Refusals are typed
/// `DomainError`s; storage failures are [DataError]s.
class CategoryRepository {
  CategoryRepository(this._db, this._uuid);

  final AppDatabase _db;
  final Uuid _uuid;

  /// Every category, archived ones included, sorted by name ignoring case.
  Stream<List<Category>> watchAll() =>
      _db.select(_db.categories).watch().map(_sorted);

  /// Every category once, archived ones included, sorted as [watchAll].
  Future<List<Category>> getAll() => _guard(_all);

  /// Inserts [kCategorySeeds] when the table is empty; otherwise does
  /// nothing.
  Future<void> seedIfEmpty() => _guard(
    () => _db.transaction(() async {
      final count = await _db.categories.count().getSingle();
      if (count > 0) return;
      await _db.batch((batch) {
        batch.insertAll(_db.categories, [
          for (final seed in kCategorySeeds)
            CategoriesCompanion.insert(
              id: _uuid.v4(),
              name: seed.name,
              iconKey: seed.iconKey,
              colorToken: seed.colorToken,
              slug: seed.slug,
            ),
        ]);
      });
    }),
  );

  /// Adds a category named [name] (trimmed) and returns it. Its slug comes
  /// from [slugFor].
  ///
  /// Throws `EmptyCategoryNameError` or `DuplicateCategoryNameError`.
  Future<Category> add({
    required String name,
    required String iconKey,
    required String colorToken,
  }) => _guard(
    () => _db.transaction(() async {
      final all = await _all();
      final checked = checkCategoryName(name, all);
      final category = Category(
        id: _uuid.v4(),
        name: checked,
        iconKey: iconKey,
        colorToken: colorToken,
        slug: slugFor(checked, all.map((c) => c.slug)),
      );
      await _db
          .into(_db.categories)
          .insert(
            CategoriesCompanion.insert(
              id: category.id,
              name: category.name,
              iconKey: category.iconKey,
              colorToken: category.colorToken,
              slug: category.slug,
            ),
          );
      return category;
    }),
  );

  /// Changes the name, icon and color of [id]; the slug stays.
  ///
  /// Throws `EmptyCategoryNameError`, `DuplicateCategoryNameError`, or a
  /// [DataError] of [CategoryNotFound].
  Future<Category> update(
    String id, {
    required String name,
    required String iconKey,
    required String colorToken,
  }) => _guard(
    () => _db.transaction(() async {
      final all = await _all();
      final target = _find(all, id);
      final checked = checkCategoryName(name, all.where((c) => c.id != id));
      final next = target.copyWith(
        name: checked,
        iconKey: iconKey,
        colorToken: colorToken,
      );
      await _write(next);
      return next;
    }),
  );

  /// Archives [id] at [atUtcMs]. An already archived category keeps its
  /// original time.
  ///
  /// Throws `CategoryRemovalRefusedError` for `transfers` or the last
  /// unarchived category, and a [DataError] of [CategoryHasActiveBudget]
  /// when an active budget references it. A refused call writes nothing.
  Future<void> archive(String id, int atUtcMs) => _guard(
    () => _db.transaction(() async {
      final all = await _all();
      final target = _find(all, id);
      if (target.isArchived) return;
      checkCanRemove(target, all);
      // Read-only: `budgets` belongs to BudgetRepository (AD-3).
      final activeBudget = await _db
          .customSelect(
            'SELECT 1 FROM budgets '
            'WHERE category_id = ? AND ended_at IS NULL LIMIT 1',
            variables: [Variable.withString(id)],
            readsFrom: {_db.budgets},
          )
          .getSingleOrNull();
      if (activeBudget != null) {
        throw DataError(CategoryHasActiveBudget(id));
      }
      await _write(target.copyWith(archivedAt: atUtcMs));
    }),
  );

  /// Clears `archivedAt` on [id].
  Future<void> restore(String id) => _guard(
    () => _db.transaction(() async {
      final target = _find(await _all(), id);
      if (!target.isArchived) return;
      await _write(target.copyWith(clearArchivedAt: true));
    }),
  );

  /// Ids of categories no transaction or budget references.
  Future<Set<String>> deletableIds() => _guard(_unreferencedIds);

  /// [deletableIds], re-emitted whenever `categories`, `transactions` or
  /// `budgets` change.
  Stream<Set<String>> watchDeletableIds() =>
      _unreferenced().watch().map((ids) => ids.toSet());

  /// Deletes [id].
  ///
  /// Throws `CategoryRemovalRefusedError` as [archive] does, and a
  /// [DataError] of [CategoryInUse] when a transaction or budget references
  /// it; the row is kept then.
  Future<void> delete(String id) => _guard(
    () => _db.transaction(() async {
      final all = await _all();
      final target = _find(all, id);
      checkCanRemove(target, all);
      if (!(await _unreferencedIds()).contains(id)) {
        throw DataError(CategoryInUse(id));
      }
      await (_db.delete(_db.categories)..where((c) => c.id.equals(id))).go();
    }),
  );

  Future<Set<String>> _unreferencedIds() async =>
      (await _unreferenced().get()).toSet();

  Selectable<String> _unreferenced() => _db
      .customSelect(
        'SELECT c.id FROM categories c '
        'WHERE NOT EXISTS '
        '(SELECT 1 FROM transactions t WHERE t.category_id = c.id) '
        'AND NOT EXISTS (SELECT 1 FROM budgets b WHERE b.category_id = c.id)',
        readsFrom: {_db.categories, _db.transactions, _db.budgets},
      )
      .map((row) => row.read<String>('id'));

  Future<List<Category>> _all() async =>
      _sorted(await _db.select(_db.categories).get());

  Category _find(List<Category> all, String id) {
    for (final c in all) {
      if (c.id == id) return c;
    }
    throw DataError(CategoryNotFound(id));
  }

  Future<void> _write(Category c) =>
      (_db.update(_db.categories)..where((r) => r.id.equals(c.id))).write(
        CategoriesCompanion(
          name: Value(c.name),
          iconKey: Value(c.iconKey),
          colorToken: Value(c.colorToken),
          archivedAt: Value(c.archivedAt),
        ),
      );

  static List<Category> _sorted(List<CategoryRow> rows) {
    final list = [for (final r in rows) _toModel(r)];
    list.sort((a, b) {
      final byName = a.name.toLowerCase().compareTo(b.name.toLowerCase());
      return byName != 0 ? byName : a.slug.compareTo(b.slug);
    });
    return list;
  }

  static Category _toModel(CategoryRow r) => Category(
    id: r.id,
    name: r.name,
    iconKey: r.iconKey,
    colorToken: r.colorToken,
    slug: r.slug,
    archivedAt: r.archivedAt,
  );

  /// Runs [body], rethrowing storage exceptions as [DataError]. Dart
  /// [Error]s (bugs) pass through unwrapped.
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
