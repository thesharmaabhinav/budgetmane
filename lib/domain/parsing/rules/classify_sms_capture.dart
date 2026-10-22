import '../model/capture_status.dart';
import '../model/sms_capture_state.dart';

/// The highest API level at which Android never binds notification listeners
/// on a low-RAM device.
const int lowRamListenerMaxApi = 29;

/// The SMS capture state (AD-9 Availability), from whether the flavor has
/// `src/notify/` ([flavorHasNotify], from `BuildConfig.HAS_NOTIFY`) and the
/// listener [status]. [status] is ignored, and may be null, when the flavor
/// has no notify source set.
///
/// In order: no notify flavor, a low-RAM device at API ≤ 29, or no default
/// SMS app is [SmsCaptureUnavailable]; otherwise enabled access is
/// [SmsCaptureAvailable] and anything else is [SmsCaptureOff].
SmsCaptureState classifySmsCapture(
  bool flavorHasNotify,
  CaptureStatus? status,
) {
  if (!flavorHasNotify || status == null) {
    return const SmsCaptureUnavailable(
      SmsCaptureUnavailableReason.noNotifyFlavor,
    );
  }
  if (status.lowRam && status.apiLevel <= lowRamListenerMaxApi) {
    return const SmsCaptureUnavailable(
      SmsCaptureUnavailableReason.lowRamLegacy,
    );
  }
  if (!status.hasDefaultSmsApp) {
    return const SmsCaptureUnavailable(
      SmsCaptureUnavailableReason.noDefaultSmsApp,
    );
  }
  return status.listenerEnabled
      ? const SmsCaptureAvailable()
      : SmsCaptureOff(apiLevel: status.apiLevel);
}
