import '../model/category.dart';

/// What a review card's category picker offers, in order: the unarchived
/// categories of [all] plus [currentId]'s category even when archived, split
/// into those in [budgetedIds] (an active budget references them) and the
/// rest. Each group is sorted by case-insensitive name, then id.
({List<Category> budgeted, List<Category> others}) categoryPickerOrder(
  Iterable<Category> all,
  Set<String> budgetedIds,
  String currentId,
) {
  final budgeted = <Category>[];
  final others = <Category>[];
  for (final c in all) {
    if (c.isArchived && c.id != currentId) continue;
    (budgetedIds.contains(c.id) ? budgeted : others).add(c);
  }
  budgeted.sort(_byName);
  others.sort(_byName);
  return (
    budgeted: List.unmodifiable(budgeted),
    others: List.unmodifiable(others),
  );
}

int _byName(Category a, Category b) {
  final byName = a.name.toLowerCase().compareTo(b.name.toLowerCase());
  return byName != 0 ? byName : a.id.compareTo(b.id);
}
