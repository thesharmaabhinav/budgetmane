import 'package:budgetmane/data/db/app_database.dart';
import 'package:budgetmane/data/errors/data_error.dart';
import 'package:budgetmane/data/repositories/award_repository.dart';
import 'package:budgetmane/domain/game/model/award_unlock.dart';
import 'package:budgetmane/domain/game/model/catalog.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/test_database.dart';

void main() {
  late AppDatabase db;
  late AwardRepository repository;

  setUp(() {
    db = openTestDatabase();
    repository = AwardRepository(db);
  });
  tearDown(() => db.close());

  test('all() is empty before any unlock', () async {
    expect(await repository.all(), isEmpty);
  });

  test('unlock inserts one unseen row per id', () async {
    await repository.unlock(['first-log', 'survivor'], 1000);
    expect(
      await repository.all(),
      unorderedEquals([
        const AwardUnlock(awardId: 'first-log', unlockedAt: 1000),
        const AwardUnlock(awardId: 'survivor', unlockedAt: 1000),
      ]),
    );
  });

  test('re-unlocking keeps the first unlockedAt', () async {
    await repository.unlock(['first-log'], 1000);
    await repository.unlock(['first-log', 'level-5'], 2000);
    await repository.unlock(['first-log', 'first-log'], 3000);
    expect(
      await repository.all(),
      unorderedEquals([
        const AwardUnlock(awardId: 'first-log', unlockedAt: 1000),
        const AwardUnlock(awardId: 'level-5', unlockedAt: 2000),
      ]),
    );
  });

  test('an unknown id throws ArgumentError and writes nothing', () async {
    await expectLater(
      repository.unlock(['first-log', 'not-an-award'], 1000),
      throwsArgumentError,
    );
    expect(await repository.all(), isEmpty);
  });

  test('every catalog id can be unlocked', () async {
    await repository.unlock(GameCatalog.awardIds, 5);
    final ids = [for (final u in await repository.all()) u.awardId];
    expect(ids, unorderedEquals(GameCatalog.awardIds));
  });

  test('storage failures become DataError', () async {
    // Fault injection on the throwaway in-memory test database only.
    await db.customStatement('DROP TABLE award_unlocks');
    await expectLater(repository.all(), throwsA(isA<DataError>()));
    await expectLater(
      repository.unlock(['first-log'], 1),
      throwsA(isA<DataError>()),
    );
  });

  test('AwardUnlock has value equality', () {
    const a = AwardUnlock(awardId: 'x', unlockedAt: 1, seenAt: 2);
    expect(a, const AwardUnlock(awardId: 'x', unlockedAt: 1, seenAt: 2));
    expect(
      a.hashCode,
      const AwardUnlock(awardId: 'x', unlockedAt: 1, seenAt: 2).hashCode,
    );
    expect(a, isNot(const AwardUnlock(awardId: 'x', unlockedAt: 1)));
    expect(a.toString(), contains('x'));
  });
}
