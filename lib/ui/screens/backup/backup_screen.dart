// The layout follows GymMane's lib/screens/settings_screen.dart, GPLv3.
// See CREDITS.md.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../l10n/app_localizations.dart';
import '../../../state/backup/backup_export_provider.dart';
import '../../shell/shell_insets.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_tokens.dart';
import '../../theme/app_typography.dart';
import '../../widgets/headers/back_header.dart';
import '../../widgets/rows/pref_row.dart';
import 'export_choice_sheet.dart';

/// Backup, pushed from the You tab: the unencrypted notice above Export.
class BackupScreen extends ConsumerWidget {
  const BackupScreen({super.key});

  /// Keys, for tests.
  static const Key noticeKey = ValueKey('backupNotice');
  static const Key exportRowKey = ValueKey('backupExportRow');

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
