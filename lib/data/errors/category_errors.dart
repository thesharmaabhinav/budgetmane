// The causes below are wrapped in a DataError (see data_error.dart).
/// The [DataError] cause when deleting a category that a transaction or a
/// budget still references.
final class CategoryInUse implements Exception {
  const CategoryInUse(this.id);

  final String id;

  @override
  String toString() => 'CategoryInUse: $id';
}

/// The [DataError] cause when no category has [id].
final class CategoryNotFound implements Exception {
  const CategoryNotFound(this.id);

  final String id;

  @override
  String toString() => 'CategoryNotFound: $id';
}

/// The [DataError] cause when archiving a category that an active budget
/// still references ("End its budget first.").
final class CategoryHasActiveBudget implements Exception {
  const CategoryHasActiveBudget(this.id);

  final String id;

  @override
  String toString() => 'CategoryHasActiveBudget: $id';
}
