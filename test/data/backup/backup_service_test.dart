import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:budgetmane/data/backup/backup_service.dart';
import 'package:budgetmane/data/db/app_database.dart';
import 'package:budgetmane/data/errors/data_error.dart';
import 'package:budgetmane/domain/backup/model/backup_manifest.dart';
import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/test_database.dart';

/// The eight v1 tables of the architecture spine.
const _v1Tables = {
  'transactions',
  'categories',
  'budgets',
  'budget_limits',
  'budget_resets',
  'sender_rules',
  'settings',
  'award_unlocks',
};

const _fileName = 'budgetmane-backup-20261025-140309.zip';

final _manifest = BackupManifest(
  schemaVersion: 4,
  appVersion: '0.1.0+1',
  exportedAtUtcMs: DateTime.utc(2026, 10, 25, 8, 33, 9).millisecondsSinceEpoch,
);

/// What the raw SQLite file of an extracted backup holds, read before drift
/// runs any migration.
typedef _Inspection = ({
  int userVersion,
  Set<String> tables,
  List<String> settingKeys,
  List<String> categorySlugs,
});

Future<_Inspection> _inspect(File sqlite) async {
  late _Inspection result;
  final db = AppDatabase(
    NativeDatabase(
      sqlite,
      setup: (raw) {
        result = (
          userVersion: raw.userVersion,
          tables: {
            for (final row in raw.select(
              "SELECT name FROM sqlite_master WHERE type = 'table' "
              "AND name NOT LIKE 'sqlite_%'",
            ))
              row['name'] as String,
          },
          settingKeys: [
            for (final row in raw.select('SELECT key FROM settings'))
              row['key'] as String,
          ],
          categorySlugs: [
            for (final row in raw.select('SELECT slug FROM categories'))
              row['slug'] as String,
          ],
        );
      },
    ),
  );
  await db.customSelect('SELECT 1').get();
  await db.close();
  return result;
}

void main() {
  // The extracted copy opens as a second AppDatabase.
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late AppDatabase db;
  late Directory temp;
  late BackupService service;

  Directory exportDir() =>
      Directory('${temp.path}/${BackupService.exportFolder}');

  /// Whether the export folder is gone or empty.
  bool exportDirEmpty() =>
      !exportDir().existsSync() || exportDir().listSync().isEmpty;

  setUp(() async {
    db = openTestDatabase();
    await db
        .into(db.settings)
        .insert(
          SettingsCompanion.insert(key: 'onboardingDone', valueJson: 'true'),
        );
    await db
        .into(db.categories)
        .insert(
          CategoriesCompanion.insert(
            id: 'cat-backup',
            name: 'Backup test',
            iconKey: 'tag',
            colorToken: 'catFood',
            slug: 'backup-test',
          ),
        );
    temp = await Directory.systemTemp.createTemp('backup_service_test');
    service = BackupService(
      () => db,
      tempDirectory: () async => temp,
      databaseFile: () async => File('${temp.path}/budgetmane.sqlite'),
    );
  });

  tearDown(() async {
    await db.close();
    if (temp.existsSync()) await temp.delete(recursive: true);
  });

  test('writes a zip of the manifest and a VACUUM INTO copy', () async {
    late Archive archive;
    final out = Directory('${temp.path}/out')..createSync();
    String? deliveredPath;

    final name = await service.export(
      manifest: _manifest,
      fileName: _fileName,
      deliver: (zipPath) async {
        deliveredPath = zipPath;
        archive = ZipDecoder().decodeBytes(await File(zipPath).readAsBytes());
        return true;
      },
    );

    expect(name, _fileName);
    expect(deliveredPath, endsWith('/$_fileName'));
    expect(
      [for (final f in archive.files) f.name],
      unorderedEquals([
        BackupService.manifestEntry,
        BackupService.databaseEntry,
      ]),
    );

    final manifest = archive.findFile(BackupService.manifestEntry)!;
    expect(jsonDecode(utf8.decode(manifest.content)), {
      'format': 1,
      'schemaVersion': 4,
      'appVersion': '0.1.0+1',
      'exportedAt': '2026-10-25T08:33:09.000Z',
    });

    final sqlite = File(
      '${out.path}/extracted.sqlite',
    )..writeAsBytesSync(archive.findFile(BackupService.databaseEntry)!.content);
    final inspection = await _inspect(sqlite);
    expect(inspection.userVersion, db.schemaVersion);
    expect(inspection.userVersion, 4);
    expect(inspection.tables, {..._v1Tables, 'merchant_rules'});
    expect(inspection.settingKeys, contains('onboardingDone'));
    expect(inspection.categorySlugs, contains('backup-test'));

    expect(exportDirEmpty(), isTrue);
  });

  test('removes a leftover VACUUM INTO target first', () async {
    exportDir().createSync();
    File('${exportDir().path}/${BackupService.copyFileName}')
        .writeAsStringSync('left over');
    File('${exportDir().path}/old.zip').writeAsStringSync('left over');

    final name = await service.export(
      manifest: _manifest,
      fileName: _fileName,
      deliver: (_) async => true,
    );

    expect(name, _fileName);
    expect(exportDirEmpty(), isTrue);
  });

  test('a cancelled delivery returns null and cleans up', () async {
    var sawZip = false;
    final name = await service.export(
      manifest: _manifest,
      fileName: _fileName,
      deliver: (zipPath) async {
        sawZip = File(zipPath).existsSync();
        return false;
      },
    );
    expect(sawZip, isTrue);
    expect(name, isNull);
    expect(exportDirEmpty(), isTrue);
  });

  test('a delivery failure is rethrown and cleans up', () async {
    await expectLater(
      service.export(
        manifest: _manifest,
        fileName: _fileName,
        deliver: (_) async => throw StateError('no space'),
      ),
      throwsStateError,
    );
    expect(exportDirEmpty(), isTrue);
  });

  test('a VACUUM INTO failure throws a DataError and cleans up', () async {
    var delivered = false;
    // SQLite refuses VACUUM inside a transaction.
    await expectLater(
      db.transaction(
        () => service.export(
          manifest: _manifest,
          fileName: _fileName,
          deliver: (_) async => delivered = true,
        ),
      ),
      throwsA(isA<DataError>()),
    );
    expect(delivered, isFalse);
    expect(exportDirEmpty(), isTrue);
    // The database is untouched.
    final keys = await db.select(db.settings).get();
    expect([for (final r in keys) r.key], contains('onboardingDone'));
  });

  test('a temp directory failure throws a DataError', () async {
    final failing = BackupService(
      () => db,
      tempDirectory: () async => throw const FileSystemException('no temp'),
      databaseFile: () async => File('${temp.path}/budgetmane.sqlite'),
    );
    await expectLater(
      failing.export(
        manifest: _manifest,
        fileName: _fileName,
        deliver: (_) async => true,
      ),
      throwsA(isA<DataError>()),
    );
  });
}
