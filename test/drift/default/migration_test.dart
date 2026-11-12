// dart format width=80
// ignore_for_file: unused_local_variable, unused_import
import 'package:drift/drift.dart' hide isNull;
import 'package:drift_dev/api/migrations_native.dart';
import 'package:budgetmane/data/db/app_database.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uuid/uuid.dart';

import 'generated/schema.dart';

import 'generated/schema_v1.dart' as v1;
import 'generated/schema_v2.dart' as v2;
import 'generated/schema_v3.dart' as v3;
import 'generated/schema_v4.dart' as v4;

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

  group('migration from v3 to v4', () {
    v3.CategoriesData category(
      String slug, {
      String? name,
      String? iconKey,
      String? colorToken,
      int? archivedAt,
    }) => v3.CategoriesData(
      id: 'c-$slug',
      name: name ?? slug,
      iconKey: iconKey ?? 'house',
      colorToken: colorToken ?? 'cat-$slug',
      slug: slug,
      archivedAt: archivedAt,
    );

    /// The eight seeds of a v3 install, with fixed ids.
    final eightSeeds = [
      for (final (slug, name, icon) in [
        ('food', 'Food & dining', 'forkKnife'),
        ('groceries', 'Groceries', 'shoppingCart'),
        ('travel', 'Travel', 'airplaneTilt'),
        ('bills', 'Bills', 'receipt'),
        ('shopping', 'Shopping', 'shoppingBag'),
        ('health', 'Health', 'heartbeat'),
        ('entertainment', 'Entertainment', 'filmSlate'),
        ('transfers', 'Transfers', 'arrowsLeftRight'),
      ])
        category(slug, name: name, iconKey: icon),
    ];

    v3.TransactionsData sms(
      String id, {
      String merchant = 'Groww',
      String categoryId = 'c-transfers',
      String status = 'review',
      String? rawBody = 'Rs.500 debited from A/c XX1234 to VPA groww@icici',
      bool imported = true,
    }) => v3.TransactionsData(
      id: id,
      direction: 'debit',
      amountMinor: 50000,
      currency: 'INR',
      merchant: merchant,
      categoryId: categoryId,
      occurredAt: 100,
      createdAt: 101,
      capturedAt: imported ? 100 : null,
      origin: imported ? 'sms' : 'manual',
      status: status,
      sourceHash: imported ? 'hash-$id' : null,
      rawBody: imported ? rawBody : null,
      sender: imported ? 'VM-HDFCBK-S' : null,
      senderKey: imported ? 'HDFCBK' : null,
    );

    List<Map<String, Object?>> json(Iterable<DataClass> items) => [
      for (final item in items) item.toJson(),
    ];

    Future<List<Map<String, Object?>>> rows(
      v4.DatabaseAtV4 db,
      TableInfo table,
    ) async => json([
      for (final row in await db.select(table).get()) row as DataClass,
    ]);

    /// Migrates a v3 database holding [categories], [transactions] and
    /// [rules] to v4, then hands the v4 database to [validate].
    Future<void> migrate({
      required List<v3.CategoriesData> categories,
      List<v3.TransactionsData> transactions = const [],
      List<v3.MerchantRulesData> rules = const [],
      required Future<void> Function(v4.DatabaseAtV4 db) validate,
    }) => verifier.testWithDataIntegrity(
      oldVersion: 3,
      newVersion: 4,
      createOld: v3.DatabaseAtV3.new,
      createNew: v4.DatabaseAtV4.new,
      openTestedDatabase: AppDatabase.new,
      createItems: (batch, oldDb) {
        batch.insertAll(oldDb.categories, categories);
        batch.insertAll(oldDb.transactions, transactions);
        batch.insertAll(oldDb.merchantRules, rules);
      },
      validateItems: validate,
    );

    /// [old] with the rows whose id is in [moved] filed under [to].
    List<Map<String, Object?>> movedTo(
      List<v3.TransactionsData> old,
      Set<String> moved,
      String to,
    ) => [
      for (final t in old)
        if (moved.contains(t.id))
          t.copyWith(categoryId: to).toJson()
        else
          t.toJson(),
    ];

    test('none present: inserts the seed, moves only the matching review '
        'row, and keeps every other row', () async {
      final transactions = [
        // Moves: review, imported, Transfers, a Groww SMS, no rule.
        sms('t-review'),
        // A null raw body still matches on the merchant.
        sms('t-no-body', merchant: 'Zerodha', rawBody: null),
        // Only the raw body matches, through the wording rule.
        sms(
          't-sip',
          merchant: 'Unknown',
          rawBody:
              'Rs.1500 debited from A/c XX1234 for SIP of ICICI Prudential '
              'Mutual Fund',
        ),
        // auto, manual and ignored rows never move.
        sms('t-auto', status: 'auto'),
        sms('t-manual', status: 'manual'),
        sms('t-ignored', status: 'ignored'),
        // A merchant rule for the merchant blocks the move.
        sms('t-ruled', merchant: 'UPSTOX '),
        // Not investments by keyword.
        sms('t-swiggy', merchant: 'Swiggy', rawBody: 'Rs.200 to Swiggy'),
        // Not in Transfers.
        sms('t-food', categoryId: 'c-food'),
        // Not imported.
        sms('t-hand', imported: false),
      ];
      const rules = [
        v3.MerchantRulesData(
          merchantKey: 'upstox',
          merchant: 'Upstox',
          categoryId: 'c-shopping',
          updatedAt: 5,
        ),
      ];
      const budgets = [
        v3.BudgetsData(
          id: 'b-1',
          categoryId: 'c-transfers',
          currency: 'INR',
          carryPenalty: 0,
          startedAt: 50,
        ),
      ];
      const limits = [
        v3.BudgetLimitsData(
          budgetId: 'b-1',
          limitMinor: 100000,
          currency: 'INR',
          effectiveFrom: 50,
        ),
      ];
      const resets = [v3.BudgetResetsData(budgetId: 'b-1', at: 60)];
      const senderRules = [
        v3.SenderRulesData(senderKey: 'HDFCBK', bankId: 'hdfc', origin: 'user'),
      ];
      const settings = [v3.SettingsData(key: 'autoAdd', valueJson: 'true')];
      const awards = [
        v3.AwardUnlocksData(awardId: 'first_entry', unlockedAt: 9),
      ];

      await verifier.testWithDataIntegrity(
        oldVersion: 3,
        newVersion: 4,
        createOld: v3.DatabaseAtV3.new,
        createNew: v4.DatabaseAtV4.new,
        openTestedDatabase: AppDatabase.new,
        createItems: (batch, oldDb) {
          batch.insertAll(oldDb.categories, eightSeeds);
          batch.insertAll(oldDb.transactions, transactions);
          batch.insertAll(oldDb.budgets, budgets);
          batch.insertAll(oldDb.budgetLimits, limits);
          batch.insertAll(oldDb.budgetResets, resets);
          batch.insertAll(oldDb.senderRules, senderRules);
          batch.insertAll(oldDb.settings, settings);
          batch.insertAll(oldDb.awardUnlocks, awards);
          batch.insertAll(oldDb.merchantRules, rules);
        },
        validateItems: (newDb) async {
          final categories = await newDb.select(newDb.categories).get();
          expect(categories, hasLength(9));
          expect(
            json(categories.where((c) => c.slug != 'investments')),
            json(eightSeeds),
          );
          final investments = categories.singleWhere(
            (c) => c.slug == 'investments',
          );
          expect(investments.name, 'Investments');
          expect(investments.iconKey, 'piggyBank');
          expect(investments.colorToken, 'cat-emerald');
          expect(investments.archivedAt, isNull);
          expect(Uuid.isValidUUID(fromString: investments.id), isTrue);

          expect(
            await rows(newDb, newDb.transactions),
            movedTo(transactions, {
              't-review',
              't-no-body',
              't-sip',
            }, investments.id),
          );
          expect(await rows(newDb, newDb.budgets), json(budgets));
          expect(await rows(newDb, newDb.budgetLimits), json(limits));
          expect(await rows(newDb, newDb.budgetResets), json(resets));
          expect(await rows(newDb, newDb.senderRules), json(senderRules));
          expect(await rows(newDb, newDb.settings), json(settings));
          expect(await rows(newDb, newDb.awardUnlocks), json(awards));
          expect(await rows(newDb, newDb.merchantRules), json(rules));
        },
      );
    });

    test('an empty categories table stays empty', () async {
      await migrate(
        categories: const [],
        validate: (db) async {
          expect(await db.select(db.categories).get(), isEmpty);
        },
      );
    });

    test('no transfers slug: the seed is inserted and no rows move', () async {
      final categories = [
        for (final c in eightSeeds)
          if (c.slug != 'transfers') c,
      ];
      final transactions = [sms('t-review', categoryId: 'c-food')];
      await migrate(
        categories: categories,
        transactions: transactions,
        validate: (db) async {
          final rows4 = await db.select(db.categories).get();
          expect(rows4, hasLength(8));
          expect(
            json(rows4.where((c) => c.slug != 'investments')),
            json(categories),
          );
          final investments = rows4.singleWhere((c) => c.slug == 'investments');
          expect(investments.name, 'Investments');
          expect(investments.archivedAt, isNull);
          expect(await rows(db, db.transactions), json(transactions));
        },
      );
    });

    test('Transfers renamed "Investments" keeps its slug, gets no insert and '
        'no rows move', () async {
      final categories = [
        for (final c in eightSeeds)
          c.slug == 'transfers' ? c.copyWith(name: ' investments') : c,
      ];
      final transactions = [sms('t-review')];
      await migrate(
        categories: categories,
        transactions: transactions,
        validate: (db) async {
          expect(await rows(db, db.categories), json(categories));
          expect(await rows(db, db.transactions), json(transactions));
        },
      );
    });

    test("the user's own investments slug is kept as is and used", () async {
      final categories = [
        ...eightSeeds,
        category(
          'investments',
          name: 'Investments',
          iconKey: 'chartLineUp',
          colorToken: 'cat-plum',
        ),
      ];
      final transactions = [sms('t-review')];
      await migrate(
        categories: categories,
        transactions: transactions,
        validate: (db) async {
          expect(await rows(db, db.categories), json(categories));
          expect(
            await rows(db, db.transactions),
            movedTo(transactions, {'t-review'}, 'c-investments'),
          );
        },
      );
    });

    test('a category named "investments " gets the investments slug', () async {
      final renamed = category('invest', name: 'investments ');
      final categories = [...eightSeeds, renamed];
      final transactions = [sms('t-review')];
      await migrate(
        categories: categories,
        transactions: transactions,
        validate: (db) async {
          expect(await rows(db, db.categories), [
            ...json(eightSeeds),
            renamed.copyWith(slug: 'investments').toJson(),
          ]);
          expect(
            await rows(db, db.transactions),
            movedTo(transactions, {'t-review'}, 'c-invest'),
          );
        },
      );
    });

    test('an archived investments category is not unarchived and gets no '
        'rows', () async {
      final categories = [
        ...eightSeeds,
        category('investments', name: 'Investments', archivedAt: 7),
      ];
      final transactions = [sms('t-review')];
      await migrate(
        categories: categories,
        transactions: transactions,
        validate: (db) async {
          expect(await rows(db, db.categories), json(categories));
          expect(await rows(db, db.transactions), json(transactions));
        },
      );
    });

    test('an archived category named Investments gets the slug but no '
        'rows', () async {
      final archived = category(
        'old-invest',
        name: 'INVESTMENTS',
        archivedAt: 7,
      );
      final categories = [...eightSeeds, archived];
      final transactions = [sms('t-review')];
      await migrate(
        categories: categories,
        transactions: transactions,
        validate: (db) async {
          expect(await rows(db, db.categories), [
            ...json(eightSeeds),
            archived.copyWith(slug: 'investments').toJson(),
          ]);
          expect(await rows(db, db.transactions), json(transactions));
        },
      );
    });
  });
}
