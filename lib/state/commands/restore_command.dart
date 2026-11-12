import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/backup/backup_file_picker.dart';
import '../../data/backup/backup_service.dart';
import '../../data/backup/restore_host.dart';
import '../../data/db/app_database.dart';
import '../../domain/backup/rules/backup_nudge.dart';
import '../../domain/game/model/game_snapshot.dart';
import '../../domain/parsing/model/sms_capture_state.dart';
import '../../domain/settings/model/app_settings.dart';
import '../award_evaluator.dart';
import '../backup/backup_export_provider.dart';
import '../backup/restoring_provider.dart';
import '../budget/bar_changes_provider.dart';
import '../clock_provider.dart';
import '../database_provider.dart';
import '../game_snapshot_provider.dart';
import '../settings/settings_provider.dart';
import '../sms/sms_capture_available_provider.dart';
import '../sms/sms_import_notifier.dart';

export '../../domain/backup/model/restore_outcome.dart';

/// How the user picks a backup to restore. Tests override it with a fake.
final backupFilePickerProvider = Provider<BackupFilePicker>(
  (ref) => const PluginBackupFilePicker(),
);

/// Where the restore flow is.
enum RestorePhase {
  /// Nothing picked.
  idle,

  /// A validated backup waits for the user's confirmation.
  ready,

  /// [BackupRestoreNotifier.restore] is running.
  restoring,

  /// The pre-restore database could not be put back; only a restart
  /// recovers it.
  needsRestart,
}

/// The outcome of [BackupRestoreNotifier.pick].
sealed class RestorePick {
  const RestorePick();
}

/// Nothing was picked, or another export or restore was running.
final class RestorePickCancelled extends RestorePick {
  const RestorePickCancelled();
}

/// The picked file was refused before anything changed.
final class RestorePickRefused extends RestorePick {
  const RestorePickRefused(this.reason);

  final RestoreRefusal reason;
}

/// The picked backup is valid and waits for [BackupRestoreNotifier.restore]
/// or [BackupRestoreNotifier.discard].
final class RestorePickReady extends RestorePick {
  const RestorePickReady();
}

/// The restore flow (Story 6.4, AD-11): pick and validate, then restore
/// through `BackupService.restore`, which runs the steps.
final backupRestoreProvider =
    NotifierProvider<BackupRestoreNotifier, RestorePhase>(
      BackupRestoreNotifier.new,
    );

class BackupRestoreNotifier extends Notifier<RestorePhase> {
  RestoreCandidate? _candidate;
  bool _picking = false;

  @override
  RestorePhase build() => RestorePhase.idle;

  /// Lets the user pick a backup and validates it; nothing changes yet.
  /// Never throws. A call while an export, a pick or a restore runs, or
  /// while a picked backup waits, completes [RestorePickCancelled].
  Future<RestorePick> pick() async {
    if (_picking ||
        state != RestorePhase.idle ||
        ref.read(backupExportProvider)) {
      return const RestorePickCancelled();
    }
    _picking = true;
    try {
      final picker = ref.read(backupFilePickerProvider);
      final candidate = await ref
          .read(backupServiceProvider)
          .prepareRestore(picker.pickZip);
      if (candidate == null) return const RestorePickCancelled();
      if (!ref.mounted) {
        await candidate.discard();
        return const RestorePickCancelled();
      }
      _candidate = candidate;
      state = RestorePhase.ready;
      return const RestorePickReady();
    } on BackupRefused catch (e) {
      return RestorePickRefused(e.reason);
    } on Object catch (e, s) {
      if (kDebugMode) debugPrint('Backup pick failed: $e\n$s');
      return const RestorePickRefused(RestoreRefusal.invalid);
    } finally {
      _picking = false;
    }
  }

  /// Deletes the waiting backup (the user cancelled the confirmation).
  Future<void> discard() async {
    final candidate = _candidate;
    _candidate = null;
    if (state == RestorePhase.ready) state = RestorePhase.idle;
    await candidate?.discard();
  }

