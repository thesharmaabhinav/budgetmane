import 'dart:convert';

import 'package:drift/drift.dart';

import '../../domain/errors/model/domain_error.dart';
import '../../domain/settings/model/app_settings.dart';
import '../db/app_database.dart';
import '../errors/data_error.dart';

/// The only mapper between [AppSettings] and the `settings` table (AD-3).
///
/// Each row's key is an [AppSettings] field name and its `valueJson` is that
/// field's JSON value.
class SettingsRepository {
  SettingsRepository(this._db);

  final AppDatabase _db;

  /// The stored settings. A row whose value is not valid JSON is skipped, and
  /// a missing or invalid field takes its default.
  ///
  /// Throws [DataError] when the read fails.
  Future<AppSettings> load() => _guard(() async {
    final rows = await _db.select(_db.settings).get();
    final json = <String, Object?>{};
    for (final row in rows) {
      try {
        json[row.key] = jsonDecode(row.valueJson);
      } on FormatException {
        continue;
      }
    }
    return AppSettings.fromJson(json);
  });

  /// Upserts every field of [settings] in one transaction.
  ///
  /// Throws [DataError] when the write fails; nothing is written then.
  Future<void> save(AppSettings settings) => _guard(
    () => _db.transaction(() async {
      await _db.batch((batch) {
        for (final MapEntry(:key, :value) in settings.toJson().entries) {
          batch.insert(
            _db.settings,
            SettingsCompanion.insert(key: key, valueJson: jsonEncode(value)),
            mode: InsertMode.insertOrReplace,
          );
        }
      });
    }),
  );

  /// Runs [body], rethrowing storage exceptions as [DataError]. Dart
  /// [Error]s (bugs) pass through unwrapped.
  Future<T> _guard<T>(Future<T> Function() body) async {
    try {
      return await body();
    } on DomainError {
      rethrow;
    } on DataError {
      rethrow;
    } on Exception catch (error, stackTrace) {
      throw DataError(error, stackTrace);
    }
  }
}
