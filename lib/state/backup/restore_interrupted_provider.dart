import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Whether startup recovery put back the database of a restore that didn't
/// finish (AD-11), so the first screen tells the user once.
final restoreInterruptedProvider =
    NotifierProvider<RestoreInterruptedNotifier, bool>(
      RestoreInterruptedNotifier.new,
    );

class RestoreInterruptedNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  /// Records that `BackupService.recoverOnLaunch` put the copy back.
  void markInterrupted() => state = true;

  /// Returns whether a notice is owed, and clears it.
  bool consume() {
    final owed = state;
    state = false;
    return owed;
  }
}
