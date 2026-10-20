import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../domain/budget/model/period_status.dart';
import '../../l10n/app_localizations.dart';
import '../theme/app_colors.dart';
import '../theme/app_tokens.dart';
import '../theme/app_typography.dart';

/// A past period's status: a `rounded.full` pill on `surface-raised-2` with
/// a leading Phosphor glyph and the label in `meta`, `ink-primary`.
///
/// Survived is `CheckCircle` in `hp-healthy`, Debt `WarningCircle` in
/// `hp-debt`, Partial `CircleHalf` and In grace `HourglassMedium`, both in
/// `ink-secondary`. The meaning is always in the text, never the color alone.
class StatusChip extends StatelessWidget {
  const StatusChip({super.key, required this.status});

  final PeriodStatus status;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final (IconData icon, Color iconColor, String label) = switch (status) {
      PeriodStatus.survived => (
        PhosphorIconsRegular.checkCircle,
        colors.hpHealthy,
        l10n.budgetStatusSurvived,
      ),
      PeriodStatus.debt => (
        PhosphorIconsRegular.warningCircle,
        colors.hpDebt,
        l10n.budgetStatusDebt,
      ),
      PeriodStatus.partial => (
        PhosphorIconsRegular.circleHalf,
        colors.inkSecondary,
        l10n.budgetStatusPartial,
      ),
      PeriodStatus.inGrace => (
        PhosphorIconsRegular.hourglassMedium,
        colors.inkSecondary,
        l10n.budgetStatusInGrace,
      ),
    };
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surfaceRaised2,
        borderRadius: BorderRadius.circular(AppRadius.full),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.s3,
          vertical: AppSpacing.s1,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: AppIconSize.small.value, color: iconColor),
            const SizedBox(width: AppSpacing.s1),
            Flexible(
              child: Text(
                label,
                style: AppTypography.meta.copyWith(color: colors.inkPrimary),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
