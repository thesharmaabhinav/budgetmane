import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/app_localizations.dart';
import '../../../state/backup/backup_export_provider.dart';
import 'export_choice_sheet.dart';

/// The export flow shared by the Backup screen's Export row and Home's
/// backup reminder: asks Share or Save, exports, then shows the file name
/// or a failure in a floating snackbar with [snackBarMargin].
///
/// Completes with the export's result, or null when an export was already
/// running (the tap is ignored) or the choice sheet was dismissed.
/// Everything taken from [context] and [ref] is read before the export
/// starts, so the caller may be unmounted when it ends (Home's reminder is,
/// once the backup is recorded).
Future<BackupExportResult?> runExportFlow(
  BuildContext context,
  WidgetRef ref, {
  required EdgeInsetsGeometry snackBarMargin,
}) async {
  if (ref.read(backupExportProvider)) return null;
  final l10n = AppLocalizations.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final notifier = ref.read(backupExportProvider.notifier);
  final target = await showExportChoiceSheet(context);
  if (target == null) return null;
  final result = await notifier.export(target);
  final message = switch (result) {
    ExportDone(:final fileName) => l10n.backupExported(fileName),
    ExportFailed() => l10n.backupExportFailed,
    ExportCancelled() || ExportBusy() => null,
  };
  if (message != null) {
    messenger.showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        margin: snackBarMargin,
      ),
    );
  }
  return result;
}
