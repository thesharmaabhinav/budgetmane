import 'package:drift/drift.dart';

import '../../domain/errors/model/domain_error.dart';
import '../../domain/game/model/award_unlock.dart';
import '../../domain/game/model/catalog.dart';
import '../db/app_database.dart';
import '../errors/data_error.dart';

/// The only writer of the `award_unlocks` table (AD-3, AD-8).
///
/// Unlocks are sticky: inserting an id that is already unlocked is a no-op
/// that keeps its first `unlockedAt`, and nothing here deletes or updates a
/// row.
class AwardRepository {
  AwardRepository(this._db);

  final AppDatabase _db;

  /// Every unlock, in no particular order.
  ///
  /// Throws [DataError] when the read fails.
  Future<List<AwardUnlock>> all() => _guard(() async {
    final rows = await _db.select(_db.awardUnlocks).get();
    return [
      for (final r in rows)
        AwardUnlock(
          awardId: r.awardId,
          unlockedAt: r.unlockedAt,
          seenAt: r.seenAt,
        ),
    ];
  });

  /// Unlocks each of [ids] at [unlockedAt] (UTC epoch ms), not yet seen, in
  /// one transaction. An id that is already unlocked keeps its row.
  ///
  /// Throws [ArgumentError] when an id is not in `GameCatalog.awardIds`;
  /// nothing is written then. Throws [DataError] when the write fails;
  /// nothing is written then either.
  Future<void> unlock(Iterable<String> ids, int unlockedAt) async {
    final wanted = ids.toList();
    for (final id in wanted) {
      if (!GameCatalog.awardIds.contains(id)) {
        throw ArgumentError.value(id, 'ids', 'is not a catalog award id');
      }
    }
    await _guard(
      () => _db.transaction(() async {
        await _db.batch((batch) {
          for (final id in wanted) {
            batch.insert(
              _db.awardUnlocks,
              AwardUnlocksCompanion.insert(awardId: id, unlockedAt: unlockedAt),
              mode: InsertMode.insertOrIgnore,
            );
          }
        });
      }),
    );
  }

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
