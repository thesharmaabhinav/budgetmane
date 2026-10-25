import '../../domain/settings/model/app_settings.dart';
import '../db/app_database.dart';

/// What `BackupService.restore` needs from the app around it (AD-11 Import).
///
/// `data/` has no Riverpod (AD-1), so the state layer implements this:
/// the service owns the step order and calls each method at its step.
abstract interface class RestoreHost {
  /// Steps 1 and 9: sets or clears `restoringProvider`.
  void setRestoring(bool restoring);

  /// Step 1: waits for `SmsImportNotifier`'s single-flight lock and holds it.
  Future<void> holdDrainLock();

  /// Step 9 (and rollback): releases the lock taken by [holdDrainLock].
  void releaseDrainLock();

  /// Step 1: pauses `AwardEvaluator`, after any in-flight evaluation ends.
  Future<void> pauseEvaluator();

  /// Step 8 (and rollback): undoes [pauseEvaluator]; it runs once.
  void resumeEvaluator();

  /// Step 1: whether the SMS capture state is `available` right now.
  bool captureAvailable();

  /// Step 3 (and rollback): closes the current database.
  Future<void> closeDatabase();

  /// Step 5 (and rollback): opens and migrates the database file; the new
  /// instance becomes the current one.
  Future<AppDatabase> openDatabase();

  /// Step 7 (and rollback): invalidates the database provider and its
  /// dependents, adopts [adopted] settings when given, and completes once
  /// the first game snapshot over the new database has loaded.
  Future<void> invalidate(AppSettings? adopted);

  /// Step 9: calls `SmsImportNotifier.drain()` once.
  void drain();
}
