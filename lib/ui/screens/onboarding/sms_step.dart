import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../domain/parsing/model/sms_capture_state.dart';
import '../../../l10n/app_localizations.dart';
import '../../../state/onboarding/onboarding_draft_provider.dart';
import '../../../state/sms/restricted_guidance_provider.dart';
import '../../../state/sms/sms_capture_available_provider.dart';
import '../../../state/sms/sms_import_notifier.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_tokens.dart';
import '../../theme/app_typography.dart';
import '../../widgets/buttons/secondary_button.dart';
import '../../widgets/restricted_settings_guidance.dart';
import '../../widgets/rows/pref_row.dart';
import '../../widgets/rows/pref_switch_row.dart';
import 'onboarding_steps.dart';

/// The SMS onboarding step (notify flavors only): one short explanation,
/// "Turn on SMS capture" (or "SMS capture is on" once access is granted),
/// the restricted-settings steps when they apply, an auto-add switch and
/// paste as the alternative. Next is never blocked.
///
/// "Turn on SMS capture" sets the draft's `readSms` (the sender mirror then
/// captures the registry keys) and opens the notification-access settings.
class SmsStep extends ConsumerWidget {
  const SmsStep({super.key});

  /// Keys, for tests.
  static const Key turnOnKey = ValueKey('onboardingSmsTurnOn');
  static const Key onKey = ValueKey('onboardingSmsOn');
  static const Key reasonKey = ValueKey('onboardingSmsReason');
  static const Key autoAddKey = ValueKey('onboardingSmsAutoAdd');
  static const Key pasteKey = ValueKey('onboardingSmsPaste');

  /// Opens the notification-access settings; a failed save of
  /// `notificationAccessAsked` shows `settingsSaveFailed`.
  Future<void> _openSettings(BuildContext context, WidgetRef ref) async {
    final failed = AppLocalizations.of(context).settingsSaveFailed;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref
          .read(smsImportNotifierProvider.notifier)
          .openSmsCaptureSettings();
    } on Exception {
      messenger.showSnackBar(
        SnackBar(content: Text(failed), behavior: SnackBarBehavior.floating),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final capture = switch (ref.watch(smsCaptureAvailableProvider)) {
      AsyncData(:final value) => value,
      _ => null,
    };
    final draftOn = ref.watch(onboardingDraftProvider.select((s) => s.readSms));
    final autoAdd = ref.watch(onboardingDraftProvider.select((s) => s.autoAdd));
    final guidance = ref.watch(smsRestrictedGuidanceProvider);
    final draft = ref.read(onboardingDraftProvider.notifier);

    final Widget status = switch (capture) {
      SmsCaptureAvailable() when draftOn => Semantics(
        key: onKey,
        container: true,
        liveRegion: true,
        child: Row(
          children: [
            Icon(
              PhosphorIconsRegular.checkCircle,
              size: AppIconSize.small.value,
              color: colors.hpHealthy,
            ),
            const SizedBox(width: AppSpacing.s2),
            Expanded(
              child: Text(
                l10n.smsCaptureIsOn,
                style: AppTypography.body.copyWith(
                  color: colors.inkPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
      SmsCaptureUnavailable(:final reason) => Text(
        switch (reason) {
          SmsCaptureUnavailableReason.noNotifyFlavor =>
            l10n.smsCapturePasteOnly,
          SmsCaptureUnavailableReason.lowRamLegacy => l10n.smsCaptureLowRam,
          SmsCaptureUnavailableReason.noDefaultSmsApp =>
            l10n.smsCaptureNoSmsApp,
        },
        key: reasonKey,
        style: AppTypography.body.copyWith(color: colors.inkPrimary),
      ),
      // Loading or failed: nothing to offer yet; Next still works.
      null => const SizedBox.shrink(),
      SmsCaptureOff() || SmsCaptureAvailable() => Align(
        alignment: AlignmentDirectional.centerStart,
        child: SecondaryButton(
          key: turnOnKey,
          label: l10n.smsCaptureTurnOn,
          onPressed: () {
            draft.setReadSms(true);
            // Access already granted: the draft is all that was missing.
            if (capture is SmsCaptureAvailable) return;
            unawaited(_openSettings(context, ref));
          },
        ),
      ),
    };

    return OnboardingStepLayout(
      title: l10n.smsOnboardingTitle,
      body: l10n.smsOnboardingBody,
      control: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          status,
          if (guidance) ...[
            const SizedBox(height: AppSpacing.s4),
            const RestrictedSettingsGuidance(),
          ],
          const SizedBox(height: AppSpacing.s5),
          PrefGroup(
            children: [
              PrefSwitchRow(
                switchKey: autoAddKey,
                icon: PhosphorIconsRegular.lightning,
                label: l10n.smsAutoAdd,
                hint: l10n.smsAutoAddHint,
                value: autoAdd,
                onChanged: draft.setAutoAdd,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.s4),
          Text(
            l10n.smsOnboardingPaste,
            key: pasteKey,
            style: AppTypography.body.copyWith(color: colors.inkSecondary),
          ),
        ],
      ),
    );
  }
}
