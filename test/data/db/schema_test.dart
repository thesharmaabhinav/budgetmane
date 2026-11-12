import 'package:budgetmane/data/db/app_database.dart';
import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/test_database.dart';

// SQLite extended result codes for constraint violations.
const _checkFailed = 275; // SQLITE_CONSTRAINT_CHECK
const _primaryKeyFailed = 1555; // SQLITE_CONSTRAINT_PRIMARYKEY
const _uniqueFailed = 2067; // SQLITE_CONSTRAINT_UNIQUE
const _foreignKeyFailed = 787; // SQLITE_CONSTRAINT_FOREIGNKEY

/// Every v3 table's columns as `name: (type, notNull, pkPosition)`.
const _expectedColumns = <String, Map<String, (String, bool, int)>>{
  'transactions': {
    'id': ('TEXT', true, 1),
    'direction': ('TEXT', true, 0),
    'amount_minor': ('INTEGER', true, 0),
    'currency': ('TEXT', true, 0),
    'converted_amount_minor': ('INTEGER', false, 0),
    'converted_currency': ('TEXT', false, 0),
    'merchant': ('TEXT', true, 0),
    'category_id': ('TEXT', true, 0),
    'occurred_at': ('INTEGER', true, 0),
    'created_at': ('INTEGER', true, 0),
    'captured_at': ('INTEGER', false, 0),
    'origin': ('TEXT', true, 0),
    'status': ('TEXT', true, 0),
    'source_hash': ('TEXT', false, 0),
    'raw_body': ('TEXT', false, 0),
    'sender': ('TEXT', false, 0),
    'sender_key': ('TEXT', false, 0),
  },
  'categories': {
    'id': ('TEXT', true, 1),
    'name': ('TEXT', true, 0),
    'icon_key': ('TEXT', true, 0),
    'color_token': ('TEXT', true, 0),
    'slug': ('TEXT', true, 0),
    'archived_at': ('INTEGER', false, 0),
  },
  'budgets': {
    'id': ('TEXT', true, 1),
    'category_id': ('TEXT', true, 0),
    'currency': ('TEXT', true, 0),
    'carry_penalty': ('INTEGER', true, 0),
    'started_at': ('INTEGER', true, 0),
    'ended_at': ('INTEGER', false, 0),
  },
  'budget_limits': {
    'budget_id': ('TEXT', true, 1),
    'limit_minor': ('INTEGER', true, 0),
    'currency': ('TEXT', true, 0),
    'effective_from': ('INTEGER', true, 2),
  },
  'budget_resets': {'budget_id': ('TEXT', true, 1), 'at': ('INTEGER', true, 2)},
  'sender_rules': {
    'sender_key': ('TEXT', true, 1),
    'bank_id': ('TEXT', false, 0),
    'origin': ('TEXT', true, 0),
    'disabled_at': ('INTEGER', false, 0),
  },
  'settings': {'key': ('TEXT', true, 1), 'value_json': ('TEXT', true, 0)},
  'award_unlocks': {
    'award_id': ('TEXT', true, 1),
    'unlocked_at': ('INTEGER', true, 0),
    'seen_at': ('INTEGER', false, 0),
  },
  'merchant_rules': {
    'merchant_key': ('TEXT', true, 1),
    'merchant': ('TEXT', true, 0),
    'category_id': ('TEXT', true, 0),
    'updated_at': ('INTEGER', true, 0),
  },
};

/// Derived state that must never be persisted (AD-2).
const _derivedStateTokens = [
  'hp',
  'ratio',
  'carry',
  'total',
  'xp',
  'level',
  'streak',
];

/// `carry_penalty` is a budget setting (a fact), not carried state.
const _allowedDerivedLookalikes = {'carry_penalty'};

Matcher _sqliteError(int extendedCode) => isA<SqliteException>().having(
  (e) => e.extendedResultCode,
  'extendedResultCode',
  extendedCode,
);

