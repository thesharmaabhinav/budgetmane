import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/game/model/award_shelf_item.dart';
import '../../domain/game/model/award_unlock.dart';
import '../../domain/game/model/catalog.dart';
import '../../domain/time/model/clock.dart';
import '../../domain/time/rules/local_time.dart';
import '../clock_provider.dart';
import '../settings/settings_provider.dart';
import 'award_repository_provider.dart';

/// One [AwardShelfItem] per `GameCatalog.awardIds` entry, in catalog order,
/// from [unlocks]. Rows whose id is not in the catalog are ignored.
///
/// An item is new when it is unlocked and either [openedAt] is null (the
/// shelf never opened) or it unlocked after [openedAt]. Its local date comes
/// from [localWallClock] in [clock]'s zone.
List<AwardShelfItem> shelfItems(
  List<AwardUnlock> unlocks, {
  required int? openedAt,
  required Clock clock,
}) {
  final byId = {for (final u in unlocks) u.awardId: u};
  return List.unmodifiable([
    for (final id in GameCatalog.awardIds)
      if (byId[id] case final u?)
        AwardShelfItem(
          awardId: id,
          unlockedAt: u.unlockedAt,
          unlockedOn: localWallClock(u.unlockedAt, clock),
          isNew: openedAt == null || u.unlockedAt > openedAt,
        )
      else
        AwardShelfItem(
          awardId: id,
          unlockedAt: null,
          unlockedOn: null,
          isNew: false,
        ),
  ]);
}

/// Every award unlock, in catalog order. A failed read is not retried.
final awardUnlocksProvider = StreamProvider<List<AwardUnlock>>(
  retry: (_, _) => null,
  (ref) => ref.watch(awardRepositoryProvider).watchAll(),
);

/// The shelf items the You preview shows, "NEW" judged against the live
/// `awardsShelfOpenedAt`. Reading it never writes settings.
final awardsPreviewProvider = Provider<AsyncValue<List<AwardShelfItem>>>((ref) {
  final openedAt = ref.watch(
    settingsProvider.select((s) => s.awardsShelfOpenedAt),
  );
  final clock = ref.watch(clockProvider);
  return ref
      .watch(awardUnlocksProvider)
      .whenData((u) => shelfItems(u, openedAt: openedAt, clock: clock));
});
