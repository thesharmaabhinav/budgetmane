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
