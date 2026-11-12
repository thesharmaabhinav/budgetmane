import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart' as raw;

import '../../domain/backup/model/backup_manifest.dart';
import '../../domain/backup/model/restore_outcome.dart';
import '../../domain/backup/rules/check_manifest.dart';
import '../../domain/settings/model/app_settings.dart';
import '../../domain/time/model/clock.dart';
import '../db/app_database.dart';
import '../errors/data_error.dart';
import '../repositories/sender_repository.dart';
import '../repositories/settings_repository.dart';
import 'restore_host.dart';

export '../../domain/backup/model/restore_outcome.dart';

/// The app's temp directory, from `path_provider`.
Future<Directory> platformTempDirectory() => getTemporaryDirectory();

/// A picked file was refused before anything changed (AD-11 Validation).
final class BackupRefused implements Exception {
  const BackupRefused(this.reason);

  final RestoreRefusal reason;

  @override
  String toString() => 'BackupRefused(${reason.name})';
}

/// A validated backup database waiting beside the app's database, from
/// [BackupService.prepareRestore], until it is restored or [discard]ed.
final class RestoreCandidate {
  RestoreCandidate._(this.file, this.schemaVersion, this.exportedAtUtcMs);

  /// `restore-incoming.sqlite`, beside the database file.
  final File file;

  /// The backup's drift schema version (its `PRAGMA user_version`).
  final int schemaVersion;

  /// The manifest's `exportedAt`, in UTC epoch milliseconds, or null when
  /// it is missing or unparsable.
  final int? exportedAtUtcMs;

  /// Deletes the waiting file. Never throws.
  Future<void> discard() => BackupService._deleteFileQuietly(file);
}

/// Writes backup zips (Story 6.2) and restores them (Story 6.4, AD-11).
///
/// Every export works in `<temp>/backup-export/`, which is wiped before the
/// export starts and deleted when it ends, whatever the outcome. A restore
/// reads the picked zip in `<temp>/backup-restore/`, wiped the same way, and
/// keeps every other file it makes beside the database file.
class BackupService {
  BackupService(
    this._database, {
    required this.tempDirectory,
    required this.databaseFile,
  });

  /// The current database. A getter, so the service never holds an instance
  /// a restore has closed.
  final AppDatabase Function() _database;

  /// The directory [exportFolder] and [restoreFolder] are made in.
  final Future<Directory> Function() tempDirectory;

  /// The database's file; the restore files live beside it.
  final Future<File> Function() databaseFile;

  /// The export's working folder, under the temp directory.
  static const String exportFolder = 'backup-export';

  /// The `VACUUM INTO` target, inside [exportFolder].
  static const String copyFileName = 'budgetmane-export.sqlite';

  /// The zip entries.
  static const String manifestEntry = 'manifest.json';
  static const String databaseEntry = 'budgetmane.sqlite';

  /// Where a picked zip is read, under the temp directory.
  static const String restoreFolder = 'backup-restore';

  /// The picked zip's copy, inside [restoreFolder].
  static const String pickedFileName = 'picked.zip';

  /// The restore files, beside the database file (AD-11).
  static const String copyTmpFileName = 'restore-backup.sqlite.tmp';
  static const String restoreCopyFileName = 'restore-backup.sqlite';
  static const String markerFileName = 'restore-in-progress';
  static const String incomingFileName = 'restore-incoming.sqlite';

  /// The files SQLite keeps beside a database.
  static const List<String> _sidecarSuffixes = ['-wal', '-shm', '-journal'];

  /// Writes `<fileName>` (holding [manifestEntry] and a `VACUUM INTO` copy
  /// as [databaseEntry]) and passes its path to [deliver].
  ///
  /// Completes with [fileName] when [deliver] completes `true`, or `null`
  /// when it completes `false` (cancelled). A failure before delivery throws
  /// a [DataError]; a failure in [deliver] is rethrown as is. The working
  /// folder is deleted in every case.
  Future<String?> export({
    required BackupManifest manifest,
    required String fileName,
    required Future<bool> Function(String zipPath) deliver,
  }) async {
    final Directory dir;
    try {
      dir = Directory('${(await tempDirectory()).path}/$exportFolder');
    } catch (e, s) {
      throw DataError(e, s);
    }
    try {
      final zipPath = await _writeZip(dir, manifest, fileName);
      return await deliver(zipPath) ? fileName : null;
    } finally {
      await _deleteQuietly(dir);
    }
  }

