import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/app_localizations.dart';
import '../../../state/backup/backup_export_provider.dart';
import '../../../state/commands/restore_command.dart';
import 'restore_confirm_dialog.dart';
import 'restoring_screen.dart';

/// How [runRestoreFlow] ended.
enum RestoreFlowEnd {
  /// Busy, the pick was cancelled, or the confirmation was cancelled.
  cancelled,

  /// The backup is from a newer schema.
  newer,

  /// The file is not a BudgetMane backup.
  invalid,
  restored,
  restoredWithErrors,
  rolledBack,

  /// The Restoring screen stays, showing the restart message.
  needsRestart,
}

/// The restore flow shared by the Backup screen and onboarding's first
/// step: pick and validate a backup, confirm the replace-all, then show the
/// Restoring screen on the root navigator while it runs, and close it
/// unless a restart is needed.
///
/// A tap while a restore or an export runs ends in
/// [RestoreFlowEnd.cancelled]. Everything taken from [context] and [ref] is
/// read before the first `await`, so the caller's widget may be unmounted
/// mid-restore (onboarding is, once the restored settings are adopted).
///
/// [onRestored] runs right after the Restoring route is closed on a
/// restored or restored-with-errors outcome, before the route's exit
/// transition ends and the flow returns.
Future<RestoreFlowEnd> runRestoreFlow(
  BuildContext context,
  WidgetRef ref, {
  VoidCallback? onRestored,
}) async {
  if (ref.read(backupRestoreProvider) != RestorePhase.idle ||
      ref.read(backupExportProvider)) {
    return RestoreFlowEnd.cancelled;
  }
  final notifier = ref.read(backupRestoreProvider.notifier);
  final rootNavigator = Navigator.of(context, rootNavigator: true);

  switch (await notifier.pick()) {
    case RestorePickCancelled():
      return RestoreFlowEnd.cancelled;
    case RestorePickRefused(:final reason):
      return switch (reason) {
        RestoreRefusal.newer => RestoreFlowEnd.newer,
        RestoreRefusal.invalid => RestoreFlowEnd.invalid,
      };
    case RestorePickReady():
      break;
  }
  if (!context.mounted || !await showRestoreConfirmDialog(context)) {
    await notifier.discard();
    return RestoreFlowEnd.cancelled;
  }

  final route = RestoringScreen.route();
  unawaited(rootNavigator.push(route));
  final outcome = await notifier.restore();

  if (outcome == RestoreOutcome.needsRestart) {
    // The Restoring screen shows the restart message and stays.
    return RestoreFlowEnd.needsRestart;
  }
  if (route.isActive) {
    if (route.isCurrent) {
      rootNavigator.pop();
    } else {
      rootNavigator.removeRoute(route);
    }
  }
  if (outcome == RestoreOutcome.restored ||
      outcome == RestoreOutcome.restoredWithErrors) {
    onRestored?.call();
  }
  // Return once the route is gone: every tab of the shell under it hosts a
  // root Scaffold, so a snackbar shown during the exit transition would
  // give the hero flight several heroes with the snackbar's tag.
  if (route case final TransitionRoute<void> route) await route.completed;
  return switch (outcome) {
    RestoreOutcome.restored => RestoreFlowEnd.restored,
    RestoreOutcome.restoredWithErrors => RestoreFlowEnd.restoredWithErrors,
    RestoreOutcome.rolledBack => RestoreFlowEnd.rolledBack,
    RestoreOutcome.needsRestart => RestoreFlowEnd.needsRestart,
  };
}

/// The snackbar text for [end], or null when nothing is shown.
String? restoreFlowMessage(AppLocalizations l10n, RestoreFlowEnd end) =>
    switch (end) {
      RestoreFlowEnd.cancelled || RestoreFlowEnd.needsRestart => null,
      RestoreFlowEnd.newer => l10n.backupRestoreNewer,
      RestoreFlowEnd.invalid => l10n.backupRestoreInvalid,
      RestoreFlowEnd.restored => l10n.backupRestored,
      RestoreFlowEnd.restoredWithErrors => l10n.backupRestoreFinishFailed,
      RestoreFlowEnd.rolledBack => l10n.backupRestoreFailed,
    };
