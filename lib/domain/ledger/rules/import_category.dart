import '../model/category.dart';
import '../model/category_seed.dart';

/// The category an imported SMS lands in: the unarchived category whose slug
/// is [slug], otherwise `transfers` (which can't be archived, Story 1.9).
///
/// Throws a [StateError] when [categories] has no `transfers` category, which
/// the seed rules out.
String resolveImportCategoryId(String slug, List<Category> categories) {
  for (final c in categories) {
    if (c.slug == slug && !c.isArchived) return c.id;
  }
  for (final c in categories) {
    if (c.slug == kTransfersSlug) return c.id;
  }
  throw StateError('No $kTransfersSlug category');
}
