import 'package:budgetmane/data/db/app_database.dart';
import 'package:budgetmane/data/errors/data_error.dart';
import 'package:budgetmane/data/repositories/award_repository.dart';
import 'package:budgetmane/domain/game/model/award_unlock.dart';
import 'package:budgetmane/state/celebration_queue.dart';
import 'package:budgetmane/state/clock_provider.dart';
import 'package:budgetmane/state/database_provider.dart';
import 'package:budgetmane/state/game/award_repository_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fixed_clock.dart';
import '../support/test_database.dart';

/// An [AwardRepository] whose [markSeen] always fails.
class _FailingRepository extends AwardRepository {
  _FailingRepository(super.db);

  int calls = 0;

  @override
  Future<void> markSeen(Iterable<String> ids, int seenAt) async {
    calls++;
    throw DataError(Exception('disk full'), StackTrace.current);
  }
}

AwardUnlock _u(String id, [int at = 1000]) =>
    AwardUnlock(awardId: id, unlockedAt: at);

void main() {
  group('nextCelebration', () {
    test('is null with nothing unseen', () {
      expect(nextCelebration(const []), isNull);
    });

    test('is the single award with one unseen', () {
      expect(
        nextCelebration([_u('first-log')]),
        SingleCelebration(_u('first-log')),
      );
    });

    test('is the first of exactly 3, as a single', () {
      final c = nextCelebration([
        _u('first-log'),
        _u('survivor'),
        _u('level-5'),
      ]);
      expect(c, SingleCelebration(_u('first-log')));
    });

    test('is a summary of all of them past 3', () {
      final unseen = [
        _u('first-log'),
        _u('first-budget'),
        _u('survivor'),
        _u('level-5'),
      ];
      final c = nextCelebration(unseen);
      expect(c, isA<SummaryCelebration>());
      expect((c! as SummaryCelebration).unlocks, unseen);
      expect(c.awardIds, ['first-log', 'first-budget', 'survivor', 'level-5']);
      expect(c, SummaryCelebration(unseen));
      expect(c.hashCode, SummaryCelebration(unseen).hashCode);
    });

    test('skips ids outside the catalog', () {
      expect(nextCelebration([_u('retired-award')]), isNull);
      expect(
        nextCelebration([_u('retired-award'), _u('first-log')]),
        SingleCelebration(_u('first-log')),
      );
      final c = nextCelebration([
        _u('retired-award'),
        _u('first-log'),
        _u('survivor'),
        _u('level-5'),
      ]);
      expect(c, SingleCelebration(_u('first-log')));
    });

    test('the delays and threshold match the spec', () {
      expect(firstCelebrationDelay, const Duration(seconds: 4));
      expect(nextCelebrationDelay, const Duration(seconds: 6));
      expect(celebrationSummaryThreshold, 3);
    });
  });

  group('CelebrationQueue.markSeen', () {
    late AppDatabase db;

    setUp(() => db = openTestDatabase());
    tearDown(() => db.close());

    test('stamps the clock on every covered id', () async {
      final container = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(FixedClock(7777)),
        ],
      );
      addTearDown(container.dispose);
      final repo = container.read(awardRepositoryProvider);
      await repo.unlock(['first-log', 'survivor', 'level-5'], 1000);

      await container
          .read(celebrationQueueProvider)
          .markSeen(SummaryCelebration([_u('first-log'), _u('survivor')]));

      expect(
        await repo.all(),
        unorderedEquals([
          const AwardUnlock(
            awardId: 'first-log',
            unlockedAt: 1000,
            seenAt: 7777,
          ),
          const AwardUnlock(
            awardId: 'survivor',
            unlockedAt: 1000,
            seenAt: 7777,
          ),
          const AwardUnlock(awardId: 'level-5', unlockedAt: 1000),
        ]),
      );
    });

    test('swallows a DataError, leaving the row unseen', () async {
      final failing = _FailingRepository(db);
      final container = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(db),
          awardRepositoryProvider.overrideWithValue(failing),
          clockProvider.overrideWithValue(FixedClock(7777)),
        ],
      );
      addTearDown(container.dispose);
      await AwardRepository(db).unlock(['first-log'], 1000);

      await container
          .read(celebrationQueueProvider)
          .markSeen(SingleCelebration(_u('first-log')));

      expect(failing.calls, 1);
      expect(await AwardRepository(db).watchUnseen().first, [_u('first-log')]);
    });
  });

  test('unseenAwardsProvider streams the unseen unlocks', () async {
    final db = openTestDatabase();
    addTearDown(db.close);
    final container = ProviderContainer(
      overrides: [databaseProvider.overrideWithValue(db)],
    );
    addTearDown(container.dispose);
    final sub = container.listen(unseenAwardsProvider, (_, _) {});
    addTearDown(sub.close);
    expect(await container.read(unseenAwardsProvider.future), isEmpty);
    await container.read(awardRepositoryProvider).unlock(['first-log'], 5);
    await pumpEventQueue();
    expect(container.read(unseenAwardsProvider).value, [_u('first-log', 5)]);
  });
}
