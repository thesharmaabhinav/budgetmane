import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/ledger/model/period_totals.dart';
import '../../../domain/money/model/money.dart';
import '../../../l10n/app_localizations.dart';
import '../../../state/ledger/ledger_provider.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_tokens.dart';
import '../../theme/app_typography.dart';
import '../../widgets/transaction_row.dart';

/// Home's `totals` slot: a "THIS PERIOD" label over a Spent column of debit
/// totals and a Received column of credit totals, one line per currency
/// ("−₹750" in `debit`, "+₹2,000" in `credit`). A column with no amounts is
/// left out.
///
/// With rows but nothing counted this period it shows `ledgerTotalsEmpty`;
/// with an empty ledger it shows nothing, since the `recent` slot speaks.
/// TalkBack reads each column as one sentence, "Spent this period: ₹750,
/// $12.99".
class TotalsSlot extends ConsumerWidget {
  const TotalsSlot({super.key});

  /// Keys, for tests.
  static const Key emptyKey = ValueKey('totalsEmpty');
  static const Key errorKey = ValueKey('totalsError');
  static const Key debitsKey = ValueKey('totalsDebits');
  static const Key creditsKey = ValueKey('totalsCredits');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final totals = ref.watch(periodTotalsProvider);
    final Widget body;
    if (totals.hasError) {
      body = _message(TotalsSlot.errorKey, l10n.ledgerTotalsLoadFailed, colors);
    } else if (totals.value case final PeriodTotals t) {
      body = t.isEmpty
          ? _message(TotalsSlot.emptyKey, l10n.ledgerTotalsEmpty, colors)
          : _columns(context, t);
    } else {
      // Loading, or an empty ledger.
      return const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.s6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            container: true,
            header: true,
            child: Text(
              l10n.ledgerThisPeriod.toUpperCase(),
              style: AppTypography.labelCaps.copyWith(
                color: colors.inkSecondary,
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.s2),
          body,
        ],
      ),
    );
  }

  Widget _message(Key key, String text, AppColors colors) => Text(
    text,
    key: key,
    style: AppTypography.body.copyWith(color: colors.inkSecondary),
  );

  Widget _columns(BuildContext context, PeriodTotals totals) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (totals.debits.isNotEmpty)
          Expanded(
            child: _TotalsColumn(
              key: TotalsSlot.debitsKey,
              label: l10n.ledgerSpent,
              amounts: totals.debits,
              sign: l10n.ledgerAmountDebit,
              color: colors.debit,
            ),
          ),
        if (totals.debits.isNotEmpty && totals.credits.isNotEmpty)
          const SizedBox(width: AppSpacing.s4),
        if (totals.credits.isNotEmpty)
          Expanded(
            child: _TotalsColumn(
              key: TotalsSlot.creditsKey,
              label: l10n.ledgerReceived,
              amounts: totals.credits,
              sign: l10n.ledgerAmountCredit,
              color: colors.credit,
            ),
          ),
      ],
    );
  }
}

/// One column of totals: [label] over each amount, signed by [sign], in
/// [color]. TalkBack reads it as one node: "[label] this period: amounts".
class _TotalsColumn extends StatelessWidget {
  const _TotalsColumn({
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
      label: l10n.ledgerTotalsSemantics(label, formatted.join(', ')),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: AppTypography.meta.copyWith(color: colors.inkSecondary),
          ),
          const SizedBox(height: AppSpacing.s1),
          for (final amount in formatted)
            Text(
              sign(amount),
              style: AppTypography.moneyRow.copyWith(color: color),
            ),
        ],
      ),
    );
  }
}
