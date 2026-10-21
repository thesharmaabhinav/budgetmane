/// What the Kotlin `SmsChannel.status()` reports about SMS capture (AD-9).
final class CaptureStatus {
  const CaptureStatus({
    required this.listenerEnabled,
    required this.listenerConnected,
    required this.apiLevel,
    required this.lowRam,
    required this.hasDefaultSmsApp,
  });

  /// Notification access is granted to BudgetMane.
  final bool listenerEnabled;

  /// The listener is bound right now.
  final bool listenerConnected;

  /// The Android API level.
  final int apiLevel;

  /// `ActivityManager.isLowRamDevice()`.
  final bool lowRam;

  /// The device has a default SMS app.
  final bool hasDefaultSmsApp;

  @override
  bool operator ==(Object other) =>
      other is CaptureStatus &&
      other.listenerEnabled == listenerEnabled &&
      other.listenerConnected == listenerConnected &&
      other.apiLevel == apiLevel &&
      other.lowRam == lowRam &&
      other.hasDefaultSmsApp == hasDefaultSmsApp;

  @override
  int get hashCode => Object.hash(
    listenerEnabled,
    listenerConnected,
    apiLevel,
    lowRam,
    hasDefaultSmsApp,
  );

  @override
  String toString() =>
      'CaptureStatus(listenerEnabled: $listenerEnabled, '
      'listenerConnected: $listenerConnected, apiLevel: $apiLevel, '
      'lowRam: $lowRam, hasDefaultSmsApp: $hasDefaultSmsApp)';
}
