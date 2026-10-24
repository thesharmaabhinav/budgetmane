import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../domain/budget/model/home_health_data.dart';
import '../../../domain/budget/model/hp_band.dart';
import '../../../domain/ledger/model/ledger_query.dart';
import '../../../domain/ledger/model/transaction_direction.dart';
import '../../../domain/money/model/money.dart';
import '../../../domain/parsing/model/sms_capture_state.dart';
import '../../../domain/time/model/range_kind.dart';
import '../../../l10n/app_localizations.dart';
import '../../../state/budget/home_health_provider.dart';
import '../../../state/insights/insights_provider.dart';
import '../../../state/sms/sms_capture_available_provider.dart';
import '../../shell/shell_insets.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_tokens.dart';
import '../../theme/app_typography.dart';
import '../../widgets/buttons/secondary_button.dart';
import '../../widgets/overall_health_header.dart';
import '../../widgets/sms_capture_card.dart';
import '../../widgets/transaction_row.dart';
import '../all_transactions/all_transactions_screen.dart';
import '../transaction_sheet/transaction_sheet.dart';
import 'category_chart.dart';

/// The Insights tab: a Week / Month / Year switch (Month, the budget
/// period, by default), the range's real local dates, then the counted
/// debit totals ("Spent") and credit totals ("Received"), one `money-hero`
/// line per currency. A direction with no amounts is left out. Under the
/// totals, one [CategoryChart] per direction and currency; tapping a bar
/// opens All transactions limited to that category, range, direction and
/// currency (all named in its label), Counted selected, so the rows add up
/// to the bar.
///
/// With nothing counted in the range it shows `insightsEmpty` with Add
/// transaction, plus "Turn on SMS capture" while capture is off.
class InsightsScreen extends ConsumerWidget {
  const InsightsScreen({super.key});

  /// Keys, for tests.
  static Key switchKey(RangeKind kind) =>
      ValueKey('insightsSwitch${kind.name}');
  static const Key subtitleKey = ValueKey('insightsSubtitle');
  static const Key debitsKey = ValueKey('insightsDebits');
  static const Key creditsKey = ValueKey('insightsCredits');
  static const Key emptyKey = ValueKey('insightsEmpty');
  static const Key addKey = ValueKey('insightsAdd');
  static const Key turnOnKey = ValueKey('insightsTurnOnSms');
  static const Key errorKey = ValueKey('insightsError');
  static const Key healthKey = ValueKey('insightsHealth');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final kind = ref.watch(insightsRangeProvider);
    final insights = ref.watch(insightsTotalsProvider(kind));
    final data = insights.hasError ? null : insights.value;
    // Overall health is "now", not range-scoped: Home's value as is.
    final health = ref.watch(homeHealthProvider);
    final message = AppTypography.body.copyWith(color: colors.inkSecondary);

    String label(RangeKind k) => switch (k) {
      RangeKind.week => l10n.insightsWeek,
      RangeKind.period => l10n.insightsMonth,
      RangeKind.year => l10n.insightsYear,
    };

