import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/game/model/award_shelf_item.dart';
import '../../../l10n/app_localizations.dart';
import '../../../state/game/awards_shelf_provider.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_tokens.dart';
import '../../theme/app_typography.dart';
import '../../widgets/award_medal.dart';
import '../../widgets/new_dot.dart';
import 'awards_screen.dart';

/// The You tab's awards preview: one card with "Awards", "3 of 18
/// unlocked" and up to [maxMedals] medals, the newest unlocks first, then
/// locked awards in catalog order. A [NewDot] marks each new award. Tapping
/// the card pushes [AwardsScreen] onto the tab's navigator.
///
/// Building it never writes settings. While loading or on error it shows
/// nothing.
class AwardsPreviewSection extends ConsumerWidget {
  const AwardsPreviewSection({super.key});

  /// The most medals the card shows.
  static const int maxMedals = 4;

  /// A medal's size on the card.
  static const double medalSize = 48;

  /// Keys, for tests.
  static const Key cardKey = ValueKey('awardsPreviewCard');
  static const Key countKey = ValueKey('awardsPreviewCount');

  /// The medals the card shows from [items]: unlocked ones, newest
  /// `unlockedAt` first (catalog order on ties), then locked ones in catalog
  /// order, at most [maxMedals].
  static List<AwardShelfItem> previewOf(List<AwardShelfItem> items) {
    final unlocked = [
      for (final i in items)
        if (i.isUnlocked) i,
    ];
    int catalogIndex(AwardShelfItem i) => items.indexOf(i);
    unlocked.sort((a, b) {
      final byTime = b.unlockedAt!.compareTo(a.unlockedAt!);
      return byTime != 0 ? byTime : catalogIndex(a).compareTo(catalogIndex(b));
    });
    return [
      ...unlocked,
      for (final i in items)
        if (!i.isUnlocked) i,
    ].take(maxMedals).toList();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(awardsPreviewProvider);
    if (data.hasError) return const SizedBox.shrink();
    final items = data.value;
    if (items == null) return const SizedBox.shrink();

    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final unlocked = items.where((i) => i.isUnlocked).length;
    final fresh = items.where((i) => i.isNew).length;
    final preview = l10n.gameAwardsPreviewSemantics(unlocked, items.length);
    final label = fresh > 0
        ? l10n.gameAwardsPreviewNewSemantics(
            preview,
            l10n.gameAwardsNewCount(fresh),
          )
        : preview;

    void open() => Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const AwardsScreen()));

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.s4),
      child: Semantics(
        button: true,
        label: label,
        excludeSemantics: true,
        onTap: open,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.xl),
          child: Material(
            color: colors.surfaceRaised,
            child: InkWell(
              key: cardKey,
              onTap: open,
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minHeight: AppSpacing.touchMin,
                ),
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.s4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.gameAwardsTitle,
                        style: AppTypography.headline.copyWith(
                          color: colors.inkPrimary,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.s1),
                      Text(
                        l10n.gameAwardsCount(unlocked, items.length),
                        key: countKey,
                        style: AppTypography.meta.copyWith(
                          color: colors.inkSecondary,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.s3),
                      Wrap(
                        spacing: AppSpacing.s3,
                        runSpacing: AppSpacing.s3,
                        children: [
                          for (final item in previewOf(items))
                            AwardMedalWithDot(item: item, size: medalSize),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// [item]'s medal, desaturated while locked, with a [NewDot] at its top
/// end when the award is new.
class AwardMedalWithDot extends StatelessWidget {
  const AwardMedalWithDot({super.key, required this.item, required this.size});

  final AwardShelfItem item;
  final double size;

  /// A greyscale colour matrix (Rec. 709 luma weights).
  static const ColorFilter greyscale = ColorFilter.matrix([
    0.2126, 0.7152, 0.0722, 0, 0, //
    0.2126, 0.7152, 0.0722, 0, 0, //
    0.2126, 0.7152, 0.0722, 0, 0, //
    0, 0, 0, 1, 0, //
  ]);

  @override
  Widget build(BuildContext context) {
    final medal = AwardMedal(
      awardId: item.awardId,
      size: size,
      locked: !item.isUnlocked,
    );
    return SizedBox.square(
      dimension: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          if (item.isUnlocked)
            medal
          else
            ColorFiltered(colorFilter: greyscale, child: medal),
          if (item.isNew)
            const PositionedDirectional(top: 0, end: 0, child: NewDot()),
        ],
      ),
    );
  }
}
