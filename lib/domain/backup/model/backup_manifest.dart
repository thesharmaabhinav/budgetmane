/// The `manifest.json` written at the root of a backup zip.
///
/// `format` 1 is the unencrypted zip; 2 is reserved for a future encrypted
/// backup.
final class BackupManifest {
  const BackupManifest({
    required this.schemaVersion,
    required this.appVersion,
    required this.exportedAtUtcMs,
  });

  /// The only format this app writes.
  static const int currentFormat = 1;

  int get format => currentFormat;

  /// The drift `schemaVersion` of the exported database.
  final int schemaVersion;

  /// `<name>+<build>`, or `unknown` when the build could not be read.
  final String appVersion;

  /// When the export was taken, in UTC epoch milliseconds.
  final int exportedAtUtcMs;

  /// The manifest's JSON object; `exportedAt` is UTC ISO-8601.
  Map<String, Object> toJson() => {
    'format': format,
    'schemaVersion': schemaVersion,
    'appVersion': appVersion,
    'exportedAt': DateTime.fromMillisecondsSinceEpoch(
      exportedAtUtcMs,
      isUtc: true,
    ).toIso8601String(),
  };
}
