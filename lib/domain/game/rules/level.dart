// The level curve (FR27), from `GameCatalog.levelXpFactor`. Derived from
// total XP on read, never stored (AD-2).

import '../model/catalog.dart';

/// The total XP needed to reach level [n]: `levelXpFactor × n × (n − 1)`.
///
/// Throws [ArgumentError] when [n] is below 1.
int xpForLevel(int n) {
  if (n < 1) throw ArgumentError.value(n, 'n', 'must be at least 1');
  return GameCatalog.levelXpFactor * n * (n - 1);
}

/// The level at [totalXp]: the largest n with `xpForLevel(n) ≤ totalXp`.
/// Level 1 starts at 0 XP, and there is no cap.
///
/// Throws [ArgumentError] when [totalXp] is negative.
int level(int totalXp) {
  _checkXp(totalXp);
  var n = 1;
  while (xpForLevel(n + 1) <= totalXp) {
    n++;
  }
  return n;
}

/// The XP earned since reaching the current level:
/// `totalXp − xpForLevel(level(totalXp))`.
///
/// Throws [ArgumentError] when [totalXp] is negative.
int xpIntoLevel(int totalXp) => totalXp - xpForLevel(level(totalXp));

/// The XP between the current level and the next:
/// `xpForLevel(level + 1) − xpForLevel(level)`, which is `100 × level`.
///
/// Throws [ArgumentError] when [totalXp] is negative.
int xpForNextLevel(int totalXp) {
  final n = level(totalXp);
  return xpForLevel(n + 1) - xpForLevel(n);
}

void _checkXp(int totalXp) {
  if (totalXp < 0) {
    throw ArgumentError.value(totalXp, 'totalXp', 'must not be negative');
  }
}
