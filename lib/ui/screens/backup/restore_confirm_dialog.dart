import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';
import '../../theme/app_tokens.dart';

/// Keys of the restore confirmation, for tests.
abstract final class RestoreConfirmDialog {
  static const Key dialogKey = ValueKey('restoreConfirmDialog');
  static const Key cancelKey = ValueKey('restoreConfirmCancel');
  static const Key confirmKey = ValueKey('restoreConfirmRestore');
}

/// The blocking replace-all confirmation shown before a restore changes
/// anything. Completes true only when the user taps Restore; Cancel and
/// back complete false. A tap outside does nothing.
Future<bool> showRestoreConfirmDialog(BuildContext context) async {
  final l10n = AppLocalizations.of(context);
  final confirmed = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (context) => AlertDialog(
      key: RestoreConfirmDialog.dialogKey,
      scrollable: true,
      title: Text(l10n.backupRestoreConfirmTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.backupRestoreConfirmBody),
          const SizedBox(height: AppSpacing.s3),
          Text(l10n.backupRestoreConfirmSms),
        ],
      ),
      actions: [
        TextButton(
          key: RestoreConfirmDialog.cancelKey,
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.backupRestoreCancel),
        ),
        TextButton(
          key: RestoreConfirmDialog.confirmKey,
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(l10n.backupRestoreConfirm),
        ),
      ],
    ),
  );
  return confirmed == true;
}
