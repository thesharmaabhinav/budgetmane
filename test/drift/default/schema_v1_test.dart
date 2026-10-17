// Verifies the live schema against the committed v1 snapshot
// (drift_schemas/default/drift_schema_v1.json, AD-12).
//
// drift_dev 2.35.1 `make-migrations` only writes `migration_test.dart` once a
// second schema version exists; until then this test checks that version 1 of
// AppDatabase matches its snapshot. The helpers in `generated/` come from
// `dart run drift_dev schema generate --data-classes --companions
// drift_schemas/default/ test/drift/default/generated/`, which is what
// make-migrations regenerates from v2 on.
import 'package:budgetmane/data/db/app_database.dart';
import 'package:drift/drift.dart';
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'generated/schema.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late SchemaVerifier verifier;

  setUpAll(() {
    verifier = SchemaVerifier(GeneratedHelper());
  });

  test('schema v1 matches the committed snapshot', () async {
    final schema = await verifier.schemaAt(1);
    final db = AppDatabase(schema.newConnection());
    addTearDown(db.close);
    await verifier.migrateAndValidate(db, 1);
  });
}
