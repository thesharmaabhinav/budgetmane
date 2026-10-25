/// How a confirmed restore ended (AD-11 Import and Rollback).
enum RestoreOutcome {
  /// Every step ran; the database holds the backup.
  restored,

  /// The backup is in place, but a step from 7 to 9 failed.
  restoredWithErrors,

  /// A step from 1 to 6 failed and the database is as it was.
  rolledBack,

  /// Putting the pre-restore database back failed (or an earlier one did):
  /// only a restart, through startup recovery, gets the data back.
  needsRestart,
}

/// Why a picked file was refused before anything changed (AD-11
/// Validation).
enum RestoreRefusal {
  /// The backup's schema is newer than this app's.
  newer,

  /// The file is not a BudgetMane backup, or could not be read.
  invalid,
}
