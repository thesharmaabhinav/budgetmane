/// What Home's XP header shows: the level, the XP earned into it, the XP
/// between it and the next level, and the logging streak. Derived in memory
/// from the game snapshot and never stored (AD-2).
final class XpHeaderData {
  const XpHeaderData({
    required this.level,
    required this.xpIntoLevel,
    required this.xpForNextLevel,
    required this.logStreak,
  }) : assert(xpForNextLevel > 0),
       assert(xpIntoLevel >= 0 && xpIntoLevel < xpForNextLevel);

  /// The current level, from 1.
  final int level;

  /// XP earned since reaching [level], from 0 up to [xpForNextLevel] − 1.
  final int xpIntoLevel;

  /// XP between [level] and the next level; always above 0.
  final int xpForNextLevel;

  /// Consecutive logged days ending today or yesterday; 0 when none.
  final int logStreak;

  @override
  bool operator ==(Object other) =>
      other is XpHeaderData &&
      other.level == level &&
      other.xpIntoLevel == xpIntoLevel &&
      other.xpForNextLevel == xpForNextLevel &&
      other.logStreak == logStreak;

  @override
  int get hashCode =>
      Object.hash(level, xpIntoLevel, xpForNextLevel, logStreak);

  @override
  String toString() =>
      'XpHeaderData(level $level, $xpIntoLevel / $xpForNextLevel XP, '
      'streak $logStreak)';
}
