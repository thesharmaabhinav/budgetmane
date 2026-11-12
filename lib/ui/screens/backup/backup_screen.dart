// The layout follows GymMane's lib/screens/settings_screen.dart, GPLv3.
// See CREDITS.md.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../l10n/app_localizations.dart';
import '../../../state/backup/backup_nudge_provider.dart';
import '../../shell/registrations.dart';
import '../../shell/shell_insets.dart';
import '../../shell/shell_navigation.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_tokens.dart';
import '../../theme/app_typography.dart';
import '../../widgets/headers/back_header.dart';
import '../../widgets/rows/pref_row.dart';
import 'export_flow.dart';
import 'restore_flow.dart';

/// Backup, pushed from the You tab: the unencrypted notice, the date of the
/// last backup, then Export and Restore.
class BackupScreen extends ConsumerWidget {
  const BackupScreen({super.key});

  /// Keys, for tests.
  static const Key noticeKey = ValueKey('backupNotice');
  static const Key exportRowKey = ValueKey('backupExportRow');
  static const Key restoreRowKey = ValueKey('backupRestoreRow');
  static const Key lastBackupKey = ValueKey('backupLastBackup');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;

    /// Asks Share or Save, exports, then shows the file name or a failure.
    /// A tap while an export runs is ignored.
    Future<void> export() => runExportFlow(
      context,
      ref,
      snackBarMargin: EdgeInsets.fromLTRB(
        AppSpacing.marginMobile,
        0,
        AppSpacing.marginMobile,
        ShellInsets.scrollBottom(context),
      ),
    );

    final lastBackup = ref.watch(lastBackupDateProvider);
    final lastBackupText = lastBackup == null
        ? l10n.backupLastNever
        : l10n.backupLastAt(
            DateFormat.yMMMd(l10n.localeName).format(lastBackup),
          );

    /// Picks and validates a backup, confirms the replace-all, then shows
    /// the Restoring screen while it runs. Success lands on Home.
    Future<void> restore() async {
      final messenger = ScaffoldMessenger.of(context);
      final tabNavigator = Navigator.of(context);
      final shell = ShellNavigation.maybeOf(context);
      final margin = EdgeInsets.fromLTRB(
        AppSpacing.marginMobile,
        0,
        AppSpacing.marginMobile,
        ShellInsets.scrollBottom(context),
      );
      final end = await runRestoreFlow(
        context,
        ref,
        onRestored: () {
          if (tabNavigator.mounted) {
            tabNavigator.popUntil((route) => route.isFirst);
          }
          shell?.selectTab(TabId.home);
        },
      );
      final message = restoreFlowMessage(l10n, end);
      if (message == null) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text(message),
          behavior: SnackBarBehavior.floating,
          margin: margin,
        ),
      );
    }

    return Scaffold(
      backgroundColor: colors.pageBg,
      body: ListView(
        padding: ShellInsets.scroll(context),
        children: [
          BackHeader(title: l10n.backupTitle),
          const SizedBox(height: AppSpacing.s4),
          _Notice(key: noticeKey, text: l10n.backupNotice),
          const SizedBox(height: AppSpacing.s3),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s4),
            child: Text(
              lastBackupText,
              key: lastBackupKey,
              style: AppTypography.meta.copyWith(color: colors.inkSecondary),
            ),
          ),
          const SizedBox(height: AppSpacing.s4),
          PrefGroup(
            children: [
              PrefRow(
                key: exportRowKey,
                icon: PhosphorIconsRegular.export,
                label: l10n.backupExport,
                onTap: export,
              ),
              PrefRow(
                key: restoreRowKey,
                icon: PhosphorIconsRegular.clockCounterClockwise,
                label: l10n.backupRestore,
                onTap: restore,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The always-visible unencrypted notice: a warning glyph and the text,
/// read by TalkBack as one node. It never blocks Export.
class _Notice extends StatelessWidget {
  const _Notice({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      container: true,
      label: text,
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.surfaceRaised,
          borderRadius: BorderRadius.circular(AppRadius.xl),
        ),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.s4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                PhosphorIconsRegular.warning,
                size: AppIconSize.small.value,
                color: colors.inkPrimary,
              ),
              const SizedBox(width: AppSpacing.s3),
              Expanded(
                child: Text(
                  text,
                  style: AppTypography.body.copyWith(color: colors.inkPrimary),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
