import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/backup/backup_delivery.dart';
import '../../data/backup/backup_service.dart';
import '../../data/db/app_database.dart';
import '../../domain/backup/model/backup_manifest.dart';
import '../../domain/backup/model/backup_target.dart';
import '../../domain/backup/rules/backup_file_name.dart';
import '../about/app_version_provider.dart';
import '../clock_provider.dart';
import '../database_provider.dart';
import '../settings/settings_provider.dart';

/// The [BackupService] over the current database, working in the app's
/// temp directory and beside the database file.
///
/// It reads [databaseProvider] on each use instead of watching it, so a
/// restore's invalidation never disposes it (AD-11).
final backupServiceProvider = Provider<BackupService>(
  (ref) => BackupService(
    () => ref.read(databaseProvider),
    tempDirectory: platformTempDirectory,
    databaseFile: AppDatabase.databaseFile,
  ),
);

/// How a finished backup reaches the user: the share sheet or the save
/// dialog. Tests override it with a fake.
final backupDeliveryProvider = Provider<BackupDelivery>(
  (ref) => const PluginBackupDelivery(),
);

/// The outcome of [BackupExportNotifier.export].
sealed class BackupExportResult {
  const BackupExportResult();
}

/// The backup [fileName] was shared or saved.
final class ExportDone extends BackupExportResult {
  const ExportDone(this.fileName);

  final String fileName;
}

/// The user dismissed the share sheet or the save dialog.
final class ExportCancelled extends BackupExportResult {
  const ExportCancelled();
}

/// Writing or delivering the backup failed.
final class ExportFailed extends BackupExportResult {
  const ExportFailed();
}

/// Another export was already running; this one did nothing.
final class ExportBusy extends BackupExportResult {
  const ExportBusy();
}

/// Whether a backup export is running. One export runs at a time.
final backupExportProvider = NotifierProvider<BackupExportNotifier, bool>(
  BackupExportNotifier.new,
);

class BackupExportNotifier extends Notifier<bool> {
  /// The manifest's `appVersion` when the build cannot be read.
  static const String unknownAppVersion = 'unknown';

  @override
  bool build() => false;

  /// Exports a backup to [target]. Never throws: a failure completes with
  /// [ExportFailed], and a call while another export runs with [ExportBusy].
  /// Only on [ExportDone] does it record the manifest's `exportedAt` as the
  /// last backup (`SettingsNotifier.recordBackup`); a failed record still
  /// completes [ExportDone].
  Future<BackupExportResult> export(BackupTarget target) async {
    if (state) return const ExportBusy();
    state = true;
    try {
      final clock = ref.read(clockProvider);
      final nowUtcMs = clock.nowUtcMs();
      final db = ref.read(databaseProvider);
      final service = ref.read(backupServiceProvider);
      final delivery = ref.read(backupDeliveryProvider);
      final fileName = backupFileName(nowUtcMs, clock);
      final manifest = BackupManifest(
        schemaVersion: db.schemaVersion,
        appVersion: await _appVersion(),
        exportedAtUtcMs: nowUtcMs,
      );
      final done = await service.export(
        manifest: manifest,
        fileName: fileName,
        deliver: (zipPath) => switch (target) {
          BackupTarget.share => delivery.share(zipPath, fileName),
          BackupTarget.save => delivery.save(zipPath, fileName),
        },
      );
      if (done == null) return const ExportCancelled();
      await _recordBackup(manifest.exportedAtUtcMs);
      return ExportDone(done);
    } catch (e, s) {
      if (kDebugMode) debugPrint('Backup export failed: $e\n$s');
      return const ExportFailed();
    } finally {
      if (ref.mounted) state = false;
    }
  }

  /// Saves [exportedAtUtcMs] as the last backup and clears the reminder's
  /// snooze. A failed save is logged and swallowed: the backup was still
  /// delivered.
  Future<void> _recordBackup(int exportedAtUtcMs) async {
    try {
      await ref.read(settingsProvider.notifier).recordBackup(exportedAtUtcMs);
    } catch (e, s) {
      if (kDebugMode) debugPrint('Recording the backup failed: $e\n$s');
    }
  }

  /// `<name>+<build>`, or [unknownAppVersion] when the channel fails, so a
  /// failure never blocks the export.
  Future<String> _appVersion() async {
    try {
      final v = await ref.read(appVersionProvider.future);
      return '${v.name}+${v.buildNumber}';
    } catch (_) {
      return unknownAppVersion;
    }
  }
}
