import 'domain_error.dart';

/// Thrown when a category name is empty after trimming.
final class EmptyCategoryNameError extends DomainError {
  const EmptyCategoryNameError();

  @override
  String toString() => 'EmptyCategoryNameError: the name is blank';
}

/// Thrown when a category name equals another category's name, ignoring
/// case. Archived categories count.
final class DuplicateCategoryNameError extends DomainError {
  const DuplicateCategoryNameError(this.name);

  final String name;

  @override
  String toString() => 'DuplicateCategoryNameError: "$name" is taken';
}

/// Why a category can't be archived or deleted.
enum CategoryRemovalReason {
  /// `transfers` is the import fallback and always stays.
  transfers,

  /// It is the last unarchived category.
  lastActive,
}

/// Thrown when archiving or deleting a category is refused.
final class CategoryRemovalRefusedError extends DomainError {
  const CategoryRemovalRefusedError(this.reason);

  final CategoryRemovalReason reason;

  @override
  String toString() => 'CategoryRemovalRefusedError: ${reason.name}';
}