    return ListView(
      padding: ShellInsets.scroll(context),
      children: [
        const SizedBox(height: AppSpacing.s4),
        Semantics(
          header: true,
          child: Text(
            l10n.insightsTitle,
            style: AppTypography.title.copyWith(color: colors.inkPrimary),
          ),
        ),
        if (health case AsyncData(
          value: HomeHealthData(
            overall: double(),
            :final int percent,
            :final HpBand band,
          ),
        ))
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.s4),
            child: Material(
              key: healthKey,
              color: colors.surfaceRaised,
              borderRadius: BorderRadius.circular(AppRadius.xl),
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.s5),
                child: OverallHealthHeader(percent: percent, band: band),
              ),
            ),
          ),
        const SizedBox(height: AppSpacing.s4),
        Wrap(
          spacing: AppSpacing.s2,
          runSpacing: AppSpacing.s2,
          children: [
            for (final k in RangeKind.values)
              LedgerFilterChip(
                key: switchKey(k),
                label: label(k),
                selected: k == kind,
                onTap: () => ref.read(insightsRangeProvider.notifier).select(k),
              ),
          ],
        ),
        if (data != null) ...[
          const SizedBox(height: AppSpacing.s3),
          Text(
            _subtitle(l10n, data),
            key: subtitleKey,
            style: AppTypography.body.copyWith(color: colors.inkSecondary),
          ),
        ],
        const SizedBox(height: AppSpacing.s5),
        if (insights.hasError)
          Text(l10n.insightsLoadFailed, key: errorKey, style: message)
        else if (data != null && data.totals.isEmpty)
          ..._empty(context, ref, message)
        else if (data != null) ...[
          if (data.totals.debits.isNotEmpty)
            _TotalsSection(
              key: debitsKey,
              label: l10n.insightsSpent,
              amounts: data.totals.debits,
              sign: l10n.ledgerAmountDebit,
              color: colors.debit,
            ),
          if (data.totals.debits.isNotEmpty && data.totals.credits.isNotEmpty)
            const SizedBox(height: AppSpacing.s5),
          if (data.totals.credits.isNotEmpty)
            _TotalsSection(
              key: creditsKey,
              label: l10n.insightsReceived,
              amounts: data.totals.credits,
              sign: l10n.ledgerAmountCredit,
              color: colors.credit,
            ),
          for (final b in data.breakdowns) ...[
            const SizedBox(height: AppSpacing.s6),
            CategoryChart(
              breakdown: b,
              kind: kind,
              showCurrency:
                  data.breakdowns
                      .where((o) => o.direction == b.direction)
                      .length >
                  1,
              onTapCategory: (category) => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => AllTransactionsScreen(
                    categoryId: category.id,
                    range: data.range,
                    direction: b.direction,
                    currency: b.currency,
                    rangeLabel: l10n.insightsDrillDownLabel(
                      _subtitle(l10n, data),
                      switch (b.direction) {
                        TransactionDirection.debit => l10n.insightsSpent,
                        TransactionDirection.credit => l10n.insightsReceived,
                      },
                      b.currency,
                    ),
                    initialStatus: LedgerStatusFilter.counted,
                  ),
                ),
              ),
            ),
          ],
        ],
      ],
    );
  }

  /// The range's first and last local dates, with years when they differ.
  String _subtitle(AppLocalizations l10n, InsightsTotals data) {
    final format = data.crossesYear
        ? DateFormat.yMMMd(l10n.localeName)
        : DateFormat.MMMd(l10n.localeName);
    return l10n.insightsRange(
      format.format(data.dates.first),
      format.format(data.dates.last),
    );
  }

  List<Widget> _empty(BuildContext context, WidgetRef ref, TextStyle style) {
    final l10n = AppLocalizations.of(context);
    final captureOff =
        ref.watch(smsCaptureAvailableProvider).value is SmsCaptureOff;
    return [
      Text(l10n.insightsEmpty, key: emptyKey, style: style),
      const SizedBox(height: AppSpacing.s3),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: Wrap(
          spacing: AppSpacing.s3,
          runSpacing: AppSpacing.s2,
          children: [
            SecondaryButton(
              key: addKey,
              label: l10n.ledgerAdd,
              onPressed: () => showTransactionSheet(context),
            ),
            if (captureOff)
              SecondaryButton(
                key: turnOnKey,
                label: l10n.smsCaptureTurnOn,
                onPressed: () => unawaited(turnOnSmsCapture(context, ref)),
              ),
          ],
        ),
      ),
    ];
  }
}

/// One direction's totals: [label] over each amount in `money-hero`, signed
/// by [sign], in [color]. TalkBack reads it as one node: "[label]: amounts".
class _TotalsSection extends StatelessWidget {
  const _TotalsSection({
    super.key,
    required this.label,
    required this.amounts,
    required this.sign,
    required this.color,
  });

  final String label;
  final List<Money> amounts;
  final String Function(String amount) sign;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final formatted = [
      for (final m in amounts) formatMoney(m, l10n.localeName),
    ];
    return Semantics(
      container: true,
      excludeSemantics: true,
      label: l10n.insightsTotalsSemantics(label, formatted.join(', ')),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            label,
            style: AppTypography.meta.copyWith(color: colors.inkSecondary),
          ),
          const SizedBox(height: AppSpacing.s1),
          for (final amount in formatted)
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                sign(amount),
                style: AppTypography.moneyHero.copyWith(color: color),
              ),
            ),
        ],
      ),
    );
  }
}
