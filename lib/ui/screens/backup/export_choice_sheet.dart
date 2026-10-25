import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../domain/backup/model/backup_target.dart';
import '../../../l10n/app_localizations.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/sheets/app_sheet.dart';
import '../settings/settings_sheet_parts.dart';

/// Asks where the backup goes; completes with the tapped target, or `null`
/// when dismissed.
Future<BackupTarget?> showExportChoiceSheet(BuildContext context) =>
    showAppSheet<BackupTarget>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const ExportChoiceSheet(),
    );

/// The Share and Save to device choices.
class ExportChoiceSheet extends StatelessWidget {
  const ExportChoiceSheet({super.key});

  /// Option keys, for tests.
  static const Key shareKey = ValueKey('backupShareOption');
  static const Key saveKey = ValueKey('backupSaveOption');

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    void pick(BackupTarget target) => Navigator.of(context).pop(target);
    return SingleChildScrollView(
      padding: settingsSheetPadding(context),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SettingsSheetTitle(l10n.backupExportChoiceTitle),
          const SizedBox(height: AppSpacing.s4),
          SettingsOptionRow(
            key: shareKey,
            icon: PhosphorIconsRegular.shareNetwork,
            label: l10n.backupShare,
            selected: false,
            onTap: () => pick(BackupTarget.share),
          ),
          SettingsOptionRow(
            key: saveKey,
            icon: PhosphorIconsRegular.downloadSimple,
            label: l10n.backupSave,
            selected: false,
            onTap: () => pick(BackupTarget.save),
          ),
        ],
      ),
    );
  }
}
