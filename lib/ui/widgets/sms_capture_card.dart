import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/parsing/model/sms_capture_state.dart';
import '../../l10n/app_localizations.dart';
import '../../state/sms/paste_sms_command.dart';
import '../../state/sms/restricted_guidance_provider.dart';
import '../../state/sms/sms_capture_available_provider.dart';
import '../../state/sms/sms_capture_settings_command.dart';
import '../screens/paste_sms_sheet/paste_sms_sheet.dart';
import '../screens/transaction_sheet/deleted_snackbar.dart';
import '../theme/app_colors.dart';
import '../theme/app_tokens.dart';
import '../theme/app_typography.dart';
import 'buttons/secondary_button.dart';
import 'restricted_settings_guidance.dart';

/// The SMS capture card (UX-DR33): on a `surface-raised` card, why capture
/// isn't running, with "Paste SMS" always and "Turn on SMS capture" when it
/// is `off` (plus the restricted-settings steps when they apply). It renders
/// nothing while capture is `available`, loading or failed.
class SmsCaptureCard extends ConsumerWidget {
  const SmsCaptureCard({super.key, this.padding = EdgeInsets.zero});

  /// Space around the card, only while it shows.
  final EdgeInsetsGeometry padding;

  /// Keys, for tests.
  static const Key cardKey = ValueKey('smsCaptureCard');
  static const Key turnOnKey = ValueKey('smsCaptureCardTurnOn');
  static const Key pasteKey = ValueKey('smsCaptureCardPaste');

  Future<void> _paste(BuildContext context) async {
    final added = AppLocalizations.of(context).smsPasteAdded;
    final outcome = await showPasteSmsSheet(context);
    if (outcome != PasteOutcome.added || !context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(added),
        behavior: SnackBarBehavior.floating,
        margin: ledgerSnackBarMargin(context),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = switch (ref.watch(smsCaptureAvailableProvider)) {
      AsyncData(:final value) => value,
      _ => null,
    };
    if (state == null || state is SmsCaptureAvailable) {
      return const SizedBox.shrink();
    }
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final off = state is SmsCaptureOff;
    final message = switch (state) {
      SmsCaptureOff() => l10n.smsCaptureIsOff,
      SmsCaptureUnavailable(:final reason) => switch (reason) {
        SmsCaptureUnavailableReason.noNotifyFlavor => l10n.smsCapturePasteOnly,
        SmsCaptureUnavailableReason.lowRamLegacy => l10n.smsCaptureLowRam,
        SmsCaptureUnavailableReason.noDefaultSmsApp => l10n.smsCaptureNoSmsApp,
      },
      SmsCaptureAvailable() => '',
    };
    final guidance = ref.watch(smsRestrictedGuidanceProvider);
    return Padding(
      padding: padding,
      child: ClipRRect(
        key: cardKey,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        child: ColoredBox(
          color: colors.surfaceRaised,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.s4),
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
                    if (off)
                      SecondaryButton(
                        key: turnOnKey,
                        label: l10n.smsCaptureTurnOn,
                        onPressed: () =>
                            unawaited(turnOnSmsCapture(context, ref)),
                      ),
                    SecondaryButton(
                      key: pasteKey,
                      label: l10n.smsPaste,
                      onPressed: () => _paste(context),
                    ),
                  ],
                ),
                if (off && guidance) ...[
                  const SizedBox(height: AppSpacing.s4),
                  const RestrictedSettingsGuidance(),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Runs `SmsCaptureSettingsCommand.turnOn`; a failed save shows
/// `settingsSaveFailed`.
Future<void> turnOnSmsCapture(BuildContext context, WidgetRef ref) async {
  final failed = AppLocalizations.of(context).settingsSaveFailed;
  final messenger = ScaffoldMessenger.of(context);
  final margin = ledgerSnackBarMargin(context);
  try {
    await ref.read(smsCaptureSettingsCommandProvider.notifier).turnOn();
  } on Exception {
    messenger.showSnackBar(
      SnackBar(
        content: Text(failed),
        behavior: SnackBarBehavior.floating,
        margin: margin,
      ),
    );
  }
}
