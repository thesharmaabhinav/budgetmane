import '../model/sms_capture_state.dart';

/// The first Android API level that can treat notification access as a
/// restricted setting for sideloaded installs.
const int restrictedSettingsMinApi = 33;

/// Whether the UI shows the "Allow restricted settings" steps (AD-9
/// Restricted settings): capture is [SmsCaptureOff] on API 33+ and the user
/// was already sent to the notification-access settings
/// ([notificationAccessAsked]). Android gives no API to detect the
/// restriction itself.
bool needsRestrictedGuidance(
  SmsCaptureState state, {
  required bool notificationAccessAsked,
}) =>
    state is SmsCaptureOff &&
    state.apiLevel >= restrictedSettingsMinApi &&
    notificationAccessAsked;
