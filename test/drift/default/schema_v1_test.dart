// Proves that v1 data survives the v1 → v2 step migration (Story 3.0, AD-12):
// a transactions row written by the committed v1 schema is still there after
// AppDatabase opens it, with the new `captured_at` column null.
//
// The schema-only checks for every version pair live in the generated
// `migration_test.dart`; this file covers what happens to v1 rows.
import 'package:budgetmane/data/db/app_database.dart';
import 'package:drift/drift.dart' hide isNull;
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'generated/schema.dart';
import 'generated/schema_v1.dart' as v1;

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late SchemaVerifier verifier;

  setUpAll(() {
    verifier = SchemaVerifier(GeneratedHelper());
  });

  test('v1 transactions keep their data and get a null capturedAt', () async {
    final schema = await verifier.schemaAt(1);

    final oldDb = v1.DatabaseAtV1(schema.newConnection());
    await oldDb
        .into(oldDb.categories)
        .insert(
          const v1.CategoriesData(
            id: 'cat-1',
            name: 'Food',
            iconKey: 'food',
            colorToken: 'cat1',
            slug: 'food',
          ),
        );
    await oldDb
        .into(oldDb.transactions)
        .insert(
          const v1.TransactionsData(
            id: 'tx-1',
            direction: 'debit',
            amountMinor: 1250,
            currency: 'INR',
            merchant: 'Cafe',
            categoryId: 'cat-1',
            occurredAt: 1760000000000,
            createdAt: 1760000001000,
            origin: 'sms',
            status: 'auto',
            sourceHash: 'hash-1',
            rawBody: 'Rs 12.50 debited',
            sender: 'VM-HDFCBK-T',
            senderKey: 'HDFCBK',
          ),
        );
    await oldDb.close();

    final db = AppDatabase(schema.newConnection());
    addTearDown(db.close);
    await verifier.migrateAndValidate(db, 2);

    final version = await db.customSelect('PRAGMA user_version').getSingle();
    expect(version.read<int>('user_version'), 2);

    final rows = await db.select(db.transactions).get();
    expect(rows, hasLength(1));
    final row = rows.single;
    expect(row.id, 'tx-1');
    expect(row.direction, 'debit');
    expect(row.amountMinor, 1250);
    expect(row.currency, 'INR');
    expect(row.merchant, 'Cafe');
    expect(row.categoryId, 'cat-1');
    expect(row.occurredAt, 1760000000000);
    expect(row.createdAt, 1760000001000);
    expect(row.origin, 'sms');
    expect(row.status, 'auto');
    expect(row.sourceHash, 'hash-1');
    expect(row.rawBody, 'Rs 12.50 debited');
    expect(row.sender, 'VM-HDFCBK-T');
    expect(row.senderKey, 'HDFCBK');
    expect(row.capturedAt, isNull);
  });
}
