import 'package:drift/drift.dart';

/// Sticky award unlocks (AD-8). `awardId` is a catalog slug.
@DataClassName('AwardUnlockRow')
class AwardUnlocks extends Table {
  TextColumn get awardId => text()();
  IntColumn get unlockedAt => integer()();
  IntColumn get seenAt => integer().nullable()();

  @override
  Set<Column> get primaryKey => {awardId};
}
