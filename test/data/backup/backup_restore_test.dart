import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:budgetmane/data/backup/backup_service.dart';
import 'package:budgetmane/data/backup/restore_host.dart';
import 'package:budgetmane/data/db/app_database.dart';
import 'package:budgetmane/data/repositories/settings_repository.dart';
import 'package:budgetmane/domain/backup/model/backup_manifest.dart';
import 'package:budgetmane/domain/settings/model/app_settings.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' as raw;

import '../../support/fixed_clock.dart';

/// A [RestoreHost] that records each call, in order, and runs the database
/// swap over real files.
class _RecordingHost implements RestoreHost {
  _RecordingHost(this.current, this.dbFile);

  AppDatabase current;
  final File dbFile;
  final List<String> calls = [];

  /// Every instance this host opened, closed in tearDown.
  final List<AppDatabase> opened = [];

  bool available = false;

  /// Throws from the named call (once, unless [failAlways]).
  final Map<String, Object> failures = {};
  bool failAlways = false;

  /// Runs at the named call, before it acts.
  final Map<String, void Function()> at = {};

  /// When set, `openDatabase` never completes.
  bool openNever = false;

  AppSettings? adopted;

  void _record(String call) {
    calls.add(call);
    at[call.split('(').first]?.call();
    final name = call.split('(').first;
    final failure = failAlways ? failures[name] : failures.remove(name);
    if (failure != null) throw failure;
  }

  @override
  void setRestoring(bool restoring) => _record('setRestoring($restoring)');

  @override
  Future<void> holdDrainLock() async => _record('holdDrainLock');

  @override
  void releaseDrainLock() => _record('releaseDrainLock');

  @override
  Future<void> pauseEvaluator() async => _record('pauseEvaluator');

  @override
  void resumeEvaluator() => _record('resumeEvaluator');

  @override
  bool captureAvailable() {
    _record('captureAvailable');
    return available;
  }

  @override
  Future<void> closeDatabase() async {
    _record('closeDatabase');
    await current.close();
  }

  @override
  Future<AppDatabase> openDatabase() async {
    _record('openDatabase');
    if (openNever) await Completer<void>().future;
    final db = current = AppDatabase(NativeDatabase(dbFile));
    opened.add(db);
    await db.customSelect('SELECT 1').get();
    return db;
  }

  @override
  Future<void> invalidate(AppSettings? adopted) async {
    _record('invalidate');
    this.adopted = adopted;
  }

  @override
  void drain() => _record('drain');
}

const _happyOrder = [
  'setRestoring(true)',
  'holdDrainLock',
  'pauseEvaluator',
  'captureAvailable',
  'closeDatabase',
  'openDatabase',
  'invalidate',
  'resumeEvaluator',
  'releaseDrainLock',
  'setRestoring(false)',
  'drain',
];

Future<void> _insertCategory(AppDatabase db, String slug) => db
    .into(db.categories)
    .insert(
      CategoriesCompanion.insert(
        id: 'cat-$slug',
        name: slug,
        iconKey: 'tag',
        colorToken: 'catFood',
        slug: slug,
      ),
    );

Future<List<String>> _slugs(AppDatabase db) async => [
  for (final row in await db.select(db.categories).get()) row.slug,
];

/// The slugs in the database file at [file], read and closed.
Future<List<String>> _slugsIn(File file) async {
  final db = AppDatabase(NativeDatabase(file));
  try {
    return await _slugs(db);
  } finally {
    await db.close();
  }
}

List<int> _zip(Map<String, List<int>> entries) {
  final archive = Archive();
  for (final MapEntry(:key, :value) in entries.entries) {
    archive.addFile(ArchiveFile.bytes(key, value));
  }
  return ZipEncoder().encodeBytes(archive);
}

List<int> _manifestBytes(Object? json) => utf8.encode(jsonEncode(json));

