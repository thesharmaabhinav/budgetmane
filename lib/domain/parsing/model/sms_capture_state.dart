import 'sms_capture_unavailable_reason.dart';

export 'sms_capture_unavailable_reason.dart';

/// Whether SMS capture can run (AD-9 Availability). `classifySmsCapture`
/// computes it and `smsCaptureAvailableProvider` is its only holder.
///
/// One sealed type: [SmsCaptureAvailable], [SmsCaptureOff] or
/// [SmsCaptureUnavailable].
sealed class SmsCaptureState {
  const SmsCaptureState();
}

/// Notification access is enabled for BudgetMane.
final class SmsCaptureAvailable extends SmsCaptureState {
  const SmsCaptureAvailable();

  @override
  bool operator ==(Object other) => other is SmsCaptureAvailable;

  @override
  int get hashCode => (SmsCaptureAvailable).hashCode;

  @override
  String toString() => 'SmsCaptureAvailable()';
}

/// Capture could run but notification access is not enabled; the UI offers
/// "Turn on SMS capture".
final class SmsCaptureOff extends SmsCaptureState {
  const SmsCaptureOff({this.apiLevel = 0});

  /// The device's Android API level (0 when unknown), for the
  /// restricted-settings guidance on API 33+.
  final int apiLevel;

  @override
  bool operator ==(Object other) =>
      other is SmsCaptureOff && other.apiLevel == apiLevel;

  @override
  int get hashCode => Object.hash(SmsCaptureOff, apiLevel);

  @override
  String toString() => 'SmsCaptureOff(apiLevel: $apiLevel)';
}

/// Capture can't run on this build or device, for [reason].
final class SmsCaptureUnavailable extends SmsCaptureState {
  const SmsCaptureUnavailable(this.reason);

  final SmsCaptureUnavailableReason reason;

  @override
  bool operator ==(Object other) =>
      other is SmsCaptureUnavailable && other.reason == reason;

  @override
  int get hashCode => Object.hash(SmsCaptureUnavailable, reason);

  @override
  String toString() => 'SmsCaptureUnavailable(${reason.name})';
}
