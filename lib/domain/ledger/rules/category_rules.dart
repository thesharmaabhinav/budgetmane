import '../../errors/model/category_errors.dart';
import '../model/category.dart';
import '../model/category_seed.dart';

final _nonSlugRun = RegExp(r'[^a-z0-9]+');
final _edgeDashes = RegExp(r'^-+|-+$');

/// The slug for a new category named [name], unique among [takenSlugs]
/// (every existing slug, archived and seeded ones included).
///
/// The trimmed name is lowercased, each run of characters outside
/// `[a-z0-9]` becomes `-`, and edge dashes are trimmed; an empty result is
/// `category`. A taken slug gets `-2`, `-3` and so on.
String slugFor(String name, Iterable<String> takenSlugs) {
  final taken = takenSlugs.toSet();
  var base = name
      .trim()
      .toLowerCase()
      .replaceAll(_nonSlugRun, '-')
      .replaceAll(_edgeDashes, '');
  if (base.isEmpty) base = 'category';
  if (!taken.contains(base)) return base;
  for (var n = 2; ; n++) {
    final candidate = '$base-$n';
    if (!taken.contains(candidate)) return candidate;
  }
}

/// The trimmed [name], checked against [others] (every other category,
/// archived ones included).
///
/// Throws [EmptyCategoryNameError] when blank and
/// [DuplicateCategoryNameError] when another category has the same name,
/// ignoring case.
String checkCategoryName(String name, Iterable<Category> others) {
  final trimmed = name.trim();
  if (trimmed.isEmpty) throw const EmptyCategoryNameError();
  final folded = trimmed.toLowerCase();
  if (others.any((c) => c.name.trim().toLowerCase() == folded)) {
    throw DuplicateCategoryNameError(trimmed);
  }
  return trimmed;
}

/// Throws [CategoryRemovalRefusedError] when [target] can't be archived or
/// deleted: it is `transfers`, or it is the last unarchived category in
/// [all].
void checkCanRemove(Category target, Iterable<Category> all) {
  if (target.slug == kTransfersSlug) {
    throw const CategoryRemovalRefusedError(CategoryRemovalReason.transfers);
  }
  if (target.isArchived) return;
  final othersActive = all.any((c) => c.id != target.id && !c.isArchived);
  if (!othersActive) {
    throw const CategoryRemovalRefusedError(CategoryRemovalReason.lastActive);
  }
}
