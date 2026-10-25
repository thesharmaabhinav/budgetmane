import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:path_provider/path_provider.dart';

import '../../domain/backup/model/backup_manifest.dart';
import '../db/app_database.dart';
import '../errors/data_error.dart';

/// The app's temp directory, from `path_provider`.
Future<Directory> platformTempDirectory() => getTemporaryDirectory();

/// Writes backup zips (Story 6.2). Story 6.4 adds restore here.
///
/// Every export works in `<temp>/backup-export/`, which is wiped before the
/// export starts and deleted when it ends, whatever the outcome.
class BackupService {
  BackupService(this._db, {required this.tempDirectory});

  final AppDatabase _db;

  /// The directory [exportFolder] is made in.
  final Future<Directory> Function() tempDirectory;

  /// The export's working folder, under the temp directory.
  static const String exportFolder = 'backup-export';

  /// The `VACUUM INTO` target, inside [exportFolder].
  static const String copyFileName = 'budgetmane-export.sqlite';

  /// The zip entries.
  static const String manifestEntry = 'manifest.json';
  static const String databaseEntry = 'budgetmane.sqlite';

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
      await _db.customStatement('VACUUM INTO ?', [copy.path]);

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

  static Future<void> _deleteQuietly(Directory dir) async {
    try {
      if (await dir.exists()) await dir.delete(recursive: true);
    } on FileSystemException {
      // Nothing more to do; the next export wipes the folder first.
    }
  }
}
