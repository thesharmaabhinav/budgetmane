import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../data/errors/category_errors.dart';
import '../../data/errors/data_error.dart';
import '../../data/repositories/category_repository.dart';
import '../../domain/errors/model/category_errors.dart';
import '../../domain/ledger/model/category.dart';
import '../../domain/ledger/rules/category_rules.dart';
import '../clock_provider.dart';
import '../database_provider.dart';

/// The [CategoryRepository] over [databaseProvider].
final categoryRepositoryProvider = Provider<CategoryRepository>(
  (ref) => CategoryRepository(ref.watch(databaseProvider), const Uuid()),
);

/// Every category, archived ones included, sorted by name. Its notifier is
/// the only way the UI changes categories.
final categoriesProvider =
    StreamNotifierProvider<CategoriesNotifier, List<Category>>(
      CategoriesNotifier.new,
    );

/// The unarchived categories, sorted by name: what pickers offer.
final activeCategoriesProvider = Provider<AsyncValue<List<Category>>>(
  (ref) => ref
      .watch(categoriesProvider)
      .whenData(
        (all) => [
          for (final c in all)
            if (!c.isArchived) c,
        ],
      ),
);

final _unreferencedCategoryIdsProvider = StreamProvider<Set<String>>(
  (ref) => ref.watch(categoryRepositoryProvider).watchDeletableIds(),
);

/// Ids of the categories the UI may offer to delete: no transaction or
/// budget references them, and [checkCanRemove] allows it.
final deletableCategoryIdsProvider = Provider<AsyncValue<Set<String>>>((ref) {
  final unreferenced = ref.watch(_unreferencedCategoryIdsProvider);
  final all = ref.watch(categoriesProvider);
  if (unreferenced.hasError) {
    return AsyncError(unreferenced.error!, unreferenced.stackTrace!);
  }
  if (all.hasError) return AsyncError(all.error!, all.stackTrace!);
  final ids = unreferenced.value;
  final categories = all.value;
  if (ids == null || categories == null) return const AsyncLoading();
  return AsyncData({
    for (final c in categories)
      if (ids.contains(c.id) && _removable(c, categories)) c.id,
  });
});

bool _removable(Category target, List<Category> all) {
  try {
    checkCanRemove(target, all);
    return true;
  } on CategoryRemovalRefusedError {
    return false;
  }
}

/// Thrown by [CategoriesNotifier.archive] when an active budget still
/// references the category ("End its budget first."). Nothing is written.
final class CategoryHasBudgetError implements Exception {
  const CategoryHasBudgetError(this.categoryId);

  final String categoryId;

  @override
  String toString() => 'CategoryHasBudgetError: $categoryId';
}

/// Streams the categories and runs every category command. Each command
/// validates and writes inside the repository's transaction; the stream then
/// re-emits, so a failed write leaves the state unchanged.
class CategoriesNotifier extends StreamNotifier<List<Category>> {
  @override
  Stream<List<Category>> build() =>
      ref.watch(categoryRepositoryProvider).watchAll();

  CategoryRepository get _repository => ref.read(categoryRepositoryProvider);

  /// Throws `EmptyCategoryNameError` or `DuplicateCategoryNameError`.
  Future<Category> add({
    required String name,
    required String iconKey,
    required String colorToken,
  }) => _repository.add(name: name, iconKey: iconKey, colorToken: colorToken);

  /// Changes the name, icon and color; the slug stays.
  Future<Category> rename(
    String id, {
    required String name,
    required String iconKey,
    required String colorToken,
  }) => _repository.update(
    id,
    name: name,
    iconKey: iconKey,
    colorToken: colorToken,
  );

  /// Archives [id] now, by [clockProvider]. Throws
  /// `CategoryRemovalRefusedError` for `transfers` or the last unarchived
  /// category, and [CategoryHasBudgetError] when an active budget references
  /// it.
  Future<void> archive(String id) async {
    try {
      await _repository.archive(id, ref.read(clockProvider).nowUtcMs());
    } on DataError catch (e) {
      if (e.cause is CategoryHasActiveBudget) {
        throw CategoryHasBudgetError(id);
      }
      rethrow;
    }
  }

  Future<void> restore(String id) => _repository.restore(id);

  /// Throws `CategoryRemovalRefusedError`, or a `DataError` when the
  /// category is in use.
  Future<void> delete(String id) => _repository.delete(id);
}
