// dart format width=80
// ignore_for_file: unused_local_variable, unused_import
import 'package:drift/drift.dart';
import 'package:drift_dev/api/migrations_native.dart';
import 'package:budgetmane/data/db/app_database.dart';
import 'package:flutter_test/flutter_test.dart';

import 'generated/schema.dart';

import 'generated/schema_v1.dart' as v1;
import 'generated/schema_v2.dart' as v2;
import 'generated/schema_v3.dart' as v3;

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late SchemaVerifier verifier;

  setUpAll(() {
    verifier = SchemaVerifier(GeneratedHelper());
  });

  group('simple database migrations', () {
    // These simple tests verify all possible schema updates with a simple (no
    // data) migration. This is a quick way to ensure that written database
    // migrations properly alter the schema.
    const versions = GeneratedHelper.versions;
    for (final (i, fromVersion) in versions.indexed) {
      group('from $fromVersion', () {
        for (final toVersion in versions.skip(i + 1)) {
          test('to $toVersion', () async {
            final schema = await verifier.schemaAt(fromVersion);
            final db = AppDatabase(schema.newConnection());
            await verifier.migrateAndValidate(db, toVersion);
            await db.close();
          });
        }
      });
    }
  });

  // The following template shows how to write tests ensuring your migrations
  // preserve existing data.
  // Testing this can be useful for migrations that change existing columns
  // (e.g. by alterating their type or constraints). Migrations that only add
  // tables or columns typically don't need these advanced tests. For more
  // information, see https://drift.simonbinder.eu/migrations/tests/#verifying-data-integrity
  // TODO: This generated template shows how these tests could be written. Adopt
  // it to your own needs when testing migrations with data integrity.
  test('migration from v1 to v2 does not corrupt data', () async {
    // Add data to insert into the old database, and the expected rows after the
    // migration.
    // TODO: Fill these lists
    final oldCategoriesData = <v1.CategoriesData>[];
    final expectedNewCategoriesData = <v2.CategoriesData>[];

    final oldTransactionsData = <v1.TransactionsData>[];
    final expectedNewTransactionsData = <v2.TransactionsData>[];

    final oldBudgetsData = <v1.BudgetsData>[];
    final expectedNewBudgetsData = <v2.BudgetsData>[];

    final oldBudgetLimitsData = <v1.BudgetLimitsData>[];
    final expectedNewBudgetLimitsData = <v2.BudgetLimitsData>[];

    final oldBudgetResetsData = <v1.BudgetResetsData>[];
    final expectedNewBudgetResetsData = <v2.BudgetResetsData>[];

    final oldSenderRulesData = <v1.SenderRulesData>[];
    final expectedNewSenderRulesData = <v2.SenderRulesData>[];

    final oldSettingsData = <v1.SettingsData>[];
    final expectedNewSettingsData = <v2.SettingsData>[];

    final oldAwardUnlocksData = <v1.AwardUnlocksData>[];
    final expectedNewAwardUnlocksData = <v2.AwardUnlocksData>[];

    await verifier.testWithDataIntegrity(
      oldVersion: 1,
      newVersion: 2,
      createOld: v1.DatabaseAtV1.new,
      createNew: v2.DatabaseAtV2.new,
      openTestedDatabase: AppDatabase.new,
      createItems: (batch, oldDb) {
        batch.insertAll(oldDb.categories, oldCategoriesData);
        batch.insertAll(oldDb.transactions, oldTransactionsData);
        batch.insertAll(oldDb.budgets, oldBudgetsData);
        batch.insertAll(oldDb.budgetLimits, oldBudgetLimitsData);
        batch.insertAll(oldDb.budgetResets, oldBudgetResetsData);
        batch.insertAll(oldDb.senderRules, oldSenderRulesData);
        batch.insertAll(oldDb.settings, oldSettingsData);
        batch.insertAll(oldDb.awardUnlocks, oldAwardUnlocksData);
      },
      validateItems: (newDb) async {
        expect(
          expectedNewCategoriesData,
          await newDb.select(newDb.categories).get(),
        );
        expect(
          expectedNewTransactionsData,
          await newDb.select(newDb.transactions).get(),
        );
        expect(expectedNewBudgetsData, await newDb.select(newDb.budgets).get());
        expect(
          expectedNewBudgetLimitsData,
          await newDb.select(newDb.budgetLimits).get(),
        );
        expect(
          expectedNewBudgetResetsData,
          await newDb.select(newDb.budgetResets).get(),
        );
        expect(
          expectedNewSenderRulesData,
          await newDb.select(newDb.senderRules).get(),
        );
        expect(
          expectedNewSettingsData,
          await newDb.select(newDb.settings).get(),
        );
        expect(
          expectedNewAwardUnlocksData,
          await newDb.select(newDb.awardUnlocks).get(),
        );
      },
    );
  });

  test('migration from v2 to v3 keeps every row and adds an empty '
      'merchant_rules', () async {
    const oldCategories = [
      v2.CategoriesData(
        id: 'c-transfers',
        name: 'Transfers',
        iconKey: 'transfers',
        colorToken: 'cat-transfers',
        slug: 'transfers',
      ),
      v2.CategoriesData(
        id: 'c-old',
        name: 'Old',
        iconKey: 'food',
        colorToken: 'cat-food',
        slug: 'old',
        archivedAt: 7,
      ),
    ];
    const oldTransactions = [
      v2.TransactionsData(
        id: 't-1',
        direction: 'debit',
        amountMinor: 45000,
        currency: 'INR',
        merchant: 'Groww',
        categoryId: 'c-transfers',
        occurredAt: 100,
        createdAt: 101,
        capturedAt: 100,
        origin: 'sms',
        status: 'review',
        sourceHash: 'hash-1',
        rawBody: 'Rs.450 debited to Groww',
        sender: 'VM-HDFCBK-S',
        senderKey: 'HDFCBK',
      ),
    ];
    const oldBudgets = [
      v2.BudgetsData(
        id: 'b-1',
        categoryId: 'c-transfers',
        currency: 'INR',
        carryPenalty: 0,
        startedAt: 50,
      ),
    ];
    const oldLimits = [
      v2.BudgetLimitsData(
        budgetId: 'b-1',
        limitMinor: 100000,
        currency: 'INR',
        effectiveFrom: 50,
      ),
    ];
    const oldResets = [v2.BudgetResetsData(budgetId: 'b-1', at: 60)];
    const oldSenderRules = [
      v2.SenderRulesData(senderKey: 'HDFCBK', bankId: 'hdfc', origin: 'user'),
    ];
    const oldSettings = [v2.SettingsData(key: 'autoAdd', valueJson: 'true')];
    const oldAwards = [
      v2.AwardUnlocksData(awardId: 'first_entry', unlockedAt: 9),
    ];

    await verifier.testWithDataIntegrity(
      oldVersion: 2,
      newVersion: 3,
      createOld: v2.DatabaseAtV2.new,
      createNew: v3.DatabaseAtV3.new,
      openTestedDatabase: AppDatabase.new,
      createItems: (batch, oldDb) {
        batch.insertAll(oldDb.categories, oldCategories);
        batch.insertAll(oldDb.transactions, oldTransactions);
        batch.insertAll(oldDb.budgets, oldBudgets);
        batch.insertAll(oldDb.budgetLimits, oldLimits);
        batch.insertAll(oldDb.budgetResets, oldResets);
        batch.insertAll(oldDb.senderRules, oldSenderRules);
        batch.insertAll(oldDb.settings, oldSettings);
        batch.insertAll(oldDb.awardUnlocks, oldAwards);
      },
      validateItems: (newDb) async {
        Future<List<Map<String, Object?>>> rows(TableInfo table) async => [
          for (final row in await newDb.select(table).get())
            (row as DataClass).toJson(),
        ];
        List<Map<String, Object?>> json(List<DataClass> items) => [
          for (final item in items) item.toJson(),
        ];

        expect(await rows(newDb.categories), json(oldCategories));
        expect(await rows(newDb.transactions), json(oldTransactions));
        expect(await rows(newDb.budgets), json(oldBudgets));
        expect(await rows(newDb.budgetLimits), json(oldLimits));
        expect(await rows(newDb.budgetResets), json(oldResets));
        expect(await rows(newDb.senderRules), json(oldSenderRules));
        expect(await rows(newDb.settings), json(oldSettings));
        expect(await rows(newDb.awardUnlocks), json(oldAwards));
        expect(await newDb.select(newDb.merchantRules).get(), isEmpty);
      },
    );
  });
}
