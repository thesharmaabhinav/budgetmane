import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/ledger/model/transaction.dart';
import '../../../l10n/app_localizations.dart';
import '../../../state/transactions/transactions_provider.dart';
import '../../theme/app_tokens.dart';

/// How long the "Deleted." snackbar offers Undo.
const Duration kUndoSnackBarDuration = Duration(seconds: 8);

/// The floating margin of the ledger snackbars: screen margins on the sides
/// and, below, the FAB clearance plus the gesture inset, so they float above
/// both the nav pill and Home's add button.
EdgeInsets ledgerSnackBarMargin(BuildContext context) => EdgeInsets.fromLTRB(
  AppSpacing.marginMobile,
  0,
  AppSpacing.marginMobile,
  AppSpacing.fabClearance + MediaQuery.viewPaddingOf(context).bottom,
);

/// How long the "Ignored. It won't come back." snackbar shows.
const Duration kImportDeletedSnackBarDuration = Duration(seconds: 4);

/// Shows "Deleted." with Undo for [transaction] for
/// [kUndoSnackBarDuration], or until dismissed while TalkBack is on. Undo
/// puts it back unchanged; a failed Undo shows `ledgerUndoFailed`.
///
/// When [transaction] has a `sourceHash` it was an import, kept as ignored
/// (the AD-9 tombstone): the snackbar reads "Ignored. It won't come back."
/// for [kImportDeletedSnackBarDuration], with no Undo.
///
/// Each delete queues its own snackbar through the [ScaffoldMessenger], so
/// every Undo restores its own row. Everything the Undo needs is read now,
/// so it still works after [context] is gone.
void showDeletedSnackbar(
  BuildContext context,
  WidgetRef ref,
  Transaction transaction,
) {
  final l10n = AppLocalizations.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final notifier = ref.read(transactionsProvider.notifier);
  final margin = ledgerSnackBarMargin(context);
  if (transaction.sourceHash != null) {
    messenger.showSnackBar(
      SnackBar(
        content: Text(l10n.smsDeletedImported),
        duration: kImportDeletedSnackBarDuration,
        persist: MediaQuery.accessibleNavigationOf(context),
        behavior: SnackBarBehavior.floating,
        margin: margin,
      ),
    );
    return;
  }
  messenger.showSnackBar(
    SnackBar(
      content: Text(l10n.ledgerDeleted),
      duration: kUndoSnackBarDuration,
      persist: MediaQuery.accessibleNavigationOf(context),
      behavior: SnackBarBehavior.floating,
      margin: margin,
      action: SnackBarAction(
        label: l10n.ledgerUndo,
        onPressed: () async {
          try {
            await notifier.restore(transaction);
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

/// Shows [message] in a floating snackbar, for a failure outside a sheet.
void showLedgerFailureSnackbar(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(message),
      behavior: SnackBarBehavior.floating,
      margin: ledgerSnackBarMargin(context),
    ),
  );
}
