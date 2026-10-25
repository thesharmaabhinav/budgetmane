import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../l10n/app_localizations.dart';
import '../../shell/shell_insets.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/rows/pref_row.dart';
import '../onboarding/onboarding_steps.dart';
import 'restore_flow.dart';

/// Onboarding's first step: a welcome and a "Restore a backup" row beside
/// onboarding's own Next, which starts setup.
///
/// A successful restore adopts the backup's settings, `onboardingDone`
/// included, so the app swaps onboarding for the shell by itself; anything
/// else leaves the user here.
class RestoreOnboardingStep extends ConsumerWidget {
  const RestoreOnboardingStep({super.key});

  /// Keys, for tests.
  static const Key restoreRowKey = ValueKey('onboardingRestoreRow');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);

    /// Runs the shared restore flow, then shows its message. Everything is
    /// captured first: on success this step is unmounted mid-restore.
    Future<void> restore() async {
      final messenger = ScaffoldMessenger.of(context);
      final margin = EdgeInsets.fromLTRB(
        AppSpacing.marginMobile,
        0,
        AppSpacing.marginMobile,
        ShellInsets.scrollBottom(context),
      );
      final message = restoreFlowMessage(
        l10n,
        await runRestoreFlow(context, ref),
      );
      if (message == null) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text(message),
          behavior: SnackBarBehavior.floating,
          margin: margin,
        ),
      );
    }

    return OnboardingStepLayout(
      title: l10n.backupOnboardingTitle,
      body: l10n.backupOnboardingBody,
      control: PrefGroup(
        children: [
          PrefRow(
            key: restoreRowKey,
            icon: PhosphorIconsRegular.clockCounterClockwise,
            label: l10n.backupRestore,
            onTap: restore,
          ),
        ],
      ),
    );
  }
}
