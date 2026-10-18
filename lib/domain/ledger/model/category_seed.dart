/// The slug of the import fallback category, which can't be archived or
/// deleted.
const String kTransfersSlug = 'transfers';

/// One seeded category. Names are stored data, not l10n keys.
final class CategorySeed {
  const CategorySeed(this.slug, this.name, this.iconKey, this.colorToken);

  final String slug;
  final String name;
  final String iconKey;
  final String colorToken;
}

/// Kharcha's eight categories, inserted once into an empty table.
const List<CategorySeed> kCategorySeeds = [
  CategorySeed('food', 'Food & dining', 'forkKnife', 'cat-food'),
  CategorySeed('groceries', 'Groceries', 'shoppingCart', 'cat-groceries'),
  CategorySeed('travel', 'Travel', 'airplaneTilt', 'cat-travel'),
  CategorySeed('bills', 'Bills', 'receipt', 'cat-bills'),
  CategorySeed('shopping', 'Shopping', 'shoppingBag', 'cat-shopping'),
  CategorySeed('health', 'Health', 'heartbeat', 'cat-health'),
  CategorySeed(
    'entertainment',
    'Entertainment',
    'filmSlate',
    'cat-entertainment',
  ),
  CategorySeed(kTransfersSlug, 'Transfers', 'arrowsLeftRight', 'cat-transfers'),
];
