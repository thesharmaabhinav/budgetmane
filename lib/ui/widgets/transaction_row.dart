import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:intl/intl.dart';

import '../../domain/ledger/model/category.dart';
import '../../domain/ledger/model/transaction.dart';
import '../../domain/ledger/model/transaction_direction.dart';
import '../../domain/money/model/money.dart';
import '../../l10n/app_localizations.dart';
import '../theme/app_colors.dart';
import '../theme/app_tokens.dart';
import '../theme/app_typography.dart';
import '../theme/category_palette.dart';

/// [money] unsigned, through `NumberFormat.currency(name: currency)` with the
/// currency's symbol. Whole amounts drop the fraction ("₹450"); others show
/// every minor digit ("$10.50").
String formatMoney(Money money, String locale) {
  final whole = money.amountMinor % math.pow(10, money.exponent).toInt() == 0;
  final format = NumberFormat.currency(
    locale: locale,
    name: money.currency,
    symbol: NumberFormat.simpleCurrency(
      locale: locale,
      name: money.currency,
    ).currencySymbol,
    decimalDigits: whole ? 0 : money.exponent,
  );
  final unit = math.pow(10, money.exponent).toInt();
  final magnitude = money.amountMinor.abs();
  // Display only: the stored value stays the exact minor-unit integer.
  return whole
      ? format.format(magnitude ~/ unit)
      : format.format(magnitude / unit);
}

/// One ledger row: a category dot, the merchant in `headline`, the local
/// date in `meta`, and the signed amount right-aligned in `moneyRow`
/// ("−₹450" in `debit`, "+₹2,000" in `credit`).
///
/// TalkBack reads it as one sentence, "spent ₹450 at Swiggy". With
/// [onTap] the row is a button; with [onDelete] it also offers a "Delete"
/// custom action. With [needsRateCurrency] a "Needs rate" `review-chip` shows
/// under the meta line and TalkBack adds the needs-rate note.
class TransactionTile extends StatelessWidget {
  const TransactionTile({
    super.key,
    required this.transaction,
    required this.localDate,
    required this.category,
    this.onTap,
    this.onDelete,
    this.needsRateCurrency,
  });

  /// Diameter of the category dot.
  static const double dotSize = 12;

  /// Key of the "Needs rate" chip, for tests.
  static const Key needsRateKey = ValueKey('transactionNeedsRate');

  /// Above this share of the row's width, the amount moves under the
  /// merchant.
  static const double stackThreshold = 0.45;

  final Transaction transaction;

  /// `occurredAt` as a local wall-clock time; only its fields are read.
  final DateTime localDate;

  /// The row's category, archived or not; null when it is unknown, which
  /// draws the fallback color.
  final Category? category;

  /// Opens the row, for editing.
  final VoidCallback? onTap;

  /// Deletes the row; offered to TalkBack as a custom action.
  final VoidCallback? onDelete;

  /// The currency of the active budget this row needs a rate to count
  /// toward, or null when it needs none.
  final String? needsRateCurrency;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final brightness = Theme.of(context).brightness;
    final t = transaction;
    final amount = formatMoney(t.amount, l10n.localeName);
    final date = DateFormat.yMMMd(l10n.localeName).format(localDate);
    final debit = t.direction == TransactionDirection.debit;
    final rateCurrency = needsRateCurrency;
    final dot = CategoryPalette.resolve(
      category?.colorToken ?? CategoryPalette.fallbackToken,
    ).resolve(brightness);

    final signed = debit
        ? l10n.ledgerAmountDebit(amount)
        : l10n.ledgerAmountCredit(amount);
    final amountStyle = AppTypography.moneyRow.copyWith(
      color: debit ? colors.debit : colors.credit,
    );
    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          t.merchant,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: AppTypography.headline.copyWith(color: colors.inkPrimary),
        ),
        const SizedBox(height: AppSpacing.s1 / 2),
        Text(
          switch (category) {
            final c? => l10n.ledgerRowMeta(date, c.name),
            null => date,
          },
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: AppTypography.meta.copyWith(color: colors.inkSecondary),
        ),
        if (rateCurrency != null) ...[
          const SizedBox(height: AppSpacing.s1),
          DecoratedBox(
            key: needsRateKey,
            decoration: BoxDecoration(
              color: colors.reviewSoft,
              borderRadius: BorderRadius.circular(AppRadius.full),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.s2,
                vertical: AppSpacing.s1 / 2,
              ),
              child: Text(
                l10n.budgetNeedsRate,
                style: AppTypography.meta.copyWith(color: colors.review),
              ),
            ),
          ),
        ],
      ],
    );

    final rowSentence = l10n.ledgerRowSemantics(
      t.direction.name,
      amount,
      t.merchant,
    );
    final semanticsLabel = rateCurrency == null
        ? rowSentence
        : l10n.budgetSemanticsWithNote(
            rowSentence,
            l10n.budgetNeedsRateHint(rateCurrency),
          );

    final onTap = this.onTap;
    final onDelete = this.onDelete;
    final row = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: AppSpacing.touchMin),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.s2),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final measured = TextPainter(
              text: TextSpan(text: signed, style: amountStyle),
              textScaler: MediaQuery.textScalerOf(context),
              textDirection: Directionality.of(context),
              maxLines: 1,
            )..layout();
            // A long amount at a large text scale moves under the
            // merchant instead of squeezing it.
            final stacked =
                measured.width > constraints.maxWidth * stackThreshold;
            measured.dispose();
            final amountText = Text(
              signed,
              textAlign: TextAlign.end,
              style: amountStyle,
            );
            return Row(
              crossAxisAlignment: stacked
                  ? CrossAxisAlignment.start
                  : CrossAxisAlignment.center,
              children: [
                Padding(
                  padding: EdgeInsets.only(top: stacked ? AppSpacing.s1 : 0),
                  child: SizedBox.square(
                    dimension: dotSize,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: dot,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.s3),
                Expanded(
                  child: stacked
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            details,
                            const SizedBox(height: AppSpacing.s1),
                            amountText,
                          ],
                        )
                      : details,
                ),
                if (!stacked) ...[
                  const SizedBox(width: AppSpacing.s3),
                  amountText,
                ],
              ],
            );
          },
        ),
      ),
    );

    return Semantics(
      container: true,
      button: onTap != null,
      label: semanticsLabel,
      excludeSemantics: true,
      onTap: onTap,
      customSemanticsActions: onDelete == null
          ? null
          : {CustomSemanticsAction(label: l10n.ledgerDelete): onDelete},
      child: onTap == null
          ? row
          : InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(AppRadius.sm),
              child: row,
            ),
    );
  }
}
