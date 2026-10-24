import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../domain/ledger/model/category.dart';
import '../../../domain/ledger/model/category_breakdown.dart';
import '../../../domain/ledger/model/transaction_direction.dart';
import '../../../domain/time/model/range_kind.dart';
import '../../../l10n/app_localizations.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_tokens.dart';
import '../../theme/app_typography.dart';
import '../../theme/category_icons.dart';
import '../../theme/category_palette.dart';
import '../../widgets/transaction_row.dart';

/// One direction's category breakdown in one currency: a heading ("Spent by
/// category", with " · USD" when [showCurrency]), a one-line summary naming
/// the biggest category, then one directly labeled horizontal bar per
/// category, largest first. No legend, no axes, no animation.
///
/// Each bar row is one TalkBack button ("Food, ₹4,850"); a tap calls
/// [onTapCategory]. Category color fills the bar and tints the icon only;
/// text stays in ink colors.
class CategoryChart extends StatelessWidget {
  const CategoryChart({
    super.key,
    required this.breakdown,
    required this.kind,
    required this.showCurrency,
    required this.onTapCategory,
  });

  final CategoryBreakdown breakdown;

  /// The selected range, for the summary's range word.
  final RangeKind kind;

  /// Whether the heading names the currency: its direction has several.
  final bool showCurrency;

  final ValueChanged<Category> onTapCategory;

  /// Keys, for tests.
  static Key chartKey(TransactionDirection direction, String currency) =>
      ValueKey('insightsChart${direction.name}$currency');
  static Key summaryKey(TransactionDirection direction, String currency) =>
      ValueKey('insightsSummary${direction.name}$currency');
  static Key barKey(
    TransactionDirection direction,
    String currency,
    String categoryId,
  ) => ValueKey('insightsBar${direction.name}$currency$categoryId');
  static Key barFillKey(
    TransactionDirection direction,
    String currency,
    String categoryId,
  ) => ValueKey('insightsBarFill${direction.name}$currency$categoryId');

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final direction = breakdown.direction;
    final currency = breakdown.currency;
    final debit = direction == TransactionDirection.debit;
    final base = debit ? l10n.insightsChartSpent : l10n.insightsChartReceived;
    final heading = showCurrency
        ? l10n.insightsChartCurrency(base, currency)
        : base;
    final totals = breakdown.totals;
    final top = totals.first;
    final rangeWord = switch (kind) {
      RangeKind.week => 'week',
      RangeKind.period => 'month',
      RangeKind.year => 'year',
    };
    final topAmount = formatMoney(top.total, l10n.localeName);
    final summary = debit
        ? l10n.insightsSummarySpent(top.category.name, rangeWord, topAmount)
        : l10n.insightsSummaryReceived(top.category.name, rangeWord, topAmount);
    final largest = totals
        .map((t) => t.total.amountMinor.abs())
        .reduce(math.max);

    return Column(
      key: chartKey(direction, currency),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            heading,
            style: AppTypography.headline.copyWith(color: colors.inkPrimary),
          ),
        ),
        const SizedBox(height: AppSpacing.s1),
        Text(
          summary,
          key: summaryKey(direction, currency),
          style: AppTypography.body.copyWith(color: colors.inkSecondary),
        ),
        const SizedBox(height: AppSpacing.s2),
        for (final t in totals)
          _BarRow(
            key: barKey(direction, currency, t.category.id),
            fillKey: barFillKey(direction, currency, t.category.id),
            total: t,
            fraction: largest == 0 ? 0 : t.total.amountMinor.abs() / largest,
            onTap: () => onTapCategory(t.category),
          ),
      ],
    );
  }
}

/// One category: icon, name and amount on a line, its bar beneath. One
/// TalkBack button, at least 48dp tall.
class _BarRow extends StatelessWidget {
  const _BarRow({
    super.key,
    required this.fillKey,
    required this.total,
    required this.fraction,
    required this.onTap,
  });

  /// Minimum visible width of a bar.
  static const double _minBar = 4;
  static const double _barHeight = 8;

  final Key fillKey;
  final CategoryTotal total;
  final double fraction;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final category = total.category;
    final tint = CategoryPalette.resolve(category.colorToken)
        .resolve(Theme.of(context).brightness);
    final amount = formatMoney(total.total, l10n.localeName);
    return Semantics(
      container: true,
      button: true,
      label: l10n.insightsBarSemantics(category.name, amount),
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadius.sm),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: AppSpacing.touchMin),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.s2),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Icon(
                        CategoryIcons.resolve(category.iconKey).regular,
                        size: AppIconSize.small.value,
                        color: tint,
                      ),
                      const SizedBox(width: AppSpacing.s3),
                      Expanded(
                        child: Text(
                          category.name,
                          style: AppTypography.body.copyWith(
                            color: colors.inkPrimary,
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.s2),
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: AlignmentDirectional.centerEnd,
                          child: Text(
                            amount,
                            style: AppTypography.moneyRow.copyWith(
                              color: colors.inkPrimary,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.s1),
                  LayoutBuilder(
                    builder: (context, constraints) => Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Container(
                        key: fillKey,
                        width: math.max(
                          _minBar,
                          constraints.maxWidth * fraction,
                        ),
                        height: _barHeight,
                        decoration: BoxDecoration(
                          color: tint,
                          borderRadius: BorderRadius.circular(AppRadius.xs),
                        ),
                      ),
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