  Future<String> _writeZip(
    Directory dir,
    BackupManifest manifest,
    String fileName,
  ) async {
    try {
      // Clears a leftover VACUUM INTO target or zip from a killed export.
      if (await dir.exists()) await dir.delete(recursive: true);
      await dir.create(recursive: true);
      final copy = File('${dir.path}/$copyFileName');
      // VACUUM INTO refuses an existing file, and must run outside a
      // transaction; it keeps `PRAGMA user_version`.
      await _database().customStatement('VACUUM INTO ?', [copy.path]);

      final zipPath = '${dir.path}/$fileName';
      final encoder = ZipFileEncoder()..create(zipPath);
      try {
        encoder.addArchiveFile(
          ArchiveFile.string(manifestEntry, jsonEncode(manifest.toJson())),
        );
        await encoder.addFile(copy, databaseEntry);
      } finally {
        await encoder.close();
      }
      return zipPath;
    } catch (e, s) {
      throw DataError(e, s);
    }
  }

  // ---------------------------------------------------------------- restore

  /// Lets the user pick a backup zip through [pick] (which copies it to the
  /// path it is given and completes `false` on cancel), then validates it
  /// before anything changes (AD-11 Validation).
  ///
  /// Completes with null when the pick was cancelled, or with a
  /// [RestoreCandidate] whose database waits as [incomingFileName] beside
  /// the database file. Throws [BackupRefused] for a newer backup
  /// ([RestoreRefusal.newer]) and for anything else that is not a readable
  /// backup, a failed pick included ([RestoreRefusal.invalid]); no
  /// extracted file is left behind then. The working folder is deleted in
  /// every case.
  Future<RestoreCandidate?> prepareRestore(
    Future<bool> Function(String zipPath) pick,
  ) async {
    Directory? work;
    File? incoming;
    try {
      work = Directory('${(await tempDirectory()).path}/$restoreFolder');
      if (await work.exists()) await work.delete(recursive: true);
      await work.create(recursive: true);
      final zipPath = '${work.path}/$pickedFileName';
      if (!await pick(zipPath)) return null;

      final db = await databaseFile();
      incoming = _beside(db, incomingFileName);
      final (schemaVersion, exportedAtUtcMs) = await _extract(
        zipPath,
        incoming,
      );
      if (!_isValidDatabase(incoming, schemaVersion)) {
        throw const BackupRefused(RestoreRefusal.invalid);
      }
      await _deleteSidecars(incoming);
      return RestoreCandidate._(incoming, schemaVersion, exportedAtUtcMs);
    } on BackupRefused catch (e) {
      _log('Backup refused: $e');
      await _discardIncoming(incoming);
      rethrow;
    } catch (e, s) {
      _log('Backup could not be read: $e\n$s');
      await _discardIncoming(incoming);
      throw const BackupRefused(RestoreRefusal.invalid);
    } finally {
      if (work != null) await _deleteQuietly(work);
    }
  }

