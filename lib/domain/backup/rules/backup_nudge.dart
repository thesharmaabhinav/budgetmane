/// How old the last backup (or, before the first one, the oldest ledger
/// entry) must be before Home's backup reminder shows.
const Duration backupNudgeInterval = Duration(days: 7);

/// How long "Later" hides Home's backup reminder.
const Duration backupNudgeSnooze = Duration(days: 3);

/// Whether Home's backup reminder is due at [nowUtcMs].
///
/// It is due when it is not snoozed ([snoozedUntil] is null or not after
/// [nowUtcMs]) and either the last backup ([lastBackupAt]) is at least
/// [interval] old, or, with no backup yet, the oldest ledger entry
/// ([oldestEntryAt], its `createdAt`) is. An empty ledger with no backup is
/// never due, and an instant after [nowUtcMs] (the clock moved back) is
/// never old enough. Every instant is UTC epoch milliseconds.
bool isBackupNudgeDue({
  required int? lastBackupAt,
  required int? snoozedUntil,
  required int? oldestEntryAt,
  required int nowUtcMs,
  Duration interval = backupNudgeInterval,
}) {
  if (snoozedUntil != null && nowUtcMs < snoozedUntil) return false;
  final since = lastBackupAt ?? oldestEntryAt;
  if (since == null) return false;
  return nowUtcMs - since >= interval.inMilliseconds;
}

/// Whole days from [lastBackupAt] to [nowUtcMs], rounded down; 0 when
/// [lastBackupAt] is after [nowUtcMs].
int backupAgeDays(int lastBackupAt, int nowUtcMs) {
  final age = nowUtcMs - lastBackupAt;
  if (age <= 0) return 0;
  return age ~/ Duration.millisecondsPerDay;
}

/// The `lastBackupAt` after a restore: the later of the restored
/// database's [restored] and the backup manifest's [exportedAt]. A null
/// [exportedAt] (missing or unparsable) keeps [restored].
int? lastBackupAfterRestore(int? restored, int? exportedAt) {
  if (exportedAt == null) return restored;
  if (restored == null) return exportedAt;
  return exportedAt > restored ? exportedAt : restored;
}

/// When a snooze of [snooze] taken at [nowUtcMs] ends, in UTC epoch
/// milliseconds: [backupNudgeSnooze] (3 days) for "Later", and
/// [backupNudgeInterval] (7 days) after a restore.
int backupNudgeSnoozeEnd(int nowUtcMs, {Duration snooze = backupNudgeSnooze}) =>
    nowUtcMs + snooze.inMilliseconds;
