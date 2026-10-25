import 'package:budgetmane/domain/backup/rules/check_manifest.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const app = 2;

  Map<String, Object?> manifest({
    Object? format = 1,
    Object? schemaVersion = 2,
    bool withSchema = true,
  }) => {
    'format': format,
    if (withSchema) 'schemaVersion': schemaVersion,
    'appVersion': '0.1.0+1',
    'exportedAt': '2026-10-25T08:33:09.000Z',
  };

  test('the current schema is accepted', () {
    expect(checkManifest(manifest(), app), const ManifestAccepted(2));
  });

  test('an older schema is accepted', () {
    expect(
      checkManifest(manifest(schemaVersion: 1), app),
      const ManifestAccepted(1),
    );
  });

  test('a newer schema is newer', () {
    expect(
      checkManifest(manifest(schemaVersion: 3), app),
      isA<ManifestNewer>(),
    );
  });

  test('appVersion and exportedAt are ignored', () {
    expect(
      checkManifest({'format': 1, 'schemaVersion': 2}, app),
      const ManifestAccepted(2),
    );
    expect(
      checkManifest({
        'format': 1,
        'schemaVersion': 2,
        'appVersion': 7,
        'exportedAt': null,
      }, app),
      const ManifestAccepted(2),
    );
  });

  group('invalid', () {
    final cases = <String, Object?>{
      'not a map (list)': [1, 2],
      'not a map (string)': 'manifest',
      'null': null,
      'format 2': manifest(format: 2),
      'format 0': manifest(format: 0),
      'format as a string': manifest(format: '1'),
      'format as a double': manifest(format: 1.0),
      'format missing': {'schemaVersion': 2},
      'schemaVersion missing': manifest(withSchema: false),
      'schemaVersion null': manifest(schemaVersion: null),
      'schemaVersion as a string': manifest(schemaVersion: '2'),
      'schemaVersion as a double': manifest(schemaVersion: 2.0),
      'schemaVersion 0': manifest(schemaVersion: 0),
      'schemaVersion negative': manifest(schemaVersion: -1),
    };
    for (final MapEntry(:key, :value) in cases.entries) {
      test(key, () {
        expect(checkManifest(value, app), isA<ManifestInvalid>());
      });
    }
  });

  test('the eight v1 tables are required', () {
    expect(backupRequiredTables, {
      'transactions',
      'categories',
      'budgets',
      'budget_limits',
      'budget_resets',
      'sender_rules',
      'settings',
      'award_unlocks',
    });
  });
}