  /// Checks the manifest of the zip at [zipPath], extracts its database to
  /// [incoming] (fsynced) and returns the manifest's `schemaVersion` and
  /// its `exportedAt` (null when missing or unparsable; never a refusal).
  Future<(int, int?)> _extract(String zipPath, File incoming) async {
    final input = InputFileStream(zipPath);
    try {
      final archive = ZipDecoder().decodeStream(input);
      final manifestFile = archive.findFile(manifestEntry);
      final dbFile = archive.findFile(databaseEntry);
      if (manifestFile == null || !manifestFile.isFile) {
        throw const BackupRefused(RestoreRefusal.invalid);
      }
      final Object? json;
      try {
        json = jsonDecode(utf8.decode(manifestFile.content));
      } on FormatException {
        throw const BackupRefused(RestoreRefusal.invalid);
      }
      final int schemaVersion;
      switch (checkManifest(json, _database().schemaVersion)) {
        case ManifestAccepted(schemaVersion: final v):
          schemaVersion = v;
        case ManifestNewer():
          throw const BackupRefused(RestoreRefusal.newer);
        case ManifestInvalid():
          throw const BackupRefused(RestoreRefusal.invalid);
      }
      if (dbFile == null || !dbFile.isFile) {
        throw const BackupRefused(RestoreRefusal.invalid);
      }
      await _deleteFileQuietly(incoming);
      await _deleteSidecars(incoming);
      final output = OutputFileStream(incoming.path);
      try {
        dbFile.writeContent(output);
      } finally {
        await output.close();
      }
      await _fsync(incoming);
      return (schemaVersion, manifestExportedAtUtcMs(json));
    } finally {
      await input.close();
    }
  }

  /// Whether [file], opened read-only, passes `integrity_check`, has
  /// `user_version` [schemaVersion] and holds every [backupRequiredTables].
  static bool _isValidDatabase(File file, int schemaVersion) =>
      _inspect(file, (db) {
        if (db.userVersion != schemaVersion) return false;
        final tables = {
          for (final row in db.select(
            "SELECT name FROM sqlite_master WHERE type = 'table'",
          ))
            row['name'] as String,
        };
        return tables.containsAll(backupRequiredTables);
      });

  /// Whether [file] opens read-only and passes `PRAGMA integrity_check`,
  /// and then [check]; false on any failure.
  static bool _inspect(File file, bool Function(raw.Database db) check) {
    if (!file.existsSync()) return false;
    raw.Database? db;
    try {
      db = raw.sqlite3.open(file.path, mode: raw.OpenMode.readOnly);
      final result = db.select('PRAGMA integrity_check');
      if (result.length != 1 || result.first.values.first != 'ok') {
        return false;
      }
      return check(db);
    } on Object catch (e) {
      _log('Database check failed: $e');
      return false;
    } finally {
      db?.close();
    }
  }

  static Future<void> _discardIncoming(File? incoming) async {
    if (incoming == null) return;
    await _deleteFileQuietly(incoming);
    await _deleteSidecars(incoming);
  }

