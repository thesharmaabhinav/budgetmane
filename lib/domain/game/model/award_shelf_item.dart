/// One award on the Awards shelf: its id, when it unlocked (if it has) and
/// whether it is "NEW" since the shelf last opened. Derived in memory and
/// never stored (AD-2).
final class AwardShelfItem {
  const AwardShelfItem({
    required this.awardId,
    required this.unlockedAt,
    required this.unlockedOn,
    required this.isNew,
  });

  /// A `GameCatalog.awardIds` slug.
  final String awardId;

  /// When the award unlocked, UTC epoch ms; null while locked.
  final int? unlockedAt;

  /// The local wall-clock time of [unlockedAt] (a UTC [DateTime] carrying
  /// the local fields); null while locked.
  final DateTime? unlockedOn;

  /// Unlocked after the shelf last opened, or the shelf never opened.
  final bool isNew;

  bool get isUnlocked => unlockedAt != null;

  @override
  bool operator ==(Object other) =>
      other is AwardShelfItem &&
      other.awardId == awardId &&
      other.unlockedAt == unlockedAt &&
      other.unlockedOn == unlockedOn &&
      other.isNew == isNew;

  @override
  int get hashCode => Object.hash(awardId, unlockedAt, unlockedOn, isNew);

  @override
  String toString() =>
      'AwardShelfItem($awardId, unlocked $unlockedAt, '
      '${isNew ? 'new' : 'not new'})';
}
