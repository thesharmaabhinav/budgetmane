import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:path_provider/path_provider.dart';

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
/// `merchant_rules` (schema v3).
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
  int get schemaVersion => 3;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) => m.createAll(),
    onUpgrade: stepByStep(
      // Story 3.0: when a captured SMS arrived (AD-8 game time).
      from1To2: (m, schema) async =>
          m.addColumn(schema.transactions, schema.transactions.capturedAt),
      // Merchant memory: the categories the user picked per merchant.
      from2To3: (m, schema) async => m.createTable(schema.merchantRules),
    ),
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );
}
