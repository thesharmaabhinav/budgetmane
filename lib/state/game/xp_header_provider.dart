import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/game/model/xp_header_data.dart';
import '../../domain/game/rules/level.dart';
import '../../domain/game/rules/terms.dart';
import '../../domain/game/rules/xp.dart';
import '../game_snapshot_provider.dart';

/// What Home's XP header shows, derived from [gameSnapshotProvider] with the
/// XP, level and streak rules. Loading and errors pass through, including a
/// [StateError] from `totalXp`. Nothing is stored (AD-2).
final xpHeaderProvider = Provider<AsyncValue<XpHeaderData>>(
  (ref) => ref.watch(gameSnapshotProvider).whenData((s) {
    final xp = totalXp(s, s.nowUtcMs);
    return XpHeaderData(
      level: level(xp),
      xpIntoLevel: xpIntoLevel(xp),
      xpForNextLevel: xpForNextLevel(xp),
      logStreak: logStreak(s),
    );
  }),
);