  /// Replaces the database with [candidate]'s, running AD-11's import steps
  /// 1–9 in order through [host], with [clock] stamping step 6's sender
  /// rules.
  ///
  /// Never throws; failures are logged in debug builds and roll back as
  /// AD-11 says:
  /// - steps 1–3 leave the database untouched ([RestoreOutcome.rolledBack]);
  /// - steps 4–6 put the pre-restore copy back ([RestoreOutcome.rolledBack]),
  ///   or, when that fails, keep the copy and marker for startup recovery
  ///   and leave the flag set and the evaluator paused
  ///   ([RestoreOutcome.needsRestart]);
  /// - steps 7–9 keep the restore and still try the remaining steps
  ///   ([RestoreOutcome.restoredWithErrors]).
  ///
  /// When the marker already exists (an earlier put-back failed), nothing
  /// starts and it completes with [RestoreOutcome.needsRestart].
  Future<RestoreOutcome> restore(
    RestoreCandidate candidate,
    RestoreHost host,
    Clock clock,
  ) async {
    final File db;
    try {
      db = await databaseFile();
      if (await _beside(db, markerFileName).exists()) {
        _log('Restore not started: a restore marker exists.');
        await candidate.discard();
        return RestoreOutcome.needsRestart;
      }
    } on Object catch (e, s) {
      _log('Restore could not start: $e\n$s');
      await candidate.discard();
      return RestoreOutcome.rolledBack;
    }
    final tmp = _beside(db, copyTmpFileName);
    final copy = _beside(db, restoreCopyFileName);
    final marker = _beside(db, markerFileName);

    var flagSet = false;
    var lockHeld = false;
    var paused = false;
    var closed = false;
    final bool captureAvailable;

    // Steps 1–3: a failure leaves the database untouched.
    try {
      // 1. Flag, drain lock, evaluator, and the capture state for step 6.
      host.setRestoring(true);
      flagSet = true;
      await host.holdDrainLock();
      lockHeld = true;
      await host.pauseEvaluator();
      paused = true;
      captureAvailable = host.captureAvailable();

      // 2. The pre-restore copy, fsynced and renamed, and only then the
      // marker.
      await _deleteFileQuietly(tmp);
      await _deleteFileQuietly(copy);
      await _database().customStatement('VACUUM INTO ?', [tmp.path]);
      await _fsync(tmp);
      await tmp.rename(copy.path);
      await _writeMarker(marker);

      // 3. Close the database.
      closed = true;
      await host.closeDatabase();
    } on Object catch (e, s) {
      _log('Restore failed before the swap: $e\n$s');
      await _quietly(() => marker.delete());
      await _deleteFileQuietly(copy);
      await _deleteFileQuietly(tmp);
      await candidate.discard();
      if (closed) {
        await _quietly(host.openDatabase);
        await _quietly(() => host.invalidate(null));
      }
      if (paused) _quietlySync(host.resumeEvaluator);
      if (lockHeld) _quietlySync(host.releaseDrainLock);
      if (flagSet) _quietlySync(() => host.setRestoring(false));
      return RestoreOutcome.rolledBack;
    }

    // Steps 4–6: a failure puts the copy back.
    final AppSettings reconciled;
    var swapped = false;
    try {
      // 4. Drop the sidecars and swap the validated file in. A sidecar that
      // can't be deleted would be replayed onto the backup: roll back.
      await _deleteSidecars(db, strict: true);
      await candidate.file.rename(db.path);
      swapped = true;

      // 5. Open and migrate.
      final opened = await host.openDatabase();

      // 6. Reconcile settings and sender rules over the restored database,
      // with the capture state read in step 1 and no channel call
      // (the AD-3 exception). PendingStore is left alone.
      final settingsRepository = SettingsRepository(opened);
      final restored = await settingsRepository.load();
      reconciled = restored.copyWith(
        readSms: captureAvailable && restored.readSms,
        notificationAccessAsked: false,
      );
      await settingsRepository.save(reconciled);
      await SenderRepository(opened, clock).applyRegistry();
    } on Object catch (e, s) {
      _log('Restore failed after the swap: $e\n$s');
      await _quietly(host.closeDatabase);
      await candidate.discard();
      try {
        // Before the swap the file is still the pre-restore database, with
        // its own sidecars: nothing to put back.
        if (swapped) {
          await _deleteSidecars(db, strict: true);
          await copy.rename(db.path);
        }
      } on Object catch (e, s) {
        // The copy and the marker stay for startup recovery; the flag stays
        // set and the evaluator paused until the app restarts.
        _log('Restore could not put the database back: $e\n$s');
        _quietlySync(host.releaseDrainLock);
        return RestoreOutcome.needsRestart;
      }
      var reopened = true;
      try {
        await host.openDatabase();
        await host.invalidate(null);
      } on Object catch (e, s) {
        _log('Restore could not reopen the database: $e\n$s');
        reopened = false;
      }
      if (reopened) _quietlySync(host.resumeEvaluator);
      await _quietly(() => marker.delete());
      await _deleteFileQuietly(copy);
      _quietlySync(host.releaseDrainLock);
      if (!reopened) {
        // The data is back on disk, but this session has no database: the
        // flag stays set and the evaluator paused until a restart.
        return RestoreOutcome.needsRestart;
      }
      _quietlySync(() => host.setRestoring(false));
      return RestoreOutcome.rolledBack;
    }

    // Steps 7–9: a failure never undoes the restore.
    var ok = true;
    // 7. Invalidate, so every dependent rebuilds over the restored database.
    ok &= await _quietly(() => host.invalidate(reconciled));
    // 8. Resume the evaluator, which runs once.
    ok &= _quietlySync(host.resumeEvaluator);
    // 9. Marker, then copy; lock, flag, and one drain.
    ok &= await _quietly(() => marker.delete());
    ok &= await _quietly(() async {
      if (await copy.exists()) await copy.delete();
    });
    ok &= _quietlySync(host.releaseDrainLock);
    ok &= _quietlySync(() => host.setRestoring(false));
    ok &= _quietlySync(host.drain);
    return ok ? RestoreOutcome.restored : RestoreOutcome.restoredWithErrors;
  }