void main() {
  late AppDatabase db;

  setUp(() => db = openTestDatabase());
  tearDown(() => db.close());

  Future<void> insertCategory(String id, {String? slug}) => db
      .into(db.categories)
      .insert(
        CategoriesCompanion.insert(
          id: id,
          name: 'Food',
          iconKey: 'forkKnife',
          colorToken: 'category-food',
          slug: slug ?? id,
        ),
      );

  TransactionsCompanion transaction(
    String id, {
    String categoryId = 'cat-food',
    String direction = 'debit',
    String origin = 'manual',
    String status = 'manual',
    String? sourceHash,
    String currency = 'INR',
    String? convertedCurrency,
  }) => TransactionsCompanion.insert(
    id: id,
    direction: direction,
    amountMinor: 45000,
    currency: currency,
    convertedAmountMinor: Value(convertedCurrency == null ? null : 500),
    convertedCurrency: Value(convertedCurrency),
    merchant: 'Cafe',
    categoryId: categoryId,
    occurredAt: 1760000000000,
    createdAt: 1760000000000,
    origin: origin,
    status: status,
    sourceHash: Value(sourceHash),
  );

  BudgetsCompanion budget(
    String id, {
    String categoryId = 'cat-food',
    int? endedAt,
    String currency = 'INR',
  }) => BudgetsCompanion.insert(
    id: id,
    categoryId: categoryId,
    currency: currency,
    carryPenalty: false,
    startedAt: 1760000000000,
    endedAt: Value(endedAt),
  );

  group('fresh open', () {
    test('user_version is 3', () async {
      final row = await db.customSelect('PRAGMA user_version').getSingle();
      expect(row.read<int>('user_version'), 3);
      expect(db.schemaVersion, 3);
    });

    test('defines the eight spine tables and merchant_rules', () async {
      final rows = await db
          .customSelect(
            "SELECT name FROM sqlite_master WHERE type = 'table' "
            "AND name NOT LIKE 'sqlite_%'",
          )
          .get();
      expect(
        rows.map((r) => r.read<String>('name')),
        unorderedEquals(_expectedColumns.keys),
      );
    });

    test('enables foreign keys', () async {
      final row = await db.customSelect('PRAGMA foreign_keys').getSingle();
      expect(row.read<int>('foreign_keys'), 1);
    });

    test('creates the partial and ledger indexes', () async {
      final rows = await db
          .customSelect(
            "SELECT name, sql FROM sqlite_master WHERE type = 'index' "
            "AND sql IS NOT NULL",
          )
          .get();
      final sqlByName = {
        for (final r in rows) r.read<String>('name'): r.read<String>('sql'),
      };
      expect(
        sqlByName.keys,
        unorderedEquals([
          'budgets_one_active',
          'transactions_occurred_at',
          'transactions_category_id',
          'transactions_sender_key',
        ]),
      );
      expect(sqlByName['budgets_one_active'], contains('UNIQUE'));
      expect(sqlByName['budgets_one_active'], contains('ended_at IS NULL'));
    });
  });

  group('columns', () {
    for (final MapEntry(key: table, value: expected)
        in _expectedColumns.entries) {
      test('$table matches the spine', () async {
        final rows = await db.customSelect('PRAGMA table_info($table)').get();
        final actual = {
          for (final r in rows)
            r.read<String>('name'): (
              r.read<String>('type'),
              r.read<int>('notnull') == 1,
              r.read<int>('pk'),
            ),
        };
        expect(actual, expected);
      });
    }

    test('no column has a database default', () async {
      for (final table in _expectedColumns.keys) {
        final rows = await db.customSelect('PRAGMA table_info($table)').get();
        for (final r in rows) {
          expect(
            r.readNullable<String>('dflt_value'),
            isNull,
            reason: '$table.${r.read<String>('name')} has a default',
          );
        }
      }
    });

    test('no column stores derived state (AD-2)', () async {
      for (final table in _expectedColumns.keys) {
        final rows = await db.customSelect('PRAGMA table_info($table)').get();
        for (final name in rows.map((r) => r.read<String>('name'))) {
          if (_allowedDerivedLookalikes.contains(name)) continue;
          for (final token in _derivedStateTokens) {
            expect(
              name.split('_'),
              isNot(contains(token)),
              reason: '$table.$name looks like derived state ($token)',
            );
          }
        }
      }
    });
  });

  group('transactions.source_hash', () {
    setUp(() => insertCategory('cat-food'));

    test('rejects a duplicate non-null hash', () async {
      await db
          .into(db.transactions)
          .insert(
            transaction('t1', origin: 'sms', status: 'auto', sourceHash: 'h'),
          );
      await expectLater(
        db
            .into(db.transactions)
            .insert(
              transaction('t2', origin: 'sms', status: 'auto', sourceHash: 'h'),
            ),
        throwsA(_sqliteError(_uniqueFailed)),
      );
    });

    test('allows any number of null hashes', () async {
      await db.into(db.transactions).insert(transaction('t1'));
      await db.into(db.transactions).insert(transaction('t2'));
      expect(await db.select(db.transactions).get(), hasLength(2));
    });
  });

  group('unique keys', () {
    test('rejects a duplicate category slug', () async {
      await insertCategory('c1', slug: 'food');
      await expectLater(
        insertCategory('c2', slug: 'food'),
        throwsA(_sqliteError(_uniqueFailed)),
      );
    });

    test('rejects a duplicate senderKey', () async {
      final rule = SenderRulesCompanion.insert(
        senderKey: 'HDFCBK',
        origin: 'registry',
      );
      await db.into(db.senderRules).insert(rule);
      await expectLater(
        db.into(db.senderRules).insert(rule),
        throwsA(_sqliteError(_primaryKeyFailed)),
      );
    });

    test('rejects a duplicate awardId', () async {
      final unlock = AwardUnlocksCompanion.insert(
        awardId: 'first-log',
        unlockedAt: 1760000000000,
      );
      await db.into(db.awardUnlocks).insert(unlock);
      await expectLater(
        db.into(db.awardUnlocks).insert(unlock),
        throwsA(_sqliteError(_primaryKeyFailed)),
      );
    });

    test('rejects a duplicate settings key', () async {
      final setting = SettingsCompanion.insert(
        key: 'periodStartDay',
        valueJson: '1',
      );
      await db.into(db.settings).insert(setting);
      await expectLater(
        db.into(db.settings).insert(setting),
        throwsA(_sqliteError(_primaryKeyFailed)),
      );
    });
  });

  group('active budgets', () {
    setUp(() => insertCategory('cat-food'));

    test('allow only one budget with endedAt null per category', () async {
      await db.into(db.budgets).insert(budget('b1'));
      await expectLater(
        db.into(db.budgets).insert(budget('b2')),
        throwsA(_sqliteError(_uniqueFailed)),
      );
    });

    test('allow any number of ended budgets', () async {
      await db.into(db.budgets).insert(budget('b1', endedAt: 1));
      await db.into(db.budgets).insert(budget('b2', endedAt: 2));
      await db.into(db.budgets).insert(budget('b3'));
      expect(await db.select(db.budgets).get(), hasLength(3));
    });
  });

  group('foreign keys', () {
    test('reject a transaction with an unknown category', () async {
      await expectLater(
        db.into(db.transactions).insert(transaction('t1', categoryId: 'nope')),
        throwsA(_sqliteError(_foreignKeyFailed)),
      );
    });

    test('reject a budget with an unknown category', () async {
      await expectLater(
        db.into(db.budgets).insert(budget('b1', categoryId: 'nope')),
        throwsA(_sqliteError(_foreignKeyFailed)),
      );
    });

    test('reject a limit or reset for an unknown budget', () async {
      await expectLater(
        db
            .into(db.budgetLimits)
            .insert(
              BudgetLimitsCompanion.insert(
                budgetId: 'nope',
                limitMinor: 100,
                currency: 'INR',
                effectiveFrom: 1,
              ),
            ),
        throwsA(_sqliteError(_foreignKeyFailed)),
      );
      await expectLater(
        db
            .into(db.budgetResets)
            .insert(BudgetResetsCompanion.insert(budgetId: 'nope', at: 1)),
        throwsA(_sqliteError(_foreignKeyFailed)),
      );
    });

    test('keep a referenced category from being deleted', () async {
      await insertCategory('cat-food');
      await db.into(db.transactions).insert(transaction('t1'));
      await expectLater(
        (db.delete(db.categories)..where((c) => c.id.equals('cat-food'))).go(),
        throwsA(_sqliteError(_foreignKeyFailed)),
      );
    });

    test('reject a merchant rule with an unknown category', () async {
      await expectLater(
        db
            .into(db.merchantRules)
            .insert(
              MerchantRulesCompanion.insert(
                merchantKey: 'groww',
                merchant: 'Groww',
                categoryId: 'nope',
                updatedAt: 1,
              ),
            ),
        throwsA(_sqliteError(_foreignKeyFailed)),
      );
    });

    test('cascade a category delete to its merchant rules', () async {
      await insertCategory('cat-food');
      await db
          .into(db.merchantRules)
          .insert(
            MerchantRulesCompanion.insert(
              merchantKey: 'swiggy',
              merchant: 'Swiggy',
              categoryId: 'cat-food',
              updatedAt: 1,
            ),
          );
      await (db.delete(
        db.categories,
      )..where((c) => c.id.equals('cat-food'))).go();
      expect(await db.select(db.merchantRules).get(), isEmpty);
    });

    test('keep a category with a budget from being deleted', () async {
      await insertCategory('cat-food');
      await db.into(db.budgets).insert(budget('b1'));
      await expectLater(
        (db.delete(db.categories)..where((c) => c.id.equals('cat-food'))).go(),
        throwsA(_sqliteError(_foreignKeyFailed)),
      );
    });

    test('keep a budget with a limit from being deleted', () async {
      await insertCategory('cat-food');
      await db.into(db.budgets).insert(budget('b1'));
      await db
          .into(db.budgetLimits)
          .insert(
            BudgetLimitsCompanion.insert(
              budgetId: 'b1',
              limitMinor: 100,
              currency: 'INR',
              effectiveFrom: 1,
            ),
          );
      await expectLater(
        (db.delete(db.budgets)..where((b) => b.id.equals('b1'))).go(),
        throwsA(_sqliteError(_foreignKeyFailed)),
      );
    });

    test('keep a budget with a reset from being deleted', () async {
      await insertCategory('cat-food');
      await db.into(db.budgets).insert(budget('b1'));
      await db
          .into(db.budgetResets)
          .insert(BudgetResetsCompanion.insert(budgetId: 'b1', at: 1));
      await expectLater(
        (db.delete(db.budgets)..where((b) => b.id.equals('b1'))).go(),
        throwsA(_sqliteError(_foreignKeyFailed)),
      );
    });
  });

  group('currency length', () {
    setUp(() async {
      await insertCategory('cat-food');
      await db.into(db.budgets).insert(budget('b0', endedAt: 1));
    });

    BudgetLimitsCompanion limit(String currency) =>
        BudgetLimitsCompanion.insert(
          budgetId: 'b0',
          limitMinor: 100,
          currency: currency,
          effectiveFrom: 1,
        );

    for (final bad in ['IN', 'INRR']) {
      test('rejects $bad in every currency column', () async {
        final invalid = throwsA(isA<InvalidDataException>());
        await expectLater(
          db.into(db.transactions).insert(transaction('t1', currency: bad)),
          invalid,
        );
        await expectLater(
          db
              .into(db.transactions)
              .insert(transaction('t2', convertedCurrency: bad)),
          invalid,
        );
        await expectLater(
          db.into(db.budgets).insert(budget('b1', currency: bad)),
          invalid,
        );
        await expectLater(db.into(db.budgetLimits).insert(limit(bad)), invalid);
      });
    }

    test('accepts INR in every currency column', () async {
      await db
          .into(db.transactions)
          .insert(transaction('t1', convertedCurrency: 'INR'));
      await db.into(db.budgets).insert(budget('b1'));
      await db.into(db.budgetLimits).insert(limit('INR'));
      expect(await db.select(db.transactions).get(), hasLength(1));
      expect(await db.select(db.budgets).get(), hasLength(2));
      expect(await db.select(db.budgetLimits).get(), hasLength(1));
    });
  });

  group('enum checks', () {
    setUp(() => insertCategory('cat-food'));

    test('reject an unknown transaction direction', () async {
      await expectLater(
        db.into(db.transactions).insert(transaction('t1', direction: 'spend')),
        throwsA(_sqliteError(_checkFailed)),
      );
    });

    test('reject an unknown transaction status', () async {
      await expectLater(
        db.into(db.transactions).insert(transaction('t1', status: 'new')),
        throwsA(_sqliteError(_checkFailed)),
      );
    });

    test('reject an unknown transaction origin', () async {
      await expectLater(
        db.into(db.transactions).insert(transaction('t1', origin: 'import')),
        throwsA(_sqliteError(_checkFailed)),
      );
    });

    test('reject an unknown sender rule origin', () async {
      await expectLater(
        db
            .into(db.senderRules)
            .insert(
              SenderRulesCompanion.insert(senderKey: 'HDFCBK', origin: 'bank'),
            ),
        throwsA(_sqliteError(_checkFailed)),
      );
    });

    test('accept every spine value', () async {
      var n = 0;
      for (final direction in ['debit', 'credit']) {
        for (final origin in ['manual', 'sms', 'paste']) {
          for (final status in ['auto', 'review', 'ignored', 'manual']) {
            await db
                .into(db.transactions)
                .insert(
                  transaction(
                    't${n++}',
                    direction: direction,
                    origin: origin,
                    status: status,
                  ),
                );
          }
        }
      }
      for (final origin in ['registry', 'user']) {
        await db
            .into(db.senderRules)
            .insert(
              SenderRulesCompanion.insert(
                senderKey: 'S$origin',
                origin: origin,
              ),
            );
      }
      expect(await db.select(db.transactions).get(), hasLength(24));
      expect(await db.select(db.senderRules).get(), hasLength(2));
    });
  });
}
