import '../model/backup_manifest.dart';

/// The eight v1 tables a restorable backup database must hold (AD-11).
const Set<String> backupRequiredTables = {
  'transactions',
  'categories',
  'budgets',
  'budget_limits',
  'budget_resets',
  'sender_rules',
  'settings',
  'award_unlocks',
};

/// The verdict of [checkManifest].
sealed class ManifestCheck {
  const ManifestCheck();
}

/// The manifest is restorable; its database must have `user_version`
/// [schemaVersion].
final class ManifestAccepted extends ManifestCheck {
  const ManifestAccepted(this.schemaVersion);

  final int schemaVersion;

  @override
  bool operator ==(Object other) =>
      other is ManifestAccepted && other.schemaVersion == schemaVersion;

  @override
  int get hashCode => schemaVersion.hashCode;
}

/// The backup comes from a newer schema than this app's.
final class ManifestNewer extends ManifestCheck {
  const ManifestNewer();
}

/// The manifest is not a BudgetMane backup manifest.
final class ManifestInvalid extends ManifestCheck {
  const ManifestInvalid();
}

/// Checks a decoded `manifest.json` against an app whose drift schema is
/// [appSchemaVersion] (AD-11 Validation).
///
/// It is invalid unless [json] is a map whose `format` is the integer
/// [BackupManifest.currentFormat] and whose `schemaVersion` is an integer of
/// at least 1; a `schemaVersion` above [appSchemaVersion] is newer.
/// `appVersion` and `exportedAt` are not checked.
ManifestCheck checkManifest(Object? json, int appSchemaVersion) {
  if (json is! Map) return const ManifestInvalid();
  final format = json['format'];
  if (format is! int || format != BackupManifest.currentFormat) {
    return const ManifestInvalid();
  }
  final schemaVersion = json['schemaVersion'];
  if (schemaVersion is! int || schemaVersion < 1) {
    return const ManifestInvalid();
  }
  if (schemaVersion > appSchemaVersion) return const ManifestNewer();
  return ManifestAccepted(schemaVersion);
}

/// The `exportedAt` of a decoded `manifest.json`, in UTC epoch milliseconds,
/// or null when [json] is not a map or `exportedAt` is missing, not a
/// string, not ISO-8601, or has no zone (it is written in UTC).
int? manifestExportedAtUtcMs(Object? json) {
  if (json is! Map) return null;
  final value = json['exportedAt'];
  if (value is! String) return null;
  final parsed = DateTime.tryParse(value);
  if (parsed == null || !parsed.isUtc) return null;
  return parsed.millisecondsSinceEpoch;
}
