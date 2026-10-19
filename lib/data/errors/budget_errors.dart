// The causes below are wrapped in a DataError (see data_error.dart).
/// The [DataError] cause when no budget has [id].
final class BudgetNotFound implements Exception {
  const BudgetNotFound(this.id);

  final String id;

  @override
  String toString() => 'BudgetNotFound: $id';
}

/// The [DataError] cause when changing a budget that has already ended.
final class BudgetEnded implements Exception {
  const BudgetEnded(this.id);

  final String id;

  @override
  String toString() => 'BudgetEnded: $id';
}

/// The [DataError] cause when creating a budget for a category that already
/// has an active one.
final class BudgetAlreadyActive implements Exception {
  const BudgetAlreadyActive(this.categoryId);

  final String categoryId;

  @override
  String toString() => 'BudgetAlreadyActive: $categoryId';
}

/// The [DataError] cause when creating a budget for an archived category.
final class CategoryArchived implements Exception {
  const CategoryArchived(this.id);

  final String id;

  @override
  String toString() => 'CategoryArchived: $id';
}
