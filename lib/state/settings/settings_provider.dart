import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/repositories/settings_repository.dart';
import '../../domain/backup/rules/backup_nudge.dart';
import '../../domain/settings/model/app_settings.dart';
import '../database_provider.dart';

/// The [SettingsRepository] over [databaseProvider].
final settingsRepositoryProvider = Provider<SettingsRepository>(
  (ref) => SettingsRepository(ref.watch(databaseProvider)),
);

/// The current [AppSettings]. It starts at the defaults; `main()` awaits
/// [SettingsNotifier.load] before `runApp`.
final settingsProvider = NotifierProvider<SettingsNotifier, AppSettings>(
  SettingsNotifier.new,
);

/// Holds [AppSettings] and is the only way the UI changes them.
///
/// Each setter validates through the [AppSettings] constructor, saves, and
/// only then updates the state, so a failed save (a `DataError`) leaves the
/// state unchanged.
class SettingsNotifier extends Notifier<AppSettings> {
  @override
  AppSettings build() => AppSettings();

  SettingsRepository get _repository => ref.read(settingsRepositoryProvider);

  /// Whether [load] has succeeded. Until it has, a setter loads first so it
  /// never writes defaults over stored rows.
  bool _loaded = false;

  /// Replaces the state with the stored settings.
  Future<void> load() async {
    final loaded = await _repository.load();
    if (!ref.mounted) return;
    state = loaded;
    _loaded = true;
  }

  /// Replaces the state with [settings] that a command has already saved
  /// (the onboarding command), without writing, and marks them loaded.
  void adopt(AppSettings settings) {
    state = settings;
    _loaded = true;
  }

  /// Throws `InvalidPeriodStartDayError` outside 1–31.
  Future<void> setPeriodStartDay(int day) =>
      _commit((s) => s.copyWith(periodStartDay: day));

  /// Changes only the default for new entries; stored transactions and
  /// budgets keep their currency. Throws `InvalidCurrencyError` for a code
  /// not in the ISO-4217 table.
  Future<void> setDefaultCurrency(String code) =>
      _commit((s) => s.copyWith(defaultCurrency: code));

  Future<void> setTheme(ThemeChoice theme) =>
      _commit((s) => s.copyWith(theme: theme));

  /// Whether captured bank SMS are imported. The UI turns it on and off
  /// through `SmsCaptureSettingsCommand`, which also clears pending messages
  /// when it turns off.
  Future<void> setReadSms(bool value) =>
      _commit((s) => s.copyWith(readSms: value));

  /// Whether confident SMS parses are added without review.
  Future<void> setAutoAdd(bool value) =>
      _commit((s) => s.copyWith(autoAdd: value));

  /// Records that the one-time swipe-to-delete hint was shown.
  Future<void> markSwipeHintSeen() =>
      _commit((s) => s.copyWith(swipeHintSeen: true));

  /// Records that the user was sent to the notification-access settings.
  /// Only `SmsImportNotifier.openSmsCaptureSettings` calls it (AD-9).
  Future<void> markNotificationAccessAsked() =>
      _commit((s) => s.copyWith(notificationAccessAsked: true));

  /// Records that the Awards screen opened at [atUtcMs] (UTC epoch ms), so
  /// unlocks up to then are no longer "NEW". Only `AwardsScreen` calls it.
  Future<void> markAwardsShelfOpened(int atUtcMs) =>
      _commit((s) => s.copyWith(awardsShelfOpenedAt: atUtcMs));

  /// Records a backup exported at [atUtcMs] (its manifest's `exportedAt`,
  /// UTC epoch ms) and clears the backup reminder's snooze. Only
  /// `BackupExportNotifier.export` calls it, on `ExportDone`.
  Future<void> recordBackup(int atUtcMs) => _commit(
    (s) => s.copyWith(lastBackupAt: atUtcMs, backupNudgeSnoozedUntil: null),
  );

  /// After a restore, sets `lastBackupAt` to the later of the restored
  /// value and the backup's [exportedAtUtcMs] (a null one keeps the
  /// restored value) and snoozes the backup reminder until
  /// [snoozedUntilUtcMs], so a reinstall-and-restore does not nag at once.
  /// It reloads first, because the restore has just replaced the stored
  /// settings. Only `BackupRestoreNotifier.restore` calls it.
  Future<void> recordRestoredBackup({
    required int? exportedAtUtcMs,
    required int snoozedUntilUtcMs,
  }) async {
    await load();
    await _commit(
      (s) => s.copyWith(
        lastBackupAt: lastBackupAfterRestore(s.lastBackupAt, exportedAtUtcMs),
        backupNudgeSnoozedUntil: snoozedUntilUtcMs,
      ),
    );
  }

  /// Hides Home's backup reminder until [untilUtcMs] (UTC epoch ms).
  Future<void> snoozeBackupNudge(int untilUtcMs) =>
      _commit((s) => s.copyWith(backupNudgeSnoozedUntil: untilUtcMs));

  /// Loads first if needed (a failed load writes nothing and rethrows), then
  /// applies [change] to the current state, saves, and only then assigns it.
  Future<void> _commit(AppSettings Function(AppSettings) change) async {
    if (!_loaded) await load();
    final next = change(state);
    if (next == state) return;
    await _repository.save(next);
    if (ref.mounted) state = next;
  }
}
