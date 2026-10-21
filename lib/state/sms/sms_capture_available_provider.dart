import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/platform/platform_channel_client.dart';
import '../../data/sms/sms_channel_client.dart';
import '../../domain/parsing/model/sms_capture_state.dart';
import '../../domain/parsing/rules/classify_sms_capture.dart';

/// Channel failures are re-derived on resume, on return from Settings and
/// after any channel error, never retried on a timer.
Duration? _noRetry(int retryCount, Object error) => null;

/// The `budgetmane/sms` client. Tests override it.
final smsChannelClientProvider = Provider<SmsChannelClient>(
  (ref) => SmsChannelClient(),
);

/// The `budgetmane/platform` client. Tests override it.
final platformChannelClientProvider = Provider<PlatformChannelClient>(
  (ref) => PlatformChannelClient(),
);

/// Whether this build's flavor has SMS capture (`BuildConfig.HAS_NOTIFY`).
/// The one source of the flavor flag: there is no Dart list of flavors. It
/// errors with a `SmsChannelError` when the platform channel fails.
final flavorHasNotifyProvider = FutureProvider<bool>(
  (ref) => ref.watch(platformChannelClientProvider).hasNotify(),
  retry: _noRetry,
);

/// The SMS capture state (AD-9 Availability): the only holder of
/// `available`, `off` or `unavailable(reason)`, computed by
/// [classifySmsCapture].
///
/// It re-derives when the app resumes (which covers the return from
/// Settings) and when [SmsCaptureAvailableNotifier.refresh] is called after
/// a channel error. A channel failure shows as an `AsyncError` holding a
/// `SmsChannelError`; it never crashes.
final smsCaptureAvailableProvider =
    AsyncNotifierProvider<SmsCaptureAvailableNotifier, SmsCaptureState>(
      SmsCaptureAvailableNotifier.new,
      retry: _noRetry,
    );

class SmsCaptureAvailableNotifier extends AsyncNotifier<SmsCaptureState> {
  @override
  Future<SmsCaptureState> build() {
    final lifecycle = AppLifecycleListener(
      onResume: () => unawaited(refresh()),
    );
    ref.onDispose(lifecycle.dispose);
    return _derive();
  }

  /// Re-derives the state from the platform and SMS channels.
  Future<void> refresh() async {
    if (!ref.mounted) return;
    if (ref.read(flavorHasNotifyProvider).hasError) {
      ref.invalidate(flavorHasNotifyProvider);
    }
    final next = await AsyncValue.guard(_derive);
    if (ref.mounted) state = next;
  }

  Future<SmsCaptureState> _derive() async {
    final hasNotify = await ref.read(flavorHasNotifyProvider.future);
    if (!hasNotify) return classifySmsCapture(false, null);
    // Disposed while awaiting the flag: the result is discarded.
    if (!ref.mounted) return const SmsCaptureOff();
    final status = await ref.read(smsChannelClientProvider).status();
    return classifySmsCapture(true, status);
  }
}
