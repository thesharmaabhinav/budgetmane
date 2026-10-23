import 'dart:async';

import 'package:drift/drift.dart';

import '../../domain/errors/model/domain_error.dart';
import '../../domain/game/model/award_unlock.dart';
import '../../domain/game/model/catalog.dart';
import '../db/app_database.dart';
import '../errors/data_error.dart';

/// The only writer of the `award_unlocks` table (AD-3, AD-8).
///
/// Unlocks are sticky: inserting an id that is already unlocked is a no-op
/// that keeps its first `unlockedAt`, and nothing here deletes a row. The
/// only update is [markSeen], which stamps `seenAt` once.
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

  /// The unlocks whose celebration has not been dismissed (`seenAt` null),
  /// ordered by `unlockedAt`, then by the id's index in
  /// `GameCatalog.awardIds`. Re-emitted whenever `award_unlocks` changes.
  ///
  /// A storage failure reaches subscribers as a [DataError].
  Stream<List<AwardUnlock>> watchUnseen() =>
      (_db.select(_db.awardUnlocks)..where((t) => t.seenAt.isNull()))
          .watch()
          .map(
            (rows) => [
              for (final r in rows)
                AwardUnlock(awardId: r.awardId, unlockedAt: r.unlockedAt),
            ]..sort(_byUnlockThenCatalog),
          )
          .transform(_dataErrors());

  /// Every unlock, ordered by the id's index in `GameCatalog.awardIds`
  /// (ids outside the catalog last, by id). Re-emitted whenever
  /// `award_unlocks` changes.
  ///
  /// A storage failure reaches subscribers as a [DataError].
  Stream<List<AwardUnlock>> watchAll() => _db
      .select(_db.awardUnlocks)
      .watch()
      .map(
        (rows) => [
          for (final r in rows)
            AwardUnlock(
              awardId: r.awardId,
              unlockedAt: r.unlockedAt,
              seenAt: r.seenAt,
            ),
        ]..sort(_byCatalog),
      )
      .transform(_dataErrors());

  /// Rethrows stream errors that are storage exceptions as [DataError].
  static StreamTransformer<List<AwardUnlock>, List<AwardUnlock>>
  _dataErrors() => StreamTransformer.fromHandlers(
    handleError: (error, stackTrace, sink) => sink.addError(
      error is Exception && error is! DataError && error is! DomainError
          ? DataError(error, stackTrace)
          : error,
      stackTrace,
    ),
  );

  /// Sets `seenAt` to [seenAt] (UTC epoch ms) on each of [ids] whose
  /// `seenAt` is still null, in one transaction. An already-seen row keeps
  /// its first `seenAt`; an id with no row is ignored.
  ///
  /// Throws [DataError] when the write fails; nothing is written then.
  Future<void> markSeen(Iterable<String> ids, int seenAt) async {
    final wanted = ids.toSet();
    if (wanted.isEmpty) return;
    await _guard(
      () => _db.transaction(() async {
        await (_db.update(_db.awardUnlocks)
              ..where((t) => t.awardId.isIn(wanted) & t.seenAt.isNull()))
            .write(AwardUnlocksCompanion(seenAt: Value(seenAt)));
      }),
    );
  }

  static int _byUnlockThenCatalog(AwardUnlock a, AwardUnlock b) {
    final byTime = a.unlockedAt.compareTo(b.unlockedAt);
    if (byTime != 0) return byTime;
    return _catalogIndex(a.awardId).compareTo(_catalogIndex(b.awardId));
  }

  static int _byCatalog(AwardUnlock a, AwardUnlock b) {
    final byIndex = _catalogIndex(a.awardId)
        .compareTo(_catalogIndex(b.awardId));
    if (byIndex != 0) return byIndex;
    return a.awardId.compareTo(b.awardId);
  }

  /// The id's index in `GameCatalog.awardIds`; an unknown id sorts last.
  static int _catalogIndex(String id) {
    final i = GameCatalog.awardIds.indexOf(id);
    return i < 0 ? GameCatalog.awardIds.length : i;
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
