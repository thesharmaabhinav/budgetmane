import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../domain/ledger/model/category.dart';
import '../../../domain/ledger/model/transaction.dart';
import '../../../l10n/app_localizations.dart';
import '../../../state/categories/categories_provider.dart';
import '../../../state/commands/recategorize_command.dart';
import '../../../state/sms/inbox_provider.dart';
import '../../../state/sms/paste_sms_command.dart';
import '../../../state/sms/sms_import_notifier.dart';
import '../../../state/transactions/transactions_provider.dart';
import '../../shell/shell_insets.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_tokens.dart';
import '../../theme/app_typography.dart';
import '../../widgets/buttons/secondary_button.dart';
import '../../widgets/review_card.dart';
import '../../widgets/sms_capture_card.dart';
import '../../widgets/sms_import_progress.dart';
import '../../widgets/swipe_reveal.dart';
import '../paste_sms_sheet/paste_sms_sheet.dart';
import '../transaction_sheet/deleted_snackbar.dart';
import '../transaction_sheet/transaction_sheet.dart';
import 'category_picker_sheet.dart';

/// The Inbox tab: a title row with "Paste SMS", then each `review` row as a
/// [ReviewCard], newest first. With no rows it reads "All clear." and keeps
/// Paste SMS. While SMS capture is off or unavailable, the SMS capture card
/// sits above the list.
///
/// Approve counts the row (with a light haptic) and Ignore sets it aside
/// with an 8 s Undo; either way the card leaves through the stream. Edit
/// opens the transaction sheet, where Save approves. The category chip opens
/// the category picker; a pick keeps the card in review. Swiping a card only
/// reveals Approve and Ignore. Taps on a row are ignored while its write is
/// in flight.
///
/// Pulling the list down imports captured SMS (a user-initiated drain); the
/// SMS import progress bar sits at the top, below the status bar.
///
/// A transparent [Scaffold] hosts the snackbars.
class InboxScreen extends ConsumerStatefulWidget {
  const InboxScreen({super.key});

  /// Keys, for tests.
  static const Key pasteKey = ValueKey('inboxPaste');
  static const Key emptyKey = ValueKey('inboxEmpty');
  static const Key errorKey = ValueKey('inboxError');
  static Key rowKey(String id) => ValueKey('inboxRow$id');
  static Key swipeKey(String id) => ValueKey('inboxSwipe$id');
  static Key swipeApproveKey(String id) => ValueKey('inboxSwipeApprove$id');
  static Key swipeIgnoreKey(String id) => ValueKey('inboxSwipeIgnore$id');

  @override
  ConsumerState<InboxScreen> createState() => _InboxScreenState();
}

class _InboxScreenState extends ConsumerState<InboxScreen> {
  /// Ids whose approve or ignore is in flight; taps on them are ignored.
  final Set<String> _busy = {};

  TransactionsNotifier get _notifier => ref.read(transactionsProvider.notifier);

  /// Opens [item] in the transaction sheet, where Save approves it; a
  /// delete there shows its snackbar.
  Future<void> _edit(BuildContext context, TransactionListItem item) async {
    if (_busy.contains(item.transaction.id)) return;
    final outcome = await showTransactionSheet(context, editing: item);
    if (outcome is TransactionDeleted && context.mounted) {
      showDeletedSnackbar(context, ref, outcome.transaction);
    }
  }

  Future<void> _approve(BuildContext context, String id) async {
    if (!_busy.add(id)) return;
    final failed = AppLocalizations.of(context).smsReviewApproveFailed;
    var approved = false;
    try {
      await _notifier.approve(id);
      approved = true;
    } on Exception {
      if (context.mounted) showLedgerFailureSnackbar(context, failed);
    } finally {
      _busy.remove(id);
    }
    // Outside the try: a haptic failure must not read as a failed approve.
    if (approved) {
      unawaited(HapticFeedback.lightImpact().catchError((Object _) {}));
    }
  }

  /// Opens the category picker for [t]; a pick other than its category
  /// changes it and leaves it in review (the merchant is remembered, and
  /// its other waiting cards move too). A failure shows
  /// `smsReviewCategoryFailed` and changes nothing.
  Future<void> _pickCategory(BuildContext context, Transaction t) async {
    if (_busy.contains(t.id)) return;
    final failed = AppLocalizations.of(context).smsReviewCategoryFailed;
    final picked = await showCategoryPickerSheet(
      context,
      currentId: t.categoryId,
    );
    if (picked == null || picked == t.categoryId || !context.mounted) return;
    if (!_busy.add(t.id)) return;
    try {
      await ref.read(recategorizeCommandProvider).pick(t.id, picked);
    } on Exception {
      if (context.mounted) showLedgerFailureSnackbar(context, failed);
    } finally {
      _busy.remove(t.id);
    }
  }

  Future<void> _ignore(BuildContext context, String id) async {
    if (!_busy.add(id)) return;
    final failed = AppLocalizations.of(context).smsReviewIgnoreFailed;
    try {
      final before = await _notifier.ignore(id);
      if (context.mounted) _showIgnoredSnackbar(context, before);
    } on Exception {
      if (context.mounted) showLedgerFailureSnackbar(context, failed);
    } finally {
      _busy.remove(id);
    }
  }

