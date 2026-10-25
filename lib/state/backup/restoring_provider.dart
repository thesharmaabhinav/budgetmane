import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Whether a backup restore is in progress (AD-11): the in-memory
/// restore flag. It starts `false`.
///
/// Only `BackupService.restore` sets and clears it, through
/// `RestoreHost.setRestoring` (Story 6.4); tests may set it too. While it
/// is true, `SmsImportNotifier.drain()` is guarded out and
/// records a rerun, which runs when it turns false again.
final restoringProvider = NotifierProvider<RestoringNotifier, bool>(
  RestoringNotifier.new,
);

class RestoringNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  /// Sets the flag. Only `BackupService.restore` calls it, through
  /// `RestoreHost.setRestoring` (AD-11).
  void set(bool restoring) => state = restoring;
}
