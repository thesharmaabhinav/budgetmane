import '../model/category.dart';
import '../model/category_seed.dart';
import '../model/merchant_rule.dart';
import 'merchant_key.dart';

/// The category an imported SMS lands in.
///
/// A [rules] entry whose key is `merchantKey(merchant)` wins when its
/// category is in [categories] and unarchived. Otherwise it is the
/// unarchived category whose slug is [slug], otherwise `transfers` (which
/// can't be archived, Story 1.9). With no [merchant], [rules] are not read.
///
/// Throws a [StateError] when [categories] has no `transfers` category, which
/// the seed rules out.
String resolveImportCategoryId(
  String slug,
  List<Category> categories, {
  String? merchant,
  Iterable<MerchantRule> rules = const [],
}) {
  if (merchant != null) {
    final key = merchantKey(merchant);
    for (final rule in rules) {
      if (rule.merchantKey != key) continue;
      for (final c in categories) {
        if (c.id == rule.categoryId && !c.isArchived) return c.id;
      }
    }
  }
  for (final c in categories) {
    if (c.slug == slug && !c.isArchived) return c.id;
  }
  for (final c in categories) {
    if (c.slug == kTransfersSlug) return c.id;
  }
  throw StateError('No $kTransfersSlug category');
}
