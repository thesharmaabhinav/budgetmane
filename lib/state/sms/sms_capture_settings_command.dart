import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/errors/sms_channel_error.dart';
import '../../domain/parsing/model/sms_capture_state.dart';
import '../settings/settings_provider.dart';
import 'sms_capture_available_provider.dart';
import 'sms_import_notifier.dart';

/// The [SmsCaptureSettingsCommand].
final smsCaptureSettingsCommandProvider =
    NotifierProvider<SmsCaptureSettingsCommand, void>(
      SmsCaptureSettingsCommand.new,
    );

/// Turns SMS capture (`AppSettings.readSms`) on and off from Settings, the
/// SMS capture card and Home (AD-9 Clearing).
class SmsCaptureSettingsCommand extends Notifier<void> {
  @override
  void build() {}

  /// Writes `readSms = true`, then, when the loaded capture state is `off`, opens
  /// the notification-access settings. The drain on return is the importer's
  /// resume trigger. Throws `DataError` when the setting can't be saved.
  Future<void> turnOn() async {
    await ref.read(settingsProvider.notifier).setReadSms(true);
    if (!ref.mounted) return;
    // Only `off` can be fixed in the access settings; never while loading,
    // failed, available or unavailable.
    if (ref.read(smsCaptureAvailableProvider).value is! SmsCaptureOff) return;
    await ref.read(smsImportNotifierProvider.notifier).openSmsCaptureSettings();
  }

  /// Writes `readSms = false`, then clears the pending messages: the only
  /// caller of `clearPending()`. The mirror then pushes an empty set. A
  /// channel error is swallowed after the write; a failed write (a
  /// `DataError`) is thrown and nothing is cleared.
  Future<void> turnOff() async {
    await ref.read(settingsProvider.notifier).setReadSms(false);
    if (!ref.mounted) return;
    try {
      await ref.read(smsChannelClientProvider).clearPending();
    } on SmsChannelError catch (error) {
      if (kDebugMode) debugPrint('clearPending failed: $error');
    }
  }
}
