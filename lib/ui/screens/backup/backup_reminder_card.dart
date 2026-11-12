import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/app_localizations.dart';
import '../../../state/backup/backup_nudge_provider.dart';
import '../../../state/clock_provider.dart';
import '../../../state/settings/settings_provider.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_tokens.dart';
import '../../theme/app_typography.dart';
import '../../widgets/buttons/secondary_button.dart';
import '../transaction_sheet/deleted_snackbar.dart';
import 'export_flow.dart';

/// Home's `backupReminder` slot: a `surface-raised` card, in
/// `ReviewPrompt`'s style, reading "Last backup was 9 days ago." (or "You
/// haven't backed up yet.") with Back up and Later.
///
/// Back up runs the Backup screen's export flow; a finished export records
/// the backup, which hides the card. Later hides it for 3 days. It renders
/// nothing while the inputs load, when they fail, or while the reminder is
/// not due ([backupNudgeProvider]).
class BackupReminderCard extends ConsumerWidget {
  const BackupReminderCard({super.key});

  /// Keys, for tests.
  static const Key cardKey = ValueKey('homeBackupReminder');
  static const Key backUpKey = ValueKey('homeBackupReminderBackUp');
  static const Key laterKey = ValueKey('homeBackupReminderLater');

  /// Hides the card for 3 days. A failed save leaves it showing.
  Future<void> _later(WidgetRef ref) async {
    final settings = ref.read(settingsProvider.notifier);
    final clock = ref.read(clockProvider);
    try {
      await snoozeBackupNudge(settings, clock);
    } on Object catch (e, s) {
      if (kDebugMode) debugPrint('Snoozing the backup reminder failed: $e\n$s');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final nudge = switch (ref.watch(backupNudgeProvider)) {
      AsyncData(:final value) => value,
      _ => null,
    };
    if (nudge == null) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final message = switch (nudge.days) {
      final days? => l10n.backupNudgeDaysAgo(days),
      null => l10n.backupNudgeNever,
    };

    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.s4),
      child: Semantics(
        key: cardKey,
        container: true,
        child: Material(
          color: colors.surfaceRaised,
          borderRadius: BorderRadius.circular(AppRadius.xl),
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.s5,
              vertical: AppSpacing.s4,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  message,
                  style: AppTypography.body.copyWith(color: colors.inkPrimary),
                ),
                const SizedBox(height: AppSpacing.s3),
                Wrap(
                  spacing: AppSpacing.s3,
                  runSpacing: AppSpacing.s2,
                  children: [
                    SecondaryButton(
                      key: backUpKey,
                      label: l10n.backupNudgeBackUp,
                      onPressed: () => runExportFlow(
                        context,
                        ref,
                        snackBarMargin: ledgerSnackBarMargin(context),
                      ),
                    ),
                    SecondaryButton(
                      key: laterKey,
                      label: l10n.backupNudgeLater,
                      onPressed: () => _later(ref),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
