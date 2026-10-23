import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/game/rules/xp.dart';
import '../game_snapshot_provider.dart';

/// The total XP of [gameSnapshotProvider]'s snapshot at its `now`, computed
/// once per snapshot and shared by the XP header and the You progress.
/// Loading and errors pass through, including a [StateError] from
/// `totalXp`. Nothing is stored (AD-2).
final totalXpProvider = Provider<AsyncValue<int>>(
  (ref) =>
      ref.watch(gameSnapshotProvider).whenData((s) => totalXp(s, s.nowUtcMs)),
);
