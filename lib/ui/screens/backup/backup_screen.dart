// The layout follows GymMane's lib/screens/settings_screen.dart, GPLv3.
// See CREDITS.md.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../l10n/app_localizations.dart';
import '../../../state/backup/backup_export_provider.dart';
import '../../../state/commands/restore_command.dart';
import '../../shell/registrations.dart';
import '../../shell/shell_insets.dart';
import '../../shell/shell_navigation.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_tokens.dart';
import '../../theme/app_typography.dart';
import '../../widgets/headers/back_header.dart';
import '../../widgets/rows/pref_row.dart';
import 'export_choice_sheet.dart';
import 'restore_confirm_dialog.dart';
import 'restoring_screen.dart';

/// Backup, pushed from the You tab: the unencrypted notice above Export and
/// Restore.
class BackupScreen extends ConsumerWidget {
  const BackupScreen({super.key});

  /// Keys, for tests.
  static const Key noticeKey = ValueKey('backupNotice');
  static const Key exportRowKey = ValueKey('backupExportRow');
  static const Key restoreRowKey = ValueKey('backupRestoreRow');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;

    /// Asks Share or Save, exports, then shows the file name or a failure.
    /// A tap while an export runs is ignored.
    Future<void> export() async {
      if (ref.read(backupExportProvider)) return;
      final messenger = ScaffoldMessenger.of(context);
      final margin = EdgeInsets.fromLTRB(
        AppSpacing.marginMobile,
        0,
        AppSpacing.marginMobile,
        ShellInsets.scrollBottom(context),
      );
      final target = await showExportChoiceSheet(context);
      if (target == null) return;
      final result = await ref
          .read(backupExportProvider.notifier)
          .export(target);
      final message = switch (result) {
        ExportDone(:final fileName) => l10n.backupExported(fileName),
        ExportFailed() => l10n.backupExportFailed,
        ExportCancelled() || ExportBusy() => null,
      };
      if (message == null) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text(message),
          behavior: SnackBarBehavior.floating,
          margin: margin,
        ),
      );
    }

    /// Picks and validates a backup, confirms the replace-all, then shows
    /// the Restoring screen while it runs. Success lands on Home.
    Future<void> restore() async {
      if (ref.read(backupRestoreProvider) != RestorePhase.idle ||
          ref.read(backupExportProvider)) {
        return;
      }
      final notifier = ref.read(backupRestoreProvider.notifier);
      final messenger = ScaffoldMessenger.of(context);
      final tabNavigator = Navigator.of(context);
      final rootNavigator = Navigator.of(context, rootNavigator: true);
      final shell = ShellNavigation.maybeOf(context);
      final margin = EdgeInsets.fromLTRB(
        AppSpacing.marginMobile,
        0,
        AppSpacing.marginMobile,
        ShellInsets.scrollBottom(context),
      );
      void show(String message) => messenger.showSnackBar(
        SnackBar(
          content: Text(message),
          behavior: SnackBarBehavior.floating,
          margin: margin,
        ),
      );

      switch (await notifier.pick()) {
        case RestorePickCancelled():
          return;
        case RestorePickRefused(:final reason):
          show(switch (reason) {
            RestoreRefusal.newer => l10n.backupRestoreNewer,
            RestoreRefusal.invalid => l10n.backupRestoreInvalid,
          });
          return;
        case RestorePickReady():
          break;
      }
      if (!context.mounted || !await showRestoreConfirmDialog(context)) {
        await notifier.discard();
        return;
      }

      final route = RestoringScreen.route();
      unawaited(rootNavigator.push(route));
      final outcome = await notifier.restore();

      void closeRoute() {
        if (!route.isActive) return;
        if (route.isCurrent) {
          rootNavigator.pop();
        } else {
          rootNavigator.removeRoute(route);
        }
      }

      switch (outcome) {
        case RestoreOutcome.restored || RestoreOutcome.restoredWithErrors:
          closeRoute();
          if (tabNavigator.mounted) {
            tabNavigator.popUntil((route) => route.isFirst);
          }
          shell?.selectTab(TabId.home);
          show(
            outcome == RestoreOutcome.restored
                ? l10n.backupRestored
                : l10n.backupRestoreFinishFailed,
          );
        case RestoreOutcome.rolledBack:
          closeRoute();
          show(l10n.backupRestoreFailed);
        case RestoreOutcome.needsRestart:
          // The Restoring screen shows the restart message and stays.
          break;
      }
    }

    return Scaffold(
      backgroundColor: colors.pageBg,
      body: ListView(
        padding: ShellInsets.scroll(context),
        children: [
          BackHeader(title: l10n.backupTitle),
          const SizedBox(height: AppSpacing.s4),
          _Notice(key: noticeKey, text: l10n.backupNotice),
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
