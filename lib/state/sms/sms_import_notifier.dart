import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/errors/sms_channel_error.dart';
import '../settings/settings_provider.dart';
import 'sms_capture_available_provider.dart';

/// The SMS importer (AD-9). Story 3.8 creates it with listener recovery and
/// the only routes to Settings; Story 3.9 adds `drain()`.
///
/// `bootstrap` reads it once, so [recoverListener] runs at app start; it runs
/// again on every resume.
final smsImportNotifierProvider = NotifierProvider<SmsImportNotifier, void>(
  SmsImportNotifier.new,
);

class SmsImportNotifier extends Notifier<void> {
  @override
  void build() {
    final lifecycle = AppLifecycleListener(
      onResume: () => unawaited(recoverListener()),
    );
    ref.onDispose(lifecycle.dispose);
    unawaited(Future.microtask(recoverListener));
  }

  /// Asks Kotlin to rebind a listener the system has dropped (it acts only
  /// when access is enabled, the listener has been disconnected for 10 s and
  /// no toggle ran in the last minute), then re-derives the capture state.
  /// A flavor without capture makes no call. Never throws.
  Future<void> recoverListener() async {
    if (!ref.mounted) return;
    final bool hasNotify;
    try {
      hasNotify = await ref.read(flavorHasNotifyProvider.future);
    } on SmsChannelError catch (error) {
      if (kDebugMode) debugPrint('SMS capture flavor flag failed: $error');
      return;
    }
    if (!ref.mounted || !hasNotify) return;
    try {
      await ref.read(smsChannelClientProvider).recoverListener();
    } on SmsChannelError catch (error) {
      if (kDebugMode) debugPrint('recoverListener failed: $error');
    }
    await _rederive();
  }

  /// Records that notification access was asked for
  /// (`AppSettings.notificationAccessAsked`) and opens the notification-access
  /// settings. Returns whether a Settings page opened. The capture state
  /// re-derives when the app resumes.
  ///
  /// Throws `DataError` when the setting can't be saved; Settings then stays
  /// closed.
  Future<bool> openSmsCaptureSettings() async {
    await ref.read(settingsProvider.notifier).markNotificationAccessAsked();
    if (!ref.mounted) return false;
    try {
      return await ref.read(smsChannelClientProvider).openAccessSettings();
    } on SmsChannelError catch (error) {
      if (kDebugMode) debugPrint('openAccessSettings failed: $error');
      await _rederive();
      return false;
    }
  }

  /// Opens the app's info page (the restricted-settings path). Returns
  /// whether it opened.
  Future<bool> openAppDetails() async {
    if (!ref.mounted) return false;
    try {
      return await ref.read(smsChannelClientProvider).openAppDetails();
    } on SmsChannelError catch (error) {
      if (kDebugMode) debugPrint('openAppDetails failed: $error');
      await _rederive();
      return false;
    }
  }

  Future<void> _rederive() async {
    if (!ref.mounted) return;
    await ref.read(smsCaptureAvailableProvider.notifier).refresh();
  }
}
