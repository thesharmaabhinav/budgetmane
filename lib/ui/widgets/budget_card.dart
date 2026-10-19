import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../domain/budget/model/budget_card_data.dart';
import '../../l10n/app_localizations.dart';
import '../theme/app_colors.dart';
import '../theme/app_tokens.dart';
import '../theme/app_typography.dart';
import 'health_bar.dart';

/// One active budget: a `surface-raised` card at `rounded.xl` holding its
/// [HealthBar], then the period label ("12 days left", or "Last day"), a
/// Phosphor `Fire` flame with the count when `periodStreak >= 1`, and the
/// `ArrowBendDownRight` carry icon when penalty carry is on.
class BudgetCard extends StatelessWidget {
  const BudgetCard({super.key, required this.data});

  final BudgetCardData data;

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

    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surfaceRaised,
        borderRadius: BorderRadius.circular(AppRadius.xl),
      ),
      child: Padding(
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
                Text(
                  data.daysLeft <= 1
                      ? l10n.budgetLastDay
                      : l10n.budgetDaysLeft(data.daysLeft),
                  key: periodKey,
                  style: meta,
                ),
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
      ),
    );
  }
}
