import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../domain/ledger/model/category.dart';
import '../../domain/ledger/model/transaction.dart';
import '../../domain/ledger/model/transaction_direction.dart';
import '../../domain/parsing/model/confidence_hint.dart';
import '../../l10n/app_localizations.dart';
import '../theme/app_colors.dart';
import '../theme/app_tokens.dart';
import '../theme/app_typography.dart';
import '../theme/category_icons.dart';
import '../theme/category_palette.dart';
import 'buttons/primary_button.dart';
import 'buttons/secondary_button.dart';
import 'raw_sms_block.dart';
import 'transaction_row.dart' show formatMoney;

/// One Inbox row waiting for review, on `surface-raised`: a "Needs review"
/// `review-chip`, the merchant and signed amount, the date, a tappable
/// category chip, the [confidence] hint, the raw SMS in a monospace block,
/// then Approve (primary) with Edit and Ignore (secondary), each at least
/// 48dp.
///
/// TalkBack reads the summary (chip, merchant, amount and date) as one node
/// labelled with the chip and the row sentence, like `TransactionTile`:
/// "Needs review, spent ₹450 at Swiggy". The category chip, the hint, the
/// SMS and each button stay their own nodes; the category chip is a button
/// labelled with the category name. A callback may be null to disable its
/// button.
class ReviewCard extends StatelessWidget {
  const ReviewCard({
    super.key,
    required this.transaction,
    required this.localDate,
    required this.category,
    required this.confidence,
    required this.onApprove,
    required this.onEdit,
    required this.onIgnore,
    this.onCategoryTap,
  });

  /// Keys, for tests.
  static const Key chipKey = ValueKey('reviewChip');
  static const Key confidenceKey = ValueKey('reviewConfidence');
  static Key summaryKey(String id) => ValueKey('reviewSummary$id');
  static Key categoryKey(String id) => ValueKey('reviewCategory$id');
  static Key approveKey(String id) => ValueKey('reviewApprove$id');
  static Key editKey(String id) => ValueKey('reviewEdit$id');
  static Key ignoreKey(String id) => ValueKey('reviewIgnore$id');

  final Transaction transaction;

  /// `occurredAt` as a local wall-clock time; only its fields are read.
  final DateTime localDate;

  /// The row's category, or null when it is unknown.
  final Category? category;

  final ConfidenceHint confidence;
  final VoidCallback? onApprove;
  final VoidCallback? onEdit;
  final VoidCallback? onIgnore;

  /// Opens the category picker; null disables the category chip.
  final VoidCallback? onCategoryTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final t = transaction;
    final debit = t.direction == TransactionDirection.debit;
    final amount = formatMoney(t.amount, l10n.localeName);
    final signed = debit
        ? l10n.ledgerAmountDebit(amount)
        : l10n.ledgerAmountCredit(amount);
    final date = DateFormat.yMMMd(l10n.localeName).format(localDate);
    final rawBody = t.rawBody;
    final high = confidence == ConfidenceHint.high;

    final summary = Semantics(
      key: summaryKey(t.id),
      container: true,
      label: l10n.smsReviewSemantics(
        l10n.ledgerRowSemantics(t.direction.name, amount, t.merchant),
      ),
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DecoratedBox(
            key: chipKey,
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
                l10n.smsReviewChip,
                style: AppTypography.meta.copyWith(
                  color: colors.review,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.s2),
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AppSpacing.s3,
              children: [
                Text(
                  t.merchant,
                  style: AppTypography.headline.copyWith(
                    color: colors.inkPrimary,
                  ),
                ),
                Text(
                  signed,
                  style: AppTypography.moneyRow.copyWith(
                    color: debit ? colors.debit : colors.credit,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.s1 / 2),
          Text(
            date,
            style: AppTypography.meta.copyWith(color: colors.inkSecondary),
          ),
        ],
      ),
    );
    final category = this.category;

    return Material(
      color: colors.surfaceRaised,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.s4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            summary,
            if (category != null) ...[
              const SizedBox(height: AppSpacing.s2),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: ReviewCategoryChip(
                  key: categoryKey(t.id),
                  category: category,
                  onTap: onCategoryTap,
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.s2),
            Row(
              key: confidenceKey,
              children: [
                Icon(
                  high
                      ? PhosphorIconsRegular.sealCheck
                      : PhosphorIconsRegular.warningCircle,
                  size: AppIconSize.small.value,
                  // The text is the signal; the color only adds emphasis.
                  color: high ? colors.inkSecondary : colors.review,
                ),
                const SizedBox(width: AppSpacing.s1),
                Expanded(
                  child: Text(
                    high
                        ? l10n.smsReviewConfidenceHigh
                        : l10n.smsReviewConfidenceLow,
                    style: AppTypography.meta.copyWith(
                      color: colors.inkSecondary,
                    ),
                  ),
                ),
              ],
            ),
            if (rawBody != null) ...[
              const SizedBox(height: AppSpacing.s3),
              RawSmsBlock(body: rawBody),
            ],
            const SizedBox(height: AppSpacing.s3),
            Wrap(
              spacing: AppSpacing.s2,
              runSpacing: AppSpacing.s2,
              children: [
                PrimaryButton(
                  key: approveKey(t.id),
                  label: l10n.smsReviewApprove,
                  onPressed: onApprove,
                ),
                SecondaryButton(
                  key: editKey(t.id),
                  label: l10n.smsReviewEdit,
                  onPressed: onEdit,
                ),
                SecondaryButton(
                  key: ignoreKey(t.id),
                  label: l10n.smsReviewIgnore,
                  onPressed: onIgnore,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// A review card's category: the category's icon in its color, its name and
/// a caret, in a stadium at least 48dp square. TalkBack reads it as a
/// button labelled with the category name, with a "Change category" hint.
/// A null [onTap] disables it.
class ReviewCategoryChip extends StatelessWidget {
  const ReviewCategoryChip({
    super.key,
    required this.category,
    required this.onTap,
  });

  final Category category;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final icon = CategoryIcons.resolve(category.iconKey);
    final tint = CategoryPalette.resolve(category.colorToken)
        .resolve(Theme.of(context).brightness);
    return Semantics(
      button: true,
      container: true,
      enabled: onTap != null,
      label: category.name,
      hint: l10n.smsReviewCategoryHint,
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: colors.surfaceRaised2,
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: AppSpacing.touchMin,
              minWidth: AppSpacing.touchMin,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.s3,
                vertical: AppSpacing.s2,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    icon.regular,
                    size: AppIconSize.small.value,
                    color: tint,
                  ),
                  const SizedBox(width: AppSpacing.s2),
                  Flexible(
                    child: Text(
                      category.name,
                      style: AppTypography.body.copyWith(
                        color: colors.inkPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.s1),
                  Icon(
                    PhosphorIconsRegular.caretDown,
                    size: AppIconSize.small.value,
                    color: colors.inkSecondary,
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
