import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../l10n/app_localizations.dart';
import '../../../state/game/xp_header_provider.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_tokens.dart';
import '../../theme/app_typography.dart';
import '../../widgets/level_badge.dart';
import '../../widgets/xp_bar.dart';
import '../home/xp_header.dart';

/// The You tab's Progress: the [LevelBadge] and [XpBar], then "400 / 800
/// XP", "3,200 XP total" and, when the logging streak is above 0, a flame
/// with "12-day logging streak".
///
/// While loading or on error it shows nothing. TalkBack reads it as one
/// node, for example "Level 8, 400 of 800 XP to level 9, 12-day logging
/// streak, 3,200 XP total".
class ProgressSection extends ConsumerWidget {
  const ProgressSection({super.key});

  /// Keys, for tests.
  static const Key progressKey = ValueKey('youProgressXp');
  static const Key totalKey = ValueKey('youProgressTotal');
  static const Key streakKey = ValueKey('youProgressStreak');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(youProgressProvider);
    if (data.hasError) return const SizedBox.shrink();
    final value = data.value;
    if (value == null) return const SizedBox.shrink();

    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final meta = AppTypography.meta.copyWith(color: colors.inkSecondary);
    final header = value.header;

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.s4),
      child: Semantics(
        container: true,
        label: l10n.gameYouProgressSemantics(
          XpHeader.semanticsLabel(l10n, header),
          value.totalXp,
        ),
        excludeSemantics: true,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.xl),
          child: ColoredBox(
            color: colors.surfaceRaised,
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.s4),
              child: Row(
                children: [
                  LevelBadge(level: header.level),
                  const SizedBox(width: AppSpacing.s4),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        XpBar(
                          level: header.level,
                          xpIntoLevel: header.xpIntoLevel,
                          xpForNextLevel: header.xpForNextLevel,
                        ),
                        const SizedBox(height: AppSpacing.s2),
                        Text(
                          l10n.gameXpProgress(
                            header.xpIntoLevel,
                            header.xpForNextLevel,
                          ),
                          key: progressKey,
                          style: meta,
                        ),
                        const SizedBox(height: AppSpacing.s1),
                        Text(
                          l10n.gameTotalXp(value.totalXp),
                          key: totalKey,
                          style: AppTypography.body.copyWith(
                            color: colors.inkPrimary,
                          ),
                        ),
                        if (header.logStreak > 0) ...[
                          const SizedBox(height: AppSpacing.s1),
                          Row(
                            key: streakKey,
                            children: [
                              Icon(
                                PhosphorIconsRegular.fire,
                                size: AppIconSize.small.value,
                                color: colors.inkPrimary,
                              ),
                              const SizedBox(width: AppSpacing.s1),
                              Expanded(
                                child: Text(
                                  l10n.gameLogStreakSemantics(header.logStreak),
                                  style: meta,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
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
