import 'dart:convert';

import 'package:budgetmane/domain/backup/model/backup_manifest.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('serializes exactly the four keys', () {
    final manifest = BackupManifest(
      schemaVersion: 2,
      appVersion: '0.1.0+1',
      exportedAtUtcMs: DateTime.utc(
        2026,
        10,
        25,
        8,
        33,
        9,
      ).millisecondsSinceEpoch,
    );
    expect(manifest.format, 1);
    expect(manifest.toJson(), {
      'format': 1,
      'schemaVersion': 2,
      'appVersion': '0.1.0+1',
      'exportedAt': '2026-10-25T08:33:09.000Z',
    });
    expect(jsonDecode(jsonEncode(manifest.toJson())), manifest.toJson());
  });

  test('epoch 0 serializes as UTC ISO-8601 and "unknown" passes through', () {
    final manifest = BackupManifest(
      schemaVersion: 2,
      appVersion: 'unknown',
      exportedAtUtcMs: 0,
    );
    expect(manifest.toJson()['exportedAt'], '1970-01-01T00:00:00.000Z');
    expect(manifest.toJson()['appVersion'], 'unknown');
  });
}
