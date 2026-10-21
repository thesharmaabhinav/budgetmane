/// Why SMS capture is unavailable; the UI explains it before offering paste.
enum SmsCaptureUnavailableReason {
  /// The build's flavor has no `src/notify/` (Gradle `notifyFlavors`).
  noNotifyFlavor,

  /// A low-RAM device at API 29 or lower, where Android never binds
  /// notification listeners.
  lowRamLegacy,

  /// The device has no default SMS app.
  noDefaultSmsApp,
}
