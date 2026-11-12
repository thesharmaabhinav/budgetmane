/// The slug of the import fallback category, which can't be archived or
/// deleted.
const String kTransfersSlug = 'transfers';

/// The slug of the seeded Investments category, which the broker and SIP
/// keywords of `categorySlugFor` give.
const String kInvestmentsSlug = 'investments';

/// One seeded category. Names are stored data, not l10n keys.
final class CategorySeed {
  const CategorySeed(this.slug, this.name, this.iconKey, this.colorToken);

  final String slug;
  final String name;
  final String iconKey;
  final String colorToken;
}

/// Kharcha's eight categories, then BudgetMane's Investments, inserted once
/// into an empty table. Investments reuses an existing icon and the emerald
/// extra swatch, so it adds no design token. Databases created before it get
/// it through the v3 to v4 migration.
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
  CategorySeed(kInvestmentsSlug, 'Investments', 'piggyBank', 'cat-emerald'),
];
