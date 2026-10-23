import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/game/model/xp_header_data.dart';
import '../../domain/game/model/you_progress_data.dart';
import '../../domain/game/rules/level.dart';
import '../../domain/game/rules/terms.dart';
import '../game_snapshot_provider.dart';
import 'total_xp_provider.dart';

/// What Home's XP header shows: the level, into and next values from
/// [totalXpProvider] and the streak from [gameSnapshotProvider]. Loading and
/// errors pass through, including a [StateError] from `totalXp`. Nothing is
/// stored (AD-2).
final xpHeaderProvider = Provider<AsyncValue<XpHeaderData>>((ref) {
  final snapshot = ref.watch(gameSnapshotProvider);
  return ref
      .watch(totalXpProvider)
      .whenData(
        (xp) => XpHeaderData(
          level: level(xp),
          xpIntoLevel: xpIntoLevel(xp),
          xpForNextLevel: xpForNextLevel(xp),
          // The total has a value only when the snapshot has one.
          logStreak: logStreak(snapshot.requireValue),
        ),
      );
});

/// What the You tab's Progress section shows: the [xpHeaderProvider] data
/// plus the total XP. Loading and errors pass through.
final youProgressProvider = Provider<AsyncValue<YouProgressData>>((ref) {
  final header = ref.watch(xpHeaderProvider);
  final total = ref.watch(totalXpProvider);
  return header.whenData(
    (h) => YouProgressData(header: h, totalXp: total.requireValue),
  );
});