  /// Replaces every table with the waiting backup's, then, when restored,
  /// moves `lastBackupAt` up to the backup's `exportedAt` if that is later
  /// and snoozes the backup reminder for 7 days.
  /// Never throws. Without a waiting backup it does nothing and completes
  /// [RestoreOutcome.rolledBack].
  Future<RestoreOutcome> restore() async {
    final candidate = _candidate;
    if (candidate == null || state != RestorePhase.ready) {
      return RestoreOutcome.rolledBack;
    }
    _candidate = null;
    state = RestorePhase.restoring;
    var outcome = RestoreOutcome.rolledBack;
    try {
      outcome = await ref
          .read(backupServiceProvider)
          .restore(candidate, _Host(ref), ref.read(clockProvider));
      if (outcome == RestoreOutcome.restored ||
          outcome == RestoreOutcome.restoredWithErrors) {
        await _recordRestoredBackup(candidate.exportedAtUtcMs);
      }
    } on Object catch (e, s) {
      if (kDebugMode) debugPrint('Backup restore failed: $e\n$s');
    } finally {
      if (outcome != RestoreOutcome.restored &&
          outcome != RestoreOutcome.restoredWithErrors) {
        await candidate.discard();
      }
      if (ref.mounted) {
        state = outcome == RestoreOutcome.needsRestart
            ? RestorePhase.needsRestart
            : RestorePhase.idle;
      }
    }
    return outcome;
  }

  /// Makes `lastBackupAt` the later of the restored value and the backup's
  /// [exportedAtUtcMs] (a null one, missing or unparsable, keeps the
  /// restored value) and snoozes the backup reminder for
  /// `backupNudgeInterval` from now, so a reinstall-and-restore does not nag
  /// at once. A failure is logged and never changes the restore's outcome.
  Future<void> _recordRestoredBackup(int? exportedAtUtcMs) async {
    if (!ref.mounted) return;
    try {
      final now = ref.read(clockProvider).nowUtcMs();
      await ref
          .read(settingsProvider.notifier)
          .recordRestoredBackup(
            exportedAtUtcMs: exportedAtUtcMs,
            snoozedUntilUtcMs: backupNudgeSnoozeEnd(
              now,
              snooze: backupNudgeInterval,
            ),
          );
    } on Object catch (e, s) {
      if (kDebugMode) debugPrint('Restored backup time not saved: $e\n$s');
    }
  }
}

/// The [RestoreHost] over the app's providers: the flag, the drain lock,
/// the evaluator, the capture state and the [DatabaseSlot].
final class _Host implements RestoreHost {
  _Host(this._ref);

  final Ref _ref;

  /// Completes to let the held drain lock go.
  Completer<void>? _release;

  @override
  void setRestoring(bool restoring) =>
      _ref.read(restoringProvider.notifier).set(restoring);

  @override
  Future<void> holdDrainLock() async {
    final acquired = Completer<void>();
    final release = _release = Completer<void>();
    unawaited(
      _ref.read(smsImportNotifierProvider.notifier).runExclusive(() {
        acquired.complete();
        return release.future;
      }),
    );
    await acquired.future;
  }

  @override
  void releaseDrainLock() {
    final release = _release;
    _release = null;
    if (release != null && !release.isCompleted) release.complete();
  }

  @override
  Future<void> pauseEvaluator() =>
      _ref.read(awardEvaluatorProvider.notifier).pause();

  @override
  void resumeEvaluator() => _ref.read(awardEvaluatorProvider.notifier).resume();

  @override
  bool captureAvailable() {
    final capture = _ref.read(smsCaptureAvailableProvider);
    return capture is AsyncData<SmsCaptureState> &&
        capture.value is SmsCaptureAvailable;
  }

  /// Closes the connection itself. `AppDatabase.close()` first waits for
  /// every query stream to close, which never happens for a stream whose
  /// provider has no listener (Riverpod pauses it); those streams are
  /// dropped when step 7 invalidates their providers.
  @override
  Future<void> closeDatabase() =>
      _ref.read(databaseSlotProvider).current.executor.close();

  @override
  Future<AppDatabase> openDatabase() async {
    final slot = _ref.read(databaseSlotProvider);
    final db = slot.current = slot.open();
    // The first query opens the file and runs the migrations.
    await db.customSelect('SELECT 1').get();
    return db;
  }

  @override
  Future<void> invalidate(AppSettings? adopted) async {
    _ref
      ..invalidate(databaseProvider)
      ..invalidate(barChangesProvider)
      ..invalidate(userLedgerEditsProvider);
    if (adopted != null) _ref.read(settingsProvider.notifier).adopt(adopted);
    final loaded = Completer<void>();
    final sub = _ref.listen<AsyncValue<GameSnapshot>>(gameSnapshotProvider, (
      _,
      next,
    ) {
      if (!loaded.isCompleted && (next is AsyncData || next is AsyncError)) {
        loaded.complete();
      }
    }, fireImmediately: true);
    try {
      await loaded.future;
    } finally {
      sub.close();
    }
  }

  @override
  void drain() =>
      unawaited(_ref.read(smsImportNotifierProvider.notifier).drain());
}
