import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../l10n/app_localizations.dart';
import '../../shell/registrations.dart';
import '../../shell/shell_entries.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/rows/pref_row.dart';
import 'backup_screen.dart';

/// The You section id of the Backup link.
const String kBackupSectionId = 'backup';

/// Adds the "Backup" link to the You tab; it pushes [BackupScreen] onto the
/// tab's navigator.
void registerBackup(AppRegistrations r) => r.addYouSection(
  YouOrder.backup,
  YouSection(
    id: kBackupSectionId,
    // The Settings group above leaves no gap below itself.
    builder: (context) => Padding(
      padding: const EdgeInsets.only(top: AppSpacing.s4),
      child: PrefGroup(
        children: [
          PrefRow(
            icon: PhosphorIconsRegular.archive,
            label: AppLocalizations.of(context).backupYouLink,
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const BackupScreen()),
            ),
          ),
        ],
      ),
    ),
  ),
);
