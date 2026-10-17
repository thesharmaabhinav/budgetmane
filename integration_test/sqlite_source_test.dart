// Story 1.7: proves the release APK loads the libsqlite3.so that the sqlite3
// build hook compiled from third_party/sqlite/ (AD-13). Run on a device with
// `flutter test integration_test --profile` or `flutter drive --profile
// --driver=test_driver/integration_test.dart
// --target=integration_test/sqlite_source_test.dart`.
import 'package:budgetmane/data/db/app_database.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

/// The version of the vendored amalgamation (third_party/sqlite/README.md).
const _vendoredSqliteVersion = '3.54.0';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('the bundled SQLite is the vendored amalgamation', (
    tester,
  ) async {
    final db = AppDatabase.open();
    try {
      final row = await db
          .customSelect('SELECT sqlite_version() AS version')
          .getSingle();
      expect(row.read<String>('version'), _vendoredSqliteVersion);
    } finally {
      await db.close();
    }
  });
}
