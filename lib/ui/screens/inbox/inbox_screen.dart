import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/ledger/model/category.dart';
import '../../../l10n/app_localizations.dart';
import '../../../state/categories/categories_provider.dart';
import '../../../state/sms/inbox_provider.dart';
import '../../../state/sms/paste_sms_command.dart';
import '../../../state/transactions/transactions_provider.dart';
import '../../shell/shell_insets.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_tokens.dart';
import '../../theme/app_typography.dart';
import '../../widgets/buttons/secondary_button.dart';
import '../../widgets/transaction_row.dart';
import '../paste_sms_sheet/paste_sms_sheet.dart';
import '../transaction_sheet/deleted_snackbar.dart';
import '../transaction_sheet/transaction_sheet.dart';

/// The Inbox tab: a title row with "Paste SMS", then the `review` rows,
/// newest first. Tapping a row opens it in the transaction sheet, so its
/// date can be changed. With no rows it reads "All clear." and keeps Paste
/// SMS.
///
/// A transparent [Scaffold] hosts the "Added to your Inbox." snackbar.
class InboxScreen extends ConsumerWidget {
  const InboxScreen({super.key});

  /// Keys, for tests.
  static const Key pasteKey = ValueKey('inboxPaste');
  static const Key emptyKey = ValueKey('inboxEmpty');
  static const Key errorKey = ValueKey('inboxError');
  static Key rowKey(String id) => ValueKey('inboxRow$id');

  /// Opens [item] in the transaction sheet; a delete there offers Undo.
  Future<void> _edit(
    BuildContext context,
    WidgetRef ref,
    TransactionListItem item,
  ) async {
    final outcome = await showTransactionSheet(context, editing: item);
    if (outcome is TransactionDeleted && context.mounted) {
      showDeletedSnackbar(context, ref, outcome.transaction);
    }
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
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final inbox = ref.watch(inboxProvider);
    final categories = {
      for (final Category c in ref.watch(categoriesProvider).value ?? const [])
        c.id: c,
    };
    final items = inbox.value;
    final message = AppTypography.body.copyWith(color: colors.inkSecondary);

    return Scaffold(
      backgroundColor: Colors.transparent,
      resizeToAvoidBottomInset: false,
      body: Builder(
        // Below the Scaffold, so the snackbar shows on it.
        builder: (context) => ListView(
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
                  key: pasteKey,
                  label: l10n.smsPaste,
                  onPressed: () => _paste(context),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.s5),
            if (inbox.hasError)
              Text(l10n.smsInboxLoadFailed, key: errorKey, style: message)
            else if (items != null && items.isEmpty)
              Semantics(
                liveRegion: true,
                child: Text(l10n.smsInboxEmpty, key: emptyKey, style: message),
              )
            else if (items != null)
              for (final TransactionListItem item in items)
                TransactionTile(
                  key: rowKey(item.transaction.id),
                  transaction: item.transaction,
                  localDate: item.localOccurredAt,
                  category: categories[item.transaction.categoryId],
                  onTap: () => _edit(context, ref, item),
                ),
          ],
        ),
      ),
    );
  }
}