  /// "Ignored." with Undo for [kUndoSnackBarDuration], or until dismissed
  /// while TalkBack is on. Undo puts back [before]'s status; a failed Undo
  /// shows `ledgerUndoFailed`. Everything the Undo needs is read now.
  void _showIgnoredSnackbar(BuildContext context, Transaction before) {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final notifier = _notifier;
    final margin = ledgerSnackBarMargin(context);
    messenger.showSnackBar(
      SnackBar(
        content: Text(l10n.smsReviewIgnored),
        duration: kUndoSnackBarDuration,
        persist: MediaQuery.accessibleNavigationOf(context),
        behavior: SnackBarBehavior.floating,
        margin: margin,
        action: SnackBarAction(
          label: l10n.ledgerUndo,
          onPressed: () async {
            try {
              await notifier.restoreStatus(before);
            } on Exception {
              messenger.showSnackBar(
                SnackBar(
                  content: Text(l10n.ledgerUndoFailed),
                  behavior: SnackBarBehavior.floating,
                  margin: margin,
                ),
              );
            }
          },
        ),
      ),
    );
  }

  Future<void> _paste(BuildContext context) async {
    final added = AppLocalizations.of(context).smsPasteAdded;
    final outcome = await showPasteSmsSheet(context);
    if (outcome != PasteOutcome.added || !context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(added),
        behavior: SnackBarBehavior.floating,
        margin: ledgerSnackBarMargin(context),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final inbox = ref.watch(inboxProvider);
    final categories = {
      for (final Category c in ref.watch(categoriesProvider).value ?? const [])
        c.id: c,
    };
    final items = inbox.value;
    final message = AppTypography.body.copyWith(color: colors.inkSecondary);

    Widget card(BuildContext context, ReviewItem review) {
      final item = review.item;
      final t = item.transaction;
      return Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.s3),
        child: SwipeReveal(
          key: InboxScreen.swipeKey(t.id),
          actions: [
            SwipeRevealAction(
              key: InboxScreen.swipeApproveKey(t.id),
              label: l10n.smsReviewApprove,
              icon: PhosphorIconsRegular.check,
              onTap: () => _approve(context, t.id),
              background: colors.ember,
              foreground: colors.onEmber,
            ),
            SwipeRevealAction(
              key: InboxScreen.swipeIgnoreKey(t.id),
              label: l10n.smsReviewIgnore,
              icon: PhosphorIconsRegular.eyeSlash,
              onTap: () => _ignore(context, t.id),
              background: colors.surfaceRaised2,
              foreground: colors.inkPrimary,
            ),
          ],
          child: ReviewCard(
            key: InboxScreen.rowKey(t.id),
            transaction: t,
            localDate: item.localOccurredAt,
            category: categories[t.categoryId],
            confidence: review.confidence,
            onApprove: () => _approve(context, t.id),
            onEdit: () => _edit(context, item),
            onIgnore: () => _ignore(context, t.id),
            onCategoryTap: () => _pickCategory(context, t),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: Colors.transparent,
      resizeToAvoidBottomInset: false,
      body: Builder(
        // Below the Scaffold, so the snackbars show on it.
        builder: (context) {
          final top = MediaQuery.paddingOf(context).top;
          return Stack(
            children: [
              Positioned.fill(
                child: RefreshIndicator(
                  edgeOffset: top,
                  color: colors.ember,
                  backgroundColor: colors.surfaceRaised,
                  onRefresh: () => ref
                      .read(smsImportNotifierProvider.notifier)
                      .drain(userInitiated: true),
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: ShellInsets.scroll(context),
                    children: [
                      const SizedBox(height: AppSpacing.s4),
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: AppSpacing.s3,
                        runSpacing: AppSpacing.s2,
                        children: [
                          Semantics(
                            header: true,
                            child: Text(
                              l10n.smsInboxTitle,
                              style: AppTypography.title.copyWith(
                                color: colors.inkPrimary,
                              ),
                            ),
                          ),
                          SecondaryButton(
                            key: InboxScreen.pasteKey,
                            label: l10n.smsPaste,
                            onPressed: () => _paste(context),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.s5),
                      const SmsCaptureCard(
                        padding: EdgeInsets.only(bottom: AppSpacing.s4),
                      ),
                      if (inbox.hasError)
                        Text(
                          l10n.smsInboxLoadFailed,
                          key: InboxScreen.errorKey,
                          style: message,
                        )
                      else if (items != null && items.isEmpty)
                        Semantics(
                          liveRegion: true,
                          child: Text(
                            l10n.smsInboxEmpty,
                            key: InboxScreen.emptyKey,
                            style: message,
                          ),
                        )
                      else if (items != null)
                        for (final review in items) card(context, review),
                    ],
                  ),
                ),
              ),
              Positioned(
                top: top,
                left: 0,
                right: 0,
                child: const SmsImportProgress(),
              ),
            ],
          );
        },
      ),
    );
  }
}
