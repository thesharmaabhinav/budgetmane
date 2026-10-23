/// A sticky award unlock (the `award_unlocks` table, AD-8).
///
/// [awardId] is a `GameCatalog.awardIds` slug. [unlockedAt] and [seenAt] are
/// UTC epoch ms; [seenAt] is null until the unlock's celebration is
/// dismissed.
final class AwardUnlock {
  const AwardUnlock({
    required this.awardId,
    required this.unlockedAt,
    this.seenAt,
  });

  final String awardId;
  final int unlockedAt;
  final int? seenAt;

  @override
  bool operator ==(Object other) =>
      other is AwardUnlock &&
      other.awardId == awardId &&
      other.unlockedAt == unlockedAt &&
      other.seenAt == seenAt;

  @override
  int get hashCode => Object.hash(awardId, unlockedAt, seenAt);

  @override
  String toString() =>
      'AwardUnlock($awardId, unlocked $unlockedAt, seen $seenAt)';
}
