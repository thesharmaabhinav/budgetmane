import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import 'app_database.steps.dart';
import 'tables/award_unlocks.dart';
import 'tables/budget_limits.dart';
import 'tables/budget_resets.dart';
import 'tables/budgets.dart';
import 'tables/categories.dart';
import 'tables/sender_rules.dart';
import 'tables/settings.dart';
import 'tables/transactions.dart';

part 'app_database.g.dart';

/// The BudgetMane database: the eight tables of the architecture spine.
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
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.e);

  /// Opens the on-device database file.
  factory AppDatabase.open() => AppDatabase(driftDatabase(name: 'budgetmane'));

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) => m.createAll(),
    onUpgrade: stepByStep(
      // Story 3.0: when a captured SMS arrived (AD-8 game time).
      from1To2: (m, schema) async =>
          m.addColumn(schema.transactions, schema.transactions.capturedAt),
    ),
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );
}
