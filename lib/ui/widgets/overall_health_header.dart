import 'package:flutter/material.dart';

import '../../domain/budget/model/hp_band.dart';
import '../../l10n/app_localizations.dart';
import '../theme/app_colors.dart';
import '../theme/app_tokens.dart';
import '../theme/app_typography.dart';

/// The overall-health header shared by Home's health card and Insights:
/// the "OVERALL HEALTH" label in `label-caps`, then [percent] in `display`
/// colored by [band], with the text band label in `headline` beside it.
///
/// [percent] and [band] come from `homeHealthProvider` as is; this widget
/// computes nothing. TalkBack reads it as one header node, "Overall
/// health, 62 percent, healthy".
class OverallHealthHeader extends StatelessWidget {
  const OverallHealthHeader({
    super.key,
    required this.percent,
    required this.band,
    this.percentKey,
    this.bandKey,
  });

  /// The whole percent, 0 to 100.
  final int percent;
  final HpBand band;

  /// Optional keys for the percent and band texts, for tests.
  final Key? percentKey;
  final Key? bandKey;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final bandColor = switch (band) {
      HpBand.healthy => colors.hpHealthy,
      HpBand.low => colors.hpLow,
      HpBand.debt => colors.hpDebt,
    };
    return Semantics(
      container: true,
      header: true,
      excludeSemantics: true,
      label: l10n.budgetOverallSemantics(percent, l10n.budgetBand(band.name)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.budgetOverallTitle.toUpperCase(),
            style: AppTypography.labelCaps.copyWith(color: colors.inkSecondary),
          ),
          const SizedBox(height: AppSpacing.s2),
          Wrap(
            spacing: AppSpacing.s3,
            runSpacing: AppSpacing.s1,
            crossAxisAlignment: WrapCrossAlignment.end,
            children: [
              Text(
                l10n.budgetOverallPercent(percent),
                key: percentKey,
                style: AppTypography.display.copyWith(color: bandColor),
              ),
              Text(
                l10n.budgetBandLabel(band.name),
                key: bandKey,
                style: AppTypography.headline.copyWith(
                  color: colors.inkSecondary,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