  /// Repairs an interrupted restore before the database at [databaseFile]
  /// opens (AD-11 Startup recovery).
  ///
  /// When the marker exists and the pre-restore copy passes
  /// `integrity_check`, it deletes the database's sidecars, puts the copy
  /// back, deletes the marker and returns true. When the marker exists but
  /// the copy is missing or corrupt, it keeps the current database and
  /// deletes the marker and any copy. Leftover restore files without a
  /// marker are deleted quietly. Returns true only when it put the copy
  /// back.
  static Future<bool> recoverOnLaunch(File databaseFile) async {
    final marker = _beside(databaseFile, markerFileName);
    final copy = _beside(databaseFile, restoreCopyFileName);
    final tmp = _beside(databaseFile, copyTmpFileName);
    final incoming = _beside(databaseFile, incomingFileName);
    var putBack = false;
    if (await marker.exists()) {
      if (_inspect(copy, (_) => true)) {
        await _deleteSidecars(databaseFile, strict: true);
        await _deleteSidecars(copy);
        await copy.rename(databaseFile.path);
        putBack = true;
      }
      await marker.delete();
    }
    await _deleteFileQuietly(copy);
    await _deleteSidecars(copy);
    await _deleteFileQuietly(tmp);
    await _discardIncoming(incoming);
    return putBack;
  }

  // ---------------------------------------------------------------- helpers

  static File _beside(File db, String name) =>
      File('${db.parent.path}${Platform.pathSeparator}$name');

  /// Deletes the `-wal`, `-shm` and `-journal` files beside [file]. With
  /// [strict], a failed delete throws.
  static Future<void> _deleteSidecars(File file, {bool strict = false}) async {
    for (final suffix in _sidecarSuffixes) {
      final sidecar = File('${file.path}$suffix');
      if (strict) {
        // Anything at the path counts, so one that can't be deleted (even a
        // directory) throws.
        if (await FileSystemEntity.type(sidecar.path) !=
            FileSystemEntityType.notFound) {
          await sidecar.delete();
        }
      } else {
        await _deleteFileQuietly(sidecar);
      }
    }
  }

  /// Flushes [file]'s bytes to storage.
  static Future<void> _fsync(File file) async {
    final handle = await file.open(mode: FileMode.append);
    try {
      await handle.flush();
    } finally {
      await handle.close();
    }
  }

  /// Writes the `restore-in-progress` marker, fsynced.
  static Future<void> _writeMarker(File marker) async {
    final handle = await marker.open(mode: FileMode.write);
    try {
      await handle.writeString('1');
      await handle.flush();
    } finally {
      await handle.close();
    }
  }

  /// Runs [body]; returns false (logged) when it throws.
  static Future<bool> _quietly(Future<void> Function() body) async {
    try {
      await body();
      return true;
    } on Object catch (e, s) {
      _log('Restore step failed: $e\n$s');
      return false;
    }
  }

  static bool _quietlySync(void Function() body) {
    try {
      body();
      return true;
    } on Object catch (e, s) {
      _log('Restore step failed: $e\n$s');
      return false;
    }
  }

  static void _log(String message) {
    if (kDebugMode) debugPrint(message);
  }

  static Future<void> _deleteFileQuietly(File file) async {
    try {
      if (await file.exists()) await file.delete();
    } on FileSystemException {
      // Startup recovery deletes leftovers.
    }
  }

  static Future<void> _deleteQuietly(Directory dir) async {
    try {
      if (await dir.exists()) await dir.delete(recursive: true);
    } on FileSystemException {
      // Nothing more to do; the next export wipes the folder first.
    }
  }
}
