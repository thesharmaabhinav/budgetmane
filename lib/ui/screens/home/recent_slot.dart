import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../domain/ledger/model/category.dart';
import '../../../domain/ledger/model/transaction_origin.dart';
import '../../../domain/parsing/model/sms_capture_state.dart';
import '../../../l10n/app_localizations.dart';
import '../../../state/budget/needs_rate_provider.dart';
import '../../../state/categories/categories_provider.dart';
import '../../../state/settings/settings_provider.dart';
import '../../../state/sms/sms_capture_available_provider.dart';
import '../../../state/transactions/transactions_provider.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_tokens.dart';
import '../../theme/app_typography.dart';
import '../../widgets/buttons/secondary_button.dart';
import '../../widgets/sms_capture_card.dart';
import '../../widgets/swipe_reveal.dart';
import '../../widgets/transaction_row.dart';
import '../all_transactions/all_transactions_screen.dart';
import '../transaction_sheet/deleted_snackbar.dart';
import '../transaction_sheet/transaction_sheet.dart';

/// Home's `recent` slot: a "RECENT" label over the latest transactions, or
/// the empty-ledger message with an Add transaction button that opens the
/// transaction sheet (and "Turn on SMS capture" beside it while capture is
/// off). While the ledger has rows, "See all" beside the
/// label pushes [AllTransactionsScreen] onto the Home tab's navigator.
///
/// Tapping a row opens it in the transaction sheet. Swiping a manual row
/// reveals Delete, which deletes it with Undo. The first time rows show, a
/// one-time hint teaches the swipe: the first row slides partly open and
/// back, and `ledgerSwipeHint` stays under the label for this mount.
class RecentSlot extends ConsumerStatefulWidget {
  const RecentSlot({super.key});

  /// Keys, for tests.
  static const Key emptyKey = ValueKey('recentEmpty');
  static const Key addKey = ValueKey('recentAdd');
  static const Key turnOnKey = ValueKey('recentTurnOnSms');
  static const Key hintKey = ValueKey('recentSwipeHint');
  static const Key seeAllKey = ValueKey('recentSeeAll');
  static Key rowKey(String id) => ValueKey('recentRow$id');
  static Key swipeKey(String id) => ValueKey('recentSwipe$id');
  static Key deleteKey(String id) => ValueKey('recentDelete$id');

  @override
  ConsumerState<RecentSlot> createState() => _RecentSlotState();
}

class _RecentSlotState extends ConsumerState<RecentSlot> {
  /// Whether this mount shows the swipe hint.
  bool _hint = false;

  /// The row that slides as the hint: the first manual row when it started.
  String? _peekId;

  /// Ids whose delete is in flight; taps on them are ignored.
  final Set<String> _deleting = {};

  /// Turns the hint on for this mount and records it as seen. A failed save
  /// only means the hint shows again next time.
  void _startHint(String firstId) {
    _hint = true;
    _peekId = firstId;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(
        ref
            .read(settingsProvider.notifier)
            .markSwipeHintSeen()
            .catchError((Object _) {}),
      );
    });
  }

  Future<void> _edit(TransactionListItem item) async {
    if (_deleting.contains(item.transaction.id)) return;
    final outcome = await showTransactionSheet(context, editing: item);
    if (outcome is TransactionDeleted && mounted) {
      showDeletedSnackbar(context, ref, outcome.transaction);
    }
  }

  Future<void> _delete(TransactionListItem item) async {
    final id = item.transaction.id;
    if (!_deleting.add(id)) return;
    final failed = AppLocalizations.of(context).ledgerDeleteFailed;
    try {
      final deleted = await ref.read(transactionsProvider.notifier).delete(id);
      if (mounted) showDeletedSnackbar(context, ref, deleted);
    } on Exception {
      if (mounted) showLedgerFailureSnackbar(context, failed);
    } finally {
      _deleting.remove(id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final recent = ref.watch(recentTransactionsProvider);
    final categories = {
      for (final Category c in ref.watch(categoriesProvider).value ?? const [])
        c.id: c,
    };
    final items = recent.value;
    final captureOff =
        ref.watch(smsCaptureAvailableProvider).value is SmsCaptureOff;
    final hintSeen = ref.watch(settingsProvider.select((s) => s.swipeHintSeen));
    final firstManual = items
        ?.where((i) => i.transaction.origin == TransactionOrigin.manual)
        .firstOrNull;
    if (!_hint && !hintSeen && firstManual != null) {
      _startHint(firstManual.transaction.id);
    }

    Widget row(TransactionListItem item, {required bool peek}) {
      final t = item.transaction;
      final manual = t.origin == TransactionOrigin.manual;
      final tile = TransactionTile(
        key: RecentSlot.rowKey(t.id),
        transaction: t,
        localDate: item.localOccurredAt,
        category: categories[t.categoryId],
        onTap: () => _edit(item),
        onDelete: manual ? () => _delete(item) : null,
        needsRateCurrency: ref.watch(needsRateCurrencyProvider(t)),
      );
      if (!manual) return tile;
      return SwipeReveal(
        key: RecentSlot.swipeKey(t.id),
        actions: [
          SwipeRevealAction(
            key: RecentSlot.deleteKey(t.id),
            label: l10n.ledgerDelete,
            icon: PhosphorIconsRegular.trash,
            onTap: () => _delete(item),
            background: colors.hpDebt,
            foreground: colors.onEmber,
          ),
        ],
        peekOnMount: peek,
        child: tile,
      );
    }

    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.s6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Semantics(
                  container: true,
                  header: true,
                  child: Text(
                    l10n.ledgerRecent.toUpperCase(),
                    style: AppTypography.labelCaps.copyWith(
                      color: colors.inkSecondary,
                    ),
                  ),
                ),
              ),
              if (items != null && items.isNotEmpty)
                TextButton(
                  key: RecentSlot.seeAllKey,
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const AllTransactionsScreen(),
                    ),
                  ),
                  style: TextButton.styleFrom(
                    minimumSize: const Size.square(AppSpacing.touchMin),
                    foregroundColor: colors.inkPrimary,
                    textStyle: AppTypography.body.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  child: Text(l10n.ledgerSeeAll),
                ),
            ],
          ),
          if (_hint) ...[
            const SizedBox(height: AppSpacing.s1),
            Text(
              l10n.ledgerSwipeHint,
              key: RecentSlot.hintKey,
              style: AppTypography.meta.copyWith(color: colors.inkSecondary),
            ),
          ],
          const SizedBox(height: AppSpacing.s2),
          if (items != null && items.isEmpty) ...[
            Text(
              l10n.ledgerRecentEmpty,
              key: RecentSlot.emptyKey,
              style: AppTypography.body.copyWith(color: colors.inkSecondary),
            ),
            const SizedBox(height: AppSpacing.s3),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Wrap(
                spacing: AppSpacing.s3,
                runSpacing: AppSpacing.s2,
                children: [
                  SecondaryButton(
                    key: RecentSlot.addKey,
                    label: l10n.ledgerAdd,
                    onPressed: () => showTransactionSheet(context),
                  ),
                  if (captureOff)
                    SecondaryButton(
                      key: RecentSlot.turnOnKey,
                      label: l10n.smsCaptureTurnOn,
                      onPressed: () =>
                          unawaited(turnOnSmsCapture(context, ref)),
                    ),
                ],
              ),
            ),
          ] else if (items != null)
            for (final item in items)
              row(item, peek: item.transaction.id == _peekId),
        ],
      ),
    );
  }
}
