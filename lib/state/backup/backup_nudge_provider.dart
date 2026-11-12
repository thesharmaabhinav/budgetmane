import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/backup/rules/backup_nudge.dart';
import '../../domain/time/model/clock.dart';
import '../../domain/time/rules/local_time.dart';
import '../clock_provider.dart';
import '../clock_tick_provider.dart';
import '../ledger/ledger_provider.dart';
import '../settings/settings_provider.dart';

/// What Home's backup reminder says: the last backup was [days] whole days
/// ago, or, when [days] is null, there has been no backup yet.
final class BackupNudge {
  const BackupNudge.daysAgo(int this.days);

  const BackupNudge.never() : days = null;

  /// Whole days since the last backup; null before the first one.
  final int? days;

  @override
  bool operator ==(Object other) => other is BackupNudge && other.days == days;

  @override
  int get hashCode => days.hashCode;

  @override
  String toString() => 'BackupNudge(${days ?? 'never'})';
}

/// Home's backup reminder: a [BackupNudge] while it is due
/// (`isBackupNudgeDue`, 7 days), or null while it is not.
///
/// "Now" is [clockTickProvider], so the reminder appears at the next tick
/// (local midnight, app resume or a time change) without a restart. The
/// ledger ([allTransactionsProvider], for the oldest `createdAt`) is read
/// only while there has been no backup; its loading and errors pass
/// through. Derived and never stored (AD-2).
final backupNudgeProvider = Provider.autoDispose<AsyncValue<BackupNudge?>>((
  ref,
) {
  final now = ref.watch(clockTickProvider);
  final lastBackupAt = ref.watch(
    settingsProvider.select((s) => s.lastBackupAt),
  );
  final snoozedUntil = ref.watch(
    settingsProvider.select((s) => s.backupNudgeSnoozedUntil),
  );
  if (lastBackupAt != null) {
    final due = isBackupNudgeDue(
      lastBackupAt: lastBackupAt,
      snoozedUntil: snoozedUntil,
      oldestEntryAt: null,
      nowUtcMs: now,
    );
    return AsyncData(
      due ? BackupNudge.daysAgo(backupAgeDays(lastBackupAt, now)) : null,
    );
  }
  return ref.watch(allTransactionsProvider).whenData((items) {
    int? oldest;
    for (final item in items) {
      final createdAt = item.transaction.createdAt;
      if (oldest == null || createdAt < oldest) oldest = createdAt;
    }
    final due = isBackupNudgeDue(
      lastBackupAt: null,
      snoozedUntil: snoozedUntil,
      oldestEntryAt: oldest,
      nowUtcMs: now,
    );
    return due ? const BackupNudge.never() : null;
  });
});

/// The local date of the last backup, for the Backup screen: a UTC
/// [DateTime] carrying the local wall-clock fields (`localWallClock`), or
/// null before the first backup.
final lastBackupDateProvider = Provider.autoDispose<DateTime?>((ref) {
  final lastBackupAt = ref.watch(
    settingsProvider.select((s) => s.lastBackupAt),
  );
  if (lastBackupAt == null) return null;
  return localWallClock(lastBackupAt, ref.watch(clockProvider));
});

/// "Later" on Home's backup reminder: hides it from [clock]'s now until
/// `backupNudgeSnoozeEnd` (3 days). A failed save throws a `DataError`.
Future<void> snoozeBackupNudge(SettingsNotifier settings, Clock clock) =>
    settings.snoozeBackupNudge(backupNudgeSnoozeEnd(clock.nowUtcMs()));