Map<String, Object> _manifest({int schemaVersion = 4}) => {
  'format': 1,
  'schemaVersion': schemaVersion,
  'appVersion': '0.1.0+1',
  'exportedAt': '2026-10-25T08:33:09.000Z',
};

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  final clock = FixedClock(
    localMs(ist, 2026, 10, 25, 14, 3),
    offsetAt: fixedZone(ist),
  );

  late Directory temp;
  late Directory appDir;
  late File dbFile;
  late AppDatabase db;
  late _RecordingHost host;
  late BackupService service;

  /// The exported backup zip of the source install, and its raw database.
  late File backupZip;
  late List<int> backupDbBytes;

  File beside(String name) => File('${appDir.path}/$name');
  late File marker;
  late File copy;
  late File tmp;
  late File incoming;

  Set<String> listing() => {
    for (final e in appDir.listSync())
      e.uri.pathSegments.lastWhere((s) => s.isNotEmpty),
  };

  bool restoreWorkGone() {
    final work = Directory('${temp.path}/tmp/${BackupService.restoreFolder}');
    return !work.existsSync();
  }

  Future<bool> Function(String) pickBytes(List<int> bytes) => (path) async {
    File(path).writeAsBytesSync(bytes);
    return true;
  };

  Future<bool> pickBackup(String path) async {
    backupZip.copySync(path);
    return true;
  }

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('backup_restore_test');
    appDir = Directory('${temp.path}/app')..createSync();
    Directory('${temp.path}/tmp').createSync();
    dbFile = File('${appDir.path}/budgetmane.sqlite');
    marker = beside(BackupService.markerFileName);
    copy = beside(BackupService.restoreCopyFileName);
    tmp = beside(BackupService.copyTmpFileName);
    incoming = beside(BackupService.incomingFileName);

    // The source install, exported.
    final srcDir = Directory('${temp.path}/src')..createSync();
    final src = AppDatabase(NativeDatabase(File('${srcDir.path}/src.sqlite')));
    await _insertCategory(src, 'restored');
    await SettingsRepository(src).save(
      AppSettings(
        onboardingDone: true,
        readSms: true,
        notificationAccessAsked: true,
      ),
    );
    final exporter = BackupService(
      () => src,
      tempDirectory: () async => Directory('${temp.path}/tmp'),
      databaseFile: () async => File('${srcDir.path}/src.sqlite'),
    );
    backupZip = File('${temp.path}/backup.zip');
    await exporter.export(
      manifest: BackupManifest(
        schemaVersion: src.schemaVersion,
        appVersion: '0.1.0+1',
        exportedAtUtcMs: clock.nowUtcMs(),
      ),
      fileName: 'b.zip',
      deliver: (zipPath) async {
        File(zipPath).copySync(backupZip.path);
        return true;
      },
    );
    final rawCopy = File('${srcDir.path}/raw.sqlite');
    await src.customStatement('VACUUM INTO ?', [rawCopy.path]);
    backupDbBytes = rawCopy.readAsBytesSync();
    await src.close();

    // This install.
    db = AppDatabase(NativeDatabase(dbFile));
    await _insertCategory(db, 'original');
    await SettingsRepository(db).save(AppSettings(onboardingDone: true));
    host = _RecordingHost(db, dbFile);
    service = BackupService(
      () => host.current,
      tempDirectory: () async => Directory('${temp.path}/tmp'),
      databaseFile: () async => dbFile,
    );
  });

  tearDown(() async {
    await db.close();
    for (final d in host.opened) {
      await d.close();
    }
    if (temp.existsSync()) await temp.delete(recursive: true);
  });

  group('validation', () {
    test('an exported v4 zip passes and waits beside the database', () async {
      final candidate = await service.prepareRestore(pickBackup);
      expect(candidate, isNotNull);
      expect(candidate!.schemaVersion, 4);
      expect(candidate.exportedAtUtcMs, clock.nowUtcMs());
      expect(candidate.file.absolute.uri, incoming.absolute.uri);
      expect(incoming.existsSync(), isTrue);
      expect(restoreWorkGone(), isTrue);
      await candidate.discard();
      expect(incoming.existsSync(), isFalse);
    });

    test('a cancelled pick returns null and changes nothing', () async {
      final before = listing();
      expect(await service.prepareRestore((_) async => false), isNull);
      expect(listing(), before);
      expect(restoreWorkGone(), isTrue);
    });

    test('a failed pick is refused as invalid', () async {
      await expectLater(
        service.prepareRestore((_) async => throw const FileSystemException()),
        throwsA(
          isA<BackupRefused>().having(
            (e) => e.reason,
            'reason',
            RestoreRefusal.invalid,
          ),
        ),
      );
    });

    group('refusals change nothing', () {
      late List<int> dbBytes;
      late Set<String> before;

      setUp(() {
        dbBytes = dbFile.readAsBytesSync();
        before = listing();
      });

      Future<void> expectRefused(
        List<int> zipBytes,
        RestoreRefusal reason,
      ) async {
        await expectLater(
          service.prepareRestore(pickBytes(zipBytes)),
          throwsA(
            isA<BackupRefused>().having((e) => e.reason, 'reason', reason),
          ),
        );
        expect(dbFile.readAsBytesSync(), dbBytes);
        expect(listing(), before);
        expect(restoreWorkGone(), isTrue);
        expect(await _slugs(db), ['original']);
      }

      List<int> dbWith(void Function(raw.Database) change) {
        final f = File('${temp.path}/edited.sqlite')
          ..writeAsBytesSync(backupDbBytes);
        final r = raw.sqlite3.open(f.path);
        try {
          change(r);
        } finally {
          r.close();
        }
        final bytes = f.readAsBytesSync();
        f.deleteSync();
        return bytes;
      }

      test('a newer schema', () async {
        await expectRefused(
          _zip({
            'manifest.json': _manifestBytes(_manifest(schemaVersion: 5)),
            'budgetmane.sqlite': backupDbBytes,
          }),
          RestoreRefusal.newer,
        );
      });

      test('not a zip', () async {
        await expectRefused(
          utf8.encode('not a zip at all'),
          RestoreRefusal.invalid,
        );
      });

      test('no manifest.json', () async {
        await expectRefused(
          _zip({'budgetmane.sqlite': backupDbBytes}),
          RestoreRefusal.invalid,
        );
      });

      test('no budgetmane.sqlite', () async {
        await expectRefused(
          _zip({'manifest.json': _manifestBytes(_manifest())}),
          RestoreRefusal.invalid,
        );
      });

      test('a manifest that is not JSON', () async {
        await expectRefused(
          _zip({
            'manifest.json': utf8.encode('{format: 1'),
            'budgetmane.sqlite': backupDbBytes,
          }),
          RestoreRefusal.invalid,
        );
      });

      test('a manifest that is not an object', () async {
        await expectRefused(
          _zip({
            'manifest.json': _manifestBytes([1, 2]),
            'budgetmane.sqlite': backupDbBytes,
          }),
          RestoreRefusal.invalid,
        );
      });

      test('format 2', () async {
        await expectRefused(
          _zip({
            'manifest.json': _manifestBytes({..._manifest(), 'format': 2}),
            'budgetmane.sqlite': backupDbBytes,
          }),
          RestoreRefusal.invalid,
        );
      });

      test('schemaVersion missing, non-int or below 1', () async {
        for (final version in [null, '2', 0]) {
          final json = {..._manifest()}..remove('schemaVersion');
          if (version != null) json['schemaVersion'] = version;
          await expectRefused(
            _zip({
              'manifest.json': _manifestBytes(json),
              'budgetmane.sqlite': backupDbBytes,
            }),
            RestoreRefusal.invalid,
          );
        }
      });

      test('a database that fails integrity_check', () async {
        await expectRefused(
          _zip({
            'manifest.json': _manifestBytes(_manifest()),
            'budgetmane.sqlite': utf8.encode('SQLite format 3 but not really'),
          }),
          RestoreRefusal.invalid,
        );
        final truncated = backupDbBytes.sublist(0, backupDbBytes.length ~/ 2);
        await expectRefused(
          _zip({
            'manifest.json': _manifestBytes(_manifest()),
            'budgetmane.sqlite': truncated,
          }),
          RestoreRefusal.invalid,
        );
      });

      test('a user_version other than the manifest', () async {
        await expectRefused(
          _zip({
            'manifest.json': _manifestBytes(_manifest(schemaVersion: 1)),
            'budgetmane.sqlite': backupDbBytes,
          }),
          RestoreRefusal.invalid,
        );
      });

      test('a missing v1 table', () async {
        await expectRefused(
          _zip({
            'manifest.json': _manifestBytes(_manifest()),
            'budgetmane.sqlite': dbWith(
              (r) => r.execute('DROP TABLE award_unlocks'),
            ),
          }),
          RestoreRefusal.invalid,
        );
      });
    });
  });

  group('restore', () {
    Future<RestoreCandidate> prepare() async =>
        (await service.prepareRestore(pickBackup))!;

    void expectNoRestoreFiles() {
      expect(marker.existsSync(), isFalse, reason: 'marker');
      expect(copy.existsSync(), isFalse, reason: 'copy');
      expect(tmp.existsSync(), isFalse, reason: 'tmp');
      expect(incoming.existsSync(), isFalse, reason: 'incoming');
    }

    test('runs steps 1–9 in order and replaces every row', () async {
      final candidate = await prepare();
      final seen = <String, Object>{};
      host.at['closeDatabase'] = () => seen['close'] = (
        marker: marker.existsSync(),
        copy: copy.existsSync(),
        tmp: tmp.existsSync(),
      );
      host.at['invalidate'] = () => seen['invalidate'] = marker.existsSync();
      host.at['releaseDrainLock'] = () =>
          seen['release'] = (marker.existsSync(), copy.existsSync());

      final outcome = await service.restore(candidate, host, clock);

      expect(outcome, RestoreOutcome.restored);
      expect(host.calls, _happyOrder);
      expect(seen['close'], (marker: true, copy: true, tmp: false));
      expect(seen['invalidate'], isTrue);
      expect(seen['release'], (false, false));
      expectNoRestoreFiles();
      expect(await _slugs(host.current), ['restored']);
      // Capture was not available in step 1.
      final settings = await SettingsRepository(host.current).load();
      expect(settings.onboardingDone, isTrue);
      expect(settings.readSms, isFalse);
      expect(settings.notificationAccessAsked, isFalse);
      expect(host.adopted, settings);
      // Step 6 applied the registry.
      expect(
        await host.current.select(host.current.senderRules).get(),
        isNotEmpty,
      );
    });

    test('with capture available, readSms stays on', () async {
      host.available = true;
      final outcome = await service.restore(await prepare(), host, clock);
      expect(outcome, RestoreOutcome.restored);
      final settings = await SettingsRepository(host.current).load();
      expect(settings.readSms, isTrue);
      expect(settings.notificationAccessAsked, isFalse);
    });

    test('a v2 backup migrates to v4 with an empty merchant_rules', () async {
      final v2 = File('${temp.path}/v2.sqlite')
        ..writeAsBytesSync(backupDbBytes);
      final r = raw.sqlite3.open(v2.path);
      r
        ..execute('DROP TABLE merchant_rules')
        ..userVersion = 2;
      r.close();
      final candidate = (await service.prepareRestore(
        pickBytes(
          _zip({
            'manifest.json': _manifestBytes(_manifest(schemaVersion: 2)),
            'budgetmane.sqlite': v2.readAsBytesSync(),
          }),
        ),
      ))!;
      expect(candidate.schemaVersion, 2);

      final outcome = await service.restore(candidate, host, clock);

      expect(outcome, RestoreOutcome.restored);
      final version = await host.current
          .customSelect('PRAGMA user_version')
          .getSingle();
      expect(version.data.values.single, 4);
      expect(
        await host.current.select(host.current.merchantRules).get(),
        isEmpty,
      );
      expect(await _slugs(host.current), ['restored', 'investments']);
    });

    test('a v3 backup migrates to v4 and gets Investments', () async {
      final v3 = File('${temp.path}/v3.sqlite')
        ..writeAsBytesSync(backupDbBytes);
      final r = raw.sqlite3.open(v3.path);
      r.userVersion = 3;
      r.close();
      final candidate = (await service.prepareRestore(
        pickBytes(
          _zip({
            'manifest.json': _manifestBytes(_manifest(schemaVersion: 3)),
            'budgetmane.sqlite': v3.readAsBytesSync(),
          }),
        ),
      ))!;
      expect(candidate.schemaVersion, 3);

      final outcome = await service.restore(candidate, host, clock);

      expect(outcome, RestoreOutcome.restored);
      final version = await host.current
          .customSelect('PRAGMA user_version')
          .getSingle();
      expect(version.data.values.single, 4);
      expect(await _slugs(host.current), ['restored', 'investments']);
    });

    test('a v1 backup migrates to v4', () async {
      final v1 = File('${temp.path}/v1.sqlite')
        ..writeAsBytesSync(backupDbBytes);
      final r = raw.sqlite3.open(v1.path);
      r
        ..execute('DROP TABLE merchant_rules')
        ..execute('ALTER TABLE transactions DROP COLUMN captured_at')
        ..userVersion = 1;
      r.close();
      final candidate = (await service.prepareRestore(
        pickBytes(
          _zip({
            'manifest.json': _manifestBytes(_manifest(schemaVersion: 1)),
            'budgetmane.sqlite': v1.readAsBytesSync(),
          }),
        ),
      ))!;
      expect(candidate.schemaVersion, 1);

      final outcome = await service.restore(candidate, host, clock);

      expect(outcome, RestoreOutcome.restored);
      final version = await host.current
          .customSelect('PRAGMA user_version')
          .getSingle();
      expect(version.data.values.single, 4);
      final columns = await host.current
          .customSelect("SELECT name FROM pragma_table_info('transactions')")
          .get();
      expect([
        for (final c in columns) c.data['name'],
      ], contains('captured_at'));
      expect(await _slugs(host.current), ['restored', 'investments']);
    });

    test('a failure in steps 1–3 (VACUUM INTO) leaves the database '
        'untouched', () async {
      final candidate = await prepare();
      // VACUUM INTO cannot write over a directory.
      Directory(tmp.path).createSync();
      File('${tmp.path}/x').writeAsStringSync('x');

      final outcome = await service.restore(candidate, host, clock);

      expect(outcome, RestoreOutcome.rolledBack);
      expect(host.calls, [
        'setRestoring(true)',
        'holdDrainLock',
        'pauseEvaluator',
        'captureAvailable',
        'resumeEvaluator',
        'releaseDrainLock',
        'setRestoring(false)',
      ]);
      expect(marker.existsSync(), isFalse);
      expect(copy.existsSync(), isFalse);
      expect(incoming.existsSync(), isFalse);
      expect(await _slugs(db), ['original']);
    });

    test('a failure in step 3 reopens and invalidates', () async {
      final candidate = await prepare();
      host.failures['closeDatabase'] = StateError('close failed');

      final outcome = await service.restore(candidate, host, clock);

      expect(outcome, RestoreOutcome.rolledBack);
      expect(host.calls, [
        'setRestoring(true)',
        'holdDrainLock',
        'pauseEvaluator',
        'captureAvailable',
        'closeDatabase',
        'openDatabase',
        'invalidate',
        'resumeEvaluator',
        'releaseDrainLock',
        'setRestoring(false)',
      ]);
      expect(host.adopted, isNull);
      expectNoRestoreFiles();
      expect(await _slugs(host.current), ['original']);
    });

    test('a failure in steps 4–6 puts the copy back', () async {
      final candidate = await prepare();
      host.failures['openDatabase'] = StateError('migration failed');

      final outcome = await service.restore(candidate, host, clock);

      expect(outcome, RestoreOutcome.rolledBack);
      expect(host.calls, [
        'setRestoring(true)',
        'holdDrainLock',
        'pauseEvaluator',
        'captureAvailable',
        'closeDatabase',
        'openDatabase',
        'closeDatabase',
        'openDatabase',
        'invalidate',
        'resumeEvaluator',
        'releaseDrainLock',
        'setRestoring(false)',
      ]);
      expect(host.adopted, isNull);
      expectNoRestoreFiles();
      expect(await _slugs(host.current), ['original']);
    });

    test('a sidecar that cannot be deleted in step 4 rolls back before the '
        'swap', () async {
      final candidate = await prepare();
      // A non-empty directory where the -wal file goes cannot be deleted.
      final wal = Directory('${dbFile.path}-wal')..createSync();
      File('${wal.path}/x').writeAsStringSync('x');

      final outcome = await service.restore(candidate, host, clock);

      expect(outcome, RestoreOutcome.rolledBack);
      expect(host.calls, [
        'setRestoring(true)',
        'holdDrainLock',
        'pauseEvaluator',
        'captureAvailable',
        'closeDatabase',
        'closeDatabase',
        'openDatabase',
        'invalidate',
        'resumeEvaluator',
        'releaseDrainLock',
        'setRestoring(false)',
      ]);
      expect(marker.existsSync(), isFalse);
      expect(copy.existsSync(), isFalse);
      expect(incoming.existsSync(), isFalse);
      expect(await _slugs(host.current), ['original']);
      wal.deleteSync(recursive: true);
    });

    test('a failed put-back keeps the copy and marker for recovery', () async {
      final candidate = await prepare();
      host.at['openDatabase'] = () {
        // The put-back rename cannot replace a non-empty directory.
        dbFile.deleteSync();
        Directory(dbFile.path).createSync();
        File('${dbFile.path}/x').writeAsStringSync('x');
      };
      host.failures['openDatabase'] = StateError('migration failed');

      final outcome = await service.restore(candidate, host, clock);

      expect(outcome, RestoreOutcome.needsRestart);
      expect(host.calls, [
        'setRestoring(true)',
        'holdDrainLock',
        'pauseEvaluator',
        'captureAvailable',
        'closeDatabase',
        'openDatabase',
        'closeDatabase',
        'releaseDrainLock',
      ]);
      expect(marker.existsSync(), isTrue);
      expect(copy.existsSync(), isTrue);
      expect(await _slugsIn(copy), ['original']);

      // A second restore in the same session does not start.
      host.calls.clear();
      Directory(dbFile.path).deleteSync(recursive: true);
      final again = await service.restore(await prepare(), host, clock);
      expect(again, RestoreOutcome.needsRestart);
      expect(host.calls, isEmpty);
      expect(incoming.existsSync(), isFalse);
    });

    test(
      'a failure in steps 7–9 keeps the restore and finishes the steps',
      () async {
        final candidate = await prepare();
        host.failures['invalidate'] = StateError('invalidate failed');

        final outcome = await service.restore(candidate, host, clock);

        expect(outcome, RestoreOutcome.restoredWithErrors);
        expect(host.calls, _happyOrder);
        expectNoRestoreFiles();
        expect(await _slugs(host.current), ['restored']);
      },
    );

    test('an existing marker means no restore starts', () async {
      final candidate = await prepare();
      marker.writeAsStringSync('1');

      final outcome = await service.restore(candidate, host, clock);

      expect(outcome, RestoreOutcome.needsRestart);
      expect(host.calls, isEmpty);
      expect(incoming.existsSync(), isFalse);
      expect(await _slugs(db), ['original']);
    });

    test('kill test: killed between the swap and the migration, the next '
        'launch puts the pre-restore database back', () async {
      final candidate = await prepare();
      host.openNever = true;
      unawaited(service.restore(candidate, host, clock));
      for (var i = 0; i < 200 && !host.calls.contains('openDatabase'); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      expect(host.calls.last, 'openDatabase');
      // The swap happened: the file holds the backup.
      expect(marker.existsSync(), isTrue);
      expect(await _slugsIn(dbFile), ['restored']);
      File('${dbFile.path}-journal').writeAsStringSync('stale');

      // Next launch.
      expect(await BackupService.recoverOnLaunch(dbFile), isTrue);

      expect(marker.existsSync(), isFalse);
      expect(copy.existsSync(), isFalse);
      expect(File('${dbFile.path}-journal').existsSync(), isFalse);
      expect(await _slugsIn(dbFile), ['original']);
      final reopened = AppDatabase(NativeDatabase(dbFile));
      final settings = await SettingsRepository(reopened).load();
      await reopened.close();
      expect(settings.onboardingDone, isTrue);
    });
  });

  group('recoverOnLaunch', () {
    setUp(() => db.close());

    test('a marker with a corrupt copy keeps the current database', () async {
      marker.writeAsStringSync('1');
      copy.writeAsStringSync('not a database');
      expect(await BackupService.recoverOnLaunch(dbFile), isFalse);
      expect(marker.existsSync(), isFalse);
      expect(copy.existsSync(), isFalse);
      expect(await _slugsIn(dbFile), ['original']);
    });

    test('a marker without a copy keeps the current database', () async {
      marker.writeAsStringSync('1');
      expect(await BackupService.recoverOnLaunch(dbFile), isFalse);
      expect(marker.existsSync(), isFalse);
      expect(await _slugsIn(dbFile), ['original']);
    });

    test('leftovers without a marker are deleted quietly', () async {
      tmp.writeAsStringSync('tmp');
      File(dbFile.path).copySync(copy.path);
      incoming.writeAsStringSync('incoming');
      expect(await BackupService.recoverOnLaunch(dbFile), isFalse);
      expect(tmp.existsSync(), isFalse);
      expect(copy.existsSync(), isFalse);
      expect(incoming.existsSync(), isFalse);
      expect(await _slugsIn(dbFile), ['original']);
    });

    test('nothing to do returns false and changes nothing', () async {
      final before = listing();
      expect(await BackupService.recoverOnLaunch(dbFile), isFalse);
      expect(listing(), before);
    });
  });
}
