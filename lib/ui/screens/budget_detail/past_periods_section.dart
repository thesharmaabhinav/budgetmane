import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../l10n/app_localizations.dart';
import '../../../state/budget/budget_detail_provider.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_tokens.dart';
import '../../theme/app_typography.dart';
import '../../widgets/status_chip.dart';
import '../../widgets/transaction_row.dart';

/// The past-periods section of an active or ended budget's detail: a
/// [SectionLabel], then one row per period, newest first, with its dates, a
/// [StatusChip] and its limit and net spend; or `budgetPastPeriodsEmpty`
/// when there are none.
class PastPeriodsSection extends StatelessWidget {
  const PastPeriodsSection({super.key, required this.past});

  final List<PastPeriodItem> past;

  /// Keys, for tests.
  static const Key emptyKey = ValueKey('budgetDetailPastEmpty');
  static Key rowKey(int startUtcMs) => ValueKey('budgetDetailPast$startUtcMs');

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final locale = l10n.localeName;
    final dates = DateFormat.MMMd(locale);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionLabel(l10n.budgetPastPeriods),
        const SizedBox(height: AppSpacing.s2),
        if (past.isEmpty)
          Text(
            l10n.budgetPastPeriodsEmpty,
            key: emptyKey,
            style: AppTypography.body.copyWith(color: colors.inkSecondary),
          )
        else
          for (final item in past)
            MergeSemantics(
              key: rowKey(item.period.period.startUtcMs),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.s2),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: AppSpacing.s2,
                      runSpacing: AppSpacing.s1,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          l10n.budgetPeriodRange(
                            dates.format(item.dates.first),
                            dates.format(item.dates.last),
                          ),
                          style: AppTypography.headline.copyWith(
                            color: colors.inkPrimary,
                          ),
                        ),
                        StatusChip(status: item.period.status),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.s1 / 2),
                    Text(
                      l10n.budgetPastPeriodMeta(
                        formatMoney(item.period.limit, locale),
                        formatMoney(item.period.netSpend, locale),
                      ),
                      style: AppTypography.meta.copyWith(
                        color: colors.inkSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
      ],
    );
  }
}

/// A section label in `labelCaps`, read by TalkBack as a header.
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      container: true,
      header: true,
      child: Text(
        text.toUpperCase(),
        style: AppTypography.labelCaps.copyWith(color: colors.inkSecondary),
      ),
    );
  }
}
