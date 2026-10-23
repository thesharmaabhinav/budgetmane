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

  group('watchUnseen and markSeen', () {
    test('orders by unlockedAt, then by catalog index', () async {
      await repository.unlock(['level-5', 'first-log'], 2000);
      await repository.unlock(['survivor'], 1000);
      await repository.unlock(['first-budget'], 2000);
      expect(await repository.watchUnseen().first, [
        const AwardUnlock(awardId: 'survivor', unlockedAt: 1000),
        const AwardUnlock(awardId: 'first-log', unlockedAt: 2000),
        const AwardUnlock(awardId: 'first-budget', unlockedAt: 2000),
        const AwardUnlock(awardId: 'level-5', unlockedAt: 2000),
      ]);
    });

    test('re-emits after unlock and after markSeen', () async {
      final emissions = <List<String>>[];
      final sub = repository.watchUnseen().listen(
        (list) => emissions.add([for (final u in list) u.awardId]),
      );
      addTearDown(sub.cancel);
      await pumpEventQueue();
      await repository.unlock(['first-log', 'survivor'], 1000);
      await pumpEventQueue();
      await repository.markSeen(['first-log'], 5000);
      await pumpEventQueue();
      expect(emissions, [
        <String>[],
        ['first-log', 'survivor'],
        ['survivor'],
      ]);
    });

    test('markSeen keeps the first seenAt and ignores unknown ids', () async {
      await repository.unlock(['first-log', 'survivor'], 1000);
      await repository.markSeen(['first-log', 'not-an-award', 'level-5'], 5000);
      await repository.markSeen(['first-log', 'survivor'], 9000);
      expect(
        await repository.all(),
        unorderedEquals([
          const AwardUnlock(
            awardId: 'first-log',
            unlockedAt: 1000,
            seenAt: 5000,
          ),
          const AwardUnlock(
            awardId: 'survivor',
            unlockedAt: 1000,
            seenAt: 9000,
          ),
        ]),
      );
      expect(await repository.watchUnseen().first, isEmpty);
    });

    test('markSeen with no ids writes nothing', () async {
      await repository.unlock(['first-log'], 1000);
      await repository.markSeen(const [], 5000);
      expect(await repository.watchUnseen().first, hasLength(1));
    });

    test('storage failures become DataError', () async {
      // Fault injection on the throwaway in-memory test database only.
      await db.customStatement('DROP TABLE award_unlocks');
      await expectLater(
        repository.watchUnseen().first,
        throwsA(isA<DataError>()),
      );
      await expectLater(
        repository.markSeen(['first-log'], 1),
        throwsA(isA<DataError>()),
      );
    });
  });

  group('watchAll', () {
    test('every row in catalog order, with seenAt', () async {
      await repository.unlock(['level-5'], 1000);
      await repository.unlock(['survivor', 'first-log'], 3000);
      await repository.markSeen(['survivor'], 4000);
      expect(await repository.watchAll().first, [
        const AwardUnlock(awardId: 'first-log', unlockedAt: 3000),
        const AwardUnlock(
          awardId: 'survivor',
          unlockedAt: 3000,
          seenAt: 4000,
        ),
        const AwardUnlock(awardId: 'level-5', unlockedAt: 1000),
      ]);
    });

    test('a row outside the catalog sorts last', () async {
      await repository.unlock(['level-30'], 1000);
      // A retired id, written straight to the throwaway test database.
      await db.customStatement(
        "INSERT INTO award_unlocks (award_id, unlocked_at) "
        "VALUES ('retired-award', 500)",
      );
      final ids = [
        for (final u in await repository.watchAll().first) u.awardId,
      ];
      expect(ids, ['level-30', 'retired-award']);
    });

    test('re-emits on each unlock', () async {
      final emissions = <List<String>>[];
      final sub = repository.watchAll().listen(
        (rows) => emissions.add([for (final r in rows) r.awardId]),
      );
      addTearDown(sub.cancel);
      await pumpEventQueue();
      await repository.unlock(['survivor'], 1000);
      await pumpEventQueue();
      await repository.unlock(['first-log'], 2000);
      await pumpEventQueue();
      expect(emissions, [
        isEmpty,
        ['survivor'],
        ['first-log', 'survivor'],
      ]);
    });

    test('storage failures become DataError', () async {
      // Fault injection on the throwaway in-memory test database only.
      await db.customStatement('DROP TABLE award_unlocks');
      await expectLater(
        repository.watchAll().first,
        throwsA(isA<DataError>()),
      );
    });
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
