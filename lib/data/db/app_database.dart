import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import '../../domain/ledger/model/category_seed.dart';
import '../../domain/ledger/rules/merchant_key.dart';
import '../../domain/parsing/rules/parse_sms.dart';
import 'app_database.steps.dart';
import 'tables/award_unlocks.dart';
import 'tables/budget_limits.dart';
import 'tables/budget_resets.dart';
import 'tables/budgets.dart';
import 'tables/categories.dart';
import 'tables/merchant_rules.dart';
import 'tables/sender_rules.dart';
import 'tables/settings.dart';
import 'tables/transactions.dart';

part 'app_database.g.dart';

/// The BudgetMane database: the eight tables of the architecture spine, plus
/// `merchant_rules` (schema v3). Schema v4 changes no table; its migration
/// adds the Investments category to existing databases.
///
/// Every schema change bumps [schemaVersion] and goes through
/// `dart run drift_dev make-migrations` (AD-12).
@DriftDatabase(
  tables: [
    Transactions,
    Categories,
    Budgets,
    BudgetLimits,
    BudgetResets,
    SenderRules,
    Settings,
    AwardUnlocks,
    MerchantRules,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.e);

  /// Opens the on-device database file, at [databaseFile].
  factory AppDatabase.open() => AppDatabase(
    driftDatabase(
      name: _name,
      native: DriftNativeOptions(
        databasePath: () async => (await databaseFile()).path,
      ),
    ),
  );

  static const String _name = 'budgetmane';

  /// The file [AppDatabase.open] uses, the one place its path is decided:
  /// `budgetmane.sqlite` in the application documents directory (where
  /// drift_flutter kept it before). Backup restore (AD-11) works beside it.
  static Future<File> databaseFile() async {
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}${Platform.pathSeparator}$_name.sqlite');
  }

  @override
  int get schemaVersion => 4;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) => m.createAll(),
    onUpgrade: stepByStep(
      // Story 3.0: when a captured SMS arrived (AD-8 game time).
      from1To2: (m, schema) async =>
          m.addColumn(schema.transactions, schema.transactions.capturedAt),
      // Merchant memory: the categories the user picked per merchant.
      from2To3: (m, schema) async => m.createTable(schema.merchantRules),
      // Data only (the v4 schema equals v3): the seeded Investments
      // category, and the waiting review cards its keywords now match.
      from3To4: (m, schema) async {
        final investmentsId = await _ensureInvestmentsCategory();
        if (investmentsId != null) await _moveInvestmentReviews(investmentsId);
      },
    ),
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );

  /// Gives a v3 database the Investments seed (v3 to v4) and returns its id
  /// when it is unarchived, or null when review cards must not move to it.
  ///
  /// In order: an empty `categories` table is left alone (`seedIfEmpty`
  /// seeds all of [kCategorySeeds] next). A category with the `investments`
  /// slug, archived or not, is used as is. Otherwise a category whose
  /// trimmed name equals the seed's name ignoring case gets the
  /// `investments` slug, unless it is Transfers renamed, which keeps its
  /// slug and gets nothing. Otherwise the seed is inserted. No category is
  /// unarchived.
  Future<String?> _ensureInvestmentsCategory() async {
    final rows = await customSelect(
      'SELECT id, name, slug, archived_at FROM categories',
    ).get();
    if (rows.isEmpty) return null;

    String? activeId(QueryRow row) =>
        row.read<int?>('archived_at') == null ? row.read<String>('id') : null;

    for (final row in rows) {
      if (row.read<String>('slug') == kInvestmentsSlug) return activeId(row);
    }

    final seed = kCategorySeeds.firstWhere((s) => s.slug == kInvestmentsSlug);
    final seedName = seed.name.toLowerCase();
    for (final row in rows) {
      if (row.read<String>('name').trim().toLowerCase() != seedName) continue;
      if (row.read<String>('slug') == kTransfersSlug) return null;
      await customStatement('UPDATE categories SET slug = ? WHERE id = ?', [
        kInvestmentsSlug,
        row.read<String>('id'),
      ]);
      return activeId(row);
    }

    final id = const Uuid().v4();
    await customStatement(
      'INSERT INTO categories (id, name, icon_key, color_token, slug) '
      'VALUES (?, ?, ?, ?, ?)',
      [id, seed.name, seed.iconKey, seed.colorToken, seed.slug],
    );
    return id;
  }

  /// Moves to [investmentsId] every imported `review` row filed under
  /// Transfers whose merchant and raw body `categorySlugFor` now gives
  /// `investments`, unless a merchant rule exists for its merchant. `auto`,
  /// `manual` and `ignored` rows are never touched, so no total or HP
  /// changes.
  Future<void> _moveInvestmentReviews(String investmentsId) async {
    final transfers = await customSelect(
      'SELECT id FROM categories WHERE slug = ?',
      variables: [Variable.withString(kTransfersSlug)],
    ).getSingleOrNull();
    if (transfers == null) return;

    final ruleKeys = {
      for (final row in await customSelect(
        'SELECT merchant_key FROM merchant_rules',
      ).get())
        row.read<String>('merchant_key'),
    };
    final candidates = await customSelect(
      "SELECT id, merchant, raw_body FROM transactions WHERE status = 'review' "
      'AND source_hash IS NOT NULL AND category_id = ?',
      variables: [Variable.withString(transfers.read<String>('id'))],
    ).get();
    for (final row in candidates) {
      final merchant = row.read<String>('merchant');
      final body = row.read<String?>('raw_body') ?? '';
      if (categorySlugFor(merchant, body) != kInvestmentsSlug) continue;
      if (ruleKeys.contains(merchantKey(merchant))) continue;
      await customStatement(
        'UPDATE transactions SET category_id = ? WHERE id = ?',
        [investmentsId, row.read<String>('id')],
      );
    }
  }
}
