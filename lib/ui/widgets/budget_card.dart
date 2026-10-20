import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../domain/budget/model/budget_card_data.dart';
import '../../l10n/app_localizations.dart';
import '../animation/damage_shake.dart';
import '../theme/app_colors.dart';
import '../theme/app_tokens.dart';
import '../theme/app_typography.dart';
import 'health_bar.dart';

/// One active budget: a `surface-raised` card at `rounded.xl` holding its
/// [HealthBar], then the period label ("12 days left", or "Last day"), a
/// Phosphor `Fire` flame with the count when `periodStreak >= 1`, and the
/// `ArrowBendDownRight` carry icon when penalty carry is on. With [onTap]
/// the whole card is a button with an ink splash at `rounded.xl`. A damage
/// hit on its bar shakes the card ([DamageShake]).
class BudgetCard extends StatelessWidget {
  const BudgetCard({super.key, required this.data, this.onTap});

  final BudgetCardData data;

  /// Opens the budget; with it the card is a button.
  final VoidCallback? onTap;

  /// Keys, for tests.
  static const Key periodKey = ValueKey('budgetCardPeriod');
  static const Key streakKey = ValueKey('budgetCardStreak');
  static const Key carryKey = ValueKey('budgetCardCarry');

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final view = data.view;
    final streak = view.periodStreak;
    final meta = AppTypography.meta.copyWith(color: colors.inkSecondary);

    final radius = BorderRadius.circular(AppRadius.xl);
    final periodText = data.daysLeft <= 1
        ? l10n.budgetLastDay
        : l10n.budgetDaysLeft(data.daysLeft);
    final content = Padding(
      padding: const EdgeInsets.all(AppSpacing.s5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          HealthBar(data: data),
          const SizedBox(height: AppSpacing.s3),
          Wrap(
            spacing: AppSpacing.s4,
            runSpacing: AppSpacing.s1,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(periodText, key: periodKey, style: meta),
              if (streak >= 1)
                Semantics(
                  key: streakKey,
                  container: true,
                  label: l10n.budgetStreakSemantics(streak),
                  excludeSemantics: true,
                  child: Row(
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
                            .format(streak),
                        style: meta,
                      ),
                    ],
                  ),
                ),
              if (view.budget.carryPenalty)
                Icon(
                  PhosphorIconsRegular.arrowBendDownRight,
                  key: carryKey,
                  size: AppIconSize.small.value,
                  color: colors.inkSecondary,
                  semanticLabel: l10n.budgetCarryOnSemantics,
                ),
            ],
          ),
        ],
      ),
    );

    final onTap = this.onTap;
    // One TalkBack node for a tappable card: every line of it, as a button.
    // The bar and the flame are their own nodes otherwise, so the label is
    // built here rather than merged.
    final cardLabel = [
      HealthBar.semanticsLabel(l10n, data),
      periodText,
      if (streak >= 1) l10n.budgetStreakSemantics(streak),
      if (view.budget.carryPenalty) l10n.budgetCarryOnSemantics,
    ].join('\n');
    // A damage hit on the bar shakes the whole card.
    return DamageShake(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.surfaceRaised,
          borderRadius: radius,
        ),
        child: onTap == null
            ? content
            : Semantics(
                container: true,
                button: true,
                label: cardLabel,
                onTap: onTap,
                excludeSemantics: true,
                child: Material(
                  type: MaterialType.transparency,
                  borderRadius: radius,
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    borderRadius: radius,
                    onTap: onTap,
                    child: content,
                  ),
                ),
              ),
      ),
    );
  }
}
