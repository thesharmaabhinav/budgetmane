import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../domain/game/model/xp_header_data.dart';
import '../../../l10n/app_localizations.dart';
import '../../../state/game/xp_header_provider.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_tokens.dart';
import '../../theme/app_typography.dart';
import '../../widgets/level_badge.dart';
import '../../widgets/xp_bar.dart';

/// Home's `xpHeader` slot: the [LevelBadge], then the [XpBar] with
/// "400 / 800 XP" and, when the logging streak is above 0, a flame and the
/// streak beneath it.
///
/// While loading or on error it shows nothing; the health card reports load
/// failures. TalkBack reads the header as one node, for example "Level 8,
/// 400 of 800 XP to level 9, 12-day logging streak".
class XpHeader extends ConsumerWidget {
  const XpHeader({super.key});

  /// Keys, for tests.
  static const Key progressKey = ValueKey('xpHeaderProgress');
  static const Key streakKey = ValueKey('xpHeaderStreak');

  /// The sentence TalkBack reads for [data]; the streak clause is left out
  /// at 0.
  static String semanticsLabel(AppLocalizations l10n, XpHeaderData data) {
    final xp = l10n.gameXpSemantics(
      data.level,
      data.xpIntoLevel,
      data.xpForNextLevel,
      data.level + 1,
    );
    return data.logStreak > 0
        ? l10n.gameXpSemanticsWithStreak(
            xp,
            l10n.gameLogStreakSemantics(data.logStreak),
          )
        : xp;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(xpHeaderProvider);
    if (data.hasError) return const SizedBox.shrink();
    final value = data.value;
    if (value == null) return const SizedBox.shrink();

    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final meta = AppTypography.meta.copyWith(color: colors.inkSecondary);

    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.s4),
      child: Semantics(
        container: true,
        label: semanticsLabel(l10n, value),
        excludeSemantics: true,
        child: Row(
          children: [
            LevelBadge(level: value.level),
            const SizedBox(width: AppSpacing.s4),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  XpBar(
                    level: value.level,
                    xpIntoLevel: value.xpIntoLevel,
                    xpForNextLevel: value.xpForNextLevel,
                  ),
                  const SizedBox(height: AppSpacing.s2),
                  Wrap(
                    spacing: AppSpacing.s4,
                    runSpacing: AppSpacing.s1,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        l10n.gameXpProgress(
                          value.xpIntoLevel,
                          value.xpForNextLevel,
                        ),
                        key: progressKey,
                        style: meta,
                      ),
                      if (value.logStreak > 0)
                        Row(
                          key: streakKey,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              PhosphorIconsRegular.fire,
                              size: AppIconSize.small.value,
                              color: colors.inkPrimary,
                            ),
                            const SizedBox(width: AppSpacing.s1),
                            Text(
                              NumberFormat.decimalPattern(l10n.localeName)
                                  .format(value.logStreak),
                              style: meta,
                            ),
                          ],
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
