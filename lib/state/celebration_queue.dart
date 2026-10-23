import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/errors/data_error.dart';
import '../domain/game/model/award_unlock.dart';
import '../domain/game/model/catalog.dart';
import 'clock_provider.dart';
import 'game/award_repository_provider.dart';

/// How long after the unseen list turns non-empty the first celebration of
/// a run waits. Longer than the level badge's 900ms pulse, so a `level-*`
/// unlock pulses first.
const firstCelebrationDelay = Duration(seconds: 4);

/// How long after a dismissal the next celebration of the same run waits.
const nextCelebrationDelay = Duration(seconds: 6);

/// More unseen unlocks than this show as one [SummaryCelebration].
const celebrationSummaryThreshold = 3;

/// The unlocks whose celebration has not been dismissed, oldest first. A
/// failed read is not retried.
final unseenAwardsProvider = StreamProvider<List<AwardUnlock>>(
  retry: (_, _) => null,
  (ref) => ref.watch(awardRepositoryProvider).watchUnseen(),
);

/// What the celebration overlay shows next.
sealed class Celebration {
  const Celebration();

  /// The award ids this celebration covers, in display order.
  List<String> get awardIds;
}

/// One award's celebration.
final class SingleCelebration extends Celebration {
  const SingleCelebration(this.unlock);

  final AwardUnlock unlock;

  @override
  List<String> get awardIds => [unlock.awardId];

  @override
  bool operator ==(Object other) =>
      other is SingleCelebration && other.unlock == unlock;

  @override
  int get hashCode => unlock.hashCode;
}

/// One celebration for many unlocks at once.
final class SummaryCelebration extends Celebration {
  SummaryCelebration(List<AwardUnlock> unlocks)
    : unlocks = List.unmodifiable(unlocks);

  final List<AwardUnlock> unlocks;

  @override
  List<String> get awardIds => [for (final u in unlocks) u.awardId];

  @override
  bool operator ==(Object other) =>
      other is SummaryCelebration && listEquals(other.unlocks, unlocks);

  @override
  int get hashCode => Object.hashAll(unlocks);
}

/// The next celebration for the [all] unseen unlocks (oldest first), skipping
/// ids outside `GameCatalog.awardIds`: none when none remain, a summary of
/// all of them when more than [celebrationSummaryThreshold] remain,
/// otherwise the first as a single.
Celebration? nextCelebration(List<AwardUnlock> all) {
  final unseen = [
    for (final u in all)
      if (GameCatalog.awardIds.contains(u.awardId)) u,
  ];
  if (unseen.isEmpty) return null;
  if (unseen.length > celebrationSummaryThreshold) {
    return SummaryCelebration(unseen);
  }
  return SingleCelebration(unseen.first);
}

/// Marks celebrations seen.
final celebrationQueueProvider = Provider<CelebrationQueue>(
  CelebrationQueue.new,
);

class CelebrationQueue {
  CelebrationQueue(this._ref);

  final Ref _ref;

  /// Stamps `seenAt` = now on every unlock [celebration] covers. A
  /// [DataError] is logged in debug builds and swallowed: the rows stay
  /// unseen and replay on the next launch.
  Future<void> markSeen(Celebration celebration) async {
    try {
      await _ref
          .read(awardRepositoryProvider)
          .markSeen(celebration.awardIds, _ref.read(clockProvider).nowUtcMs());
    } on DataError catch (error) {
      if (kDebugMode) debugPrint('Award celebration not marked seen: $error');
    }
  }
}
