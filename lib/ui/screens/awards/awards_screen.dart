import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../domain/game/model/award_shelf_item.dart';
import '../../../l10n/app_localizations.dart';
import '../../../state/clock_provider.dart';
import '../../../state/game/awards_shelf_provider.dart';
import '../../../state/settings/settings_provider.dart';
import '../../shell/shell_insets.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_tokens.dart';
import '../../theme/app_typography.dart';
import '../../theme/award_copy.dart';
import '../../widgets/headers/back_header.dart';
import 'awards_preview_section.dart' show AwardMedalWithDot;

/// The Awards shelf, pushed from the You tab: every catalog award in a
/// 2-column grid. Locked awards show a desaturated medal and their
/// condition; unlocked ones their unlock date. A `NewDot` marks awards
/// unlocked since the shelf last opened.
///
/// Opening it records `awardsShelfOpenedAt` = now, but "NEW" is judged
/// against the value captured before that write, so the dots seen on this
/// visit stay until the user leaves.
class AwardsScreen extends ConsumerStatefulWidget {
  const AwardsScreen({super.key});

  /// The medal size on a tile.
  static const double medalSize = 72;

  /// The key of the tile for the award [awardId], for tests.
  static Key tileKey(String awardId) => ValueKey('awardTile$awardId');

  @override
  ConsumerState<AwardsScreen> createState() => _AwardsScreenState();
}

class _AwardsScreenState extends ConsumerState<AwardsScreen> {
  /// `awardsShelfOpenedAt` as it was before this visit.
  late final int? _previousOpenedAt;

  @override
  void initState() {
    super.initState();
    _previousOpenedAt = ref.read(settingsProvider).awardsShelfOpenedAt;
    // Record the visit only once the unlocks have data (not loading, not an
    // error over a stale value), so a loading or
    // failed read never clears NEW dots the user has not seen.
    ref.listenManual(awardUnlocksProvider, (_, next) {
      if (next is AsyncData && !_marked) {
        _marked = true;
        WidgetsBinding.instance.addPostFrameCallback((_) => _markOpened());
      }
    }, fireImmediately: true);
  }

  /// Whether this visit has been recorded.
  bool _marked = false;

  /// Records this visit. A failed save (a `DataError`) is logged in debug
  /// builds and ignored: the dots then show again next visit.
  Future<void> _markOpened() async {
    if (!mounted) return;
    final notifier = ref.read(settingsProvider.notifier);
    final now = ref.read(clockProvider).nowUtcMs();
    try {
      await notifier.markAwardsShelfOpened(now);
    } on Object catch (error) {
      if (kDebugMode) debugPrint('Awards shelf open not recorded: $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final clock = ref.watch(clockProvider);
    final unlocks = ref.watch(awardUnlocksProvider).value;
    final items = unlocks == null
        ? const <AwardShelfItem>[]
        : shelfItems(unlocks, openedAt: _previousOpenedAt, clock: clock);

    return Scaffold(
      backgroundColor: colors.pageBg,
      body: ListView(
        padding: ShellInsets.scroll(context),
        children: [
          BackHeader(title: l10n.gameAwardsTitle),
          const SizedBox(height: AppSpacing.s4),
          for (var i = 0; i < items.length; i += 2)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.s3),
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: AwardTile(item: items[i])),
                    const SizedBox(width: AppSpacing.s3),
                    Expanded(
                      child: i + 1 < items.length
                          ? AwardTile(item: items[i + 1])
                          : const SizedBox.shrink(),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// One award on the shelf: its medal (desaturated while locked, with a
/// `NewDot` when new), its title, and its condition while locked or its
/// unlock date once unlocked. TalkBack reads it as one node: "Survivor,
/// unlocked Oct 23, 2026, new" or "Survivor, locked, Survived a full budget
/// period".
class AwardTile extends StatelessWidget {
  AwardTile({required this.item})
    : super(key: AwardsScreen.tileKey(item.awardId));

  final AwardShelfItem item;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final copy = AwardCopy.of(l10n, item.awardId);
    final unlockedOn = item.unlockedOn;
    final date = unlockedOn == null
        ? null
        : DateFormat.yMMMd(l10n.localeName).format(unlockedOn);
    final String label;
    if (date == null) {
      label = l10n.gameAwardTileLockedSemantics(copy.title, copy.condition);
    } else {
      final unlocked = l10n.gameAwardTileUnlockedSemantics(copy.title, date);
      label = item.isNew ? l10n.gameAwardTileNewSemantics(unlocked) : unlocked;
    }

    return MergeSemantics(
      child: Semantics(
        label: label,
        excludeSemantics: true,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          child: ColoredBox(
            color: colors.surfaceRaised,
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.s3),
              child: Column(
                children: [
                  AwardMedalWithDot(item: item, size: AwardsScreen.medalSize),
                  const SizedBox(height: AppSpacing.s2),
                  Text(
                    copy.title,
                    textAlign: TextAlign.center,
                    style: AppTypography.body.copyWith(
                      color: colors.inkPrimary,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.s1),
                  Text(
                    date == null
                        ? copy.condition
                        : l10n.gameAwardUnlockedOn(date),
                    textAlign: TextAlign.center,
                    style: AppTypography.meta.copyWith(
                      color: colors.inkSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
