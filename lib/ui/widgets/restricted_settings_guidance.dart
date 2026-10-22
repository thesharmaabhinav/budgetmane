import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/app_localizations.dart';
import '../../state/sms/sms_import_notifier.dart';
import '../theme/app_colors.dart';
import '../theme/app_tokens.dart';
import '../theme/app_typography.dart';
import 'buttons/secondary_button.dart';

/// The "Allow restricted settings" steps (AD-9 Restricted settings): a
/// heading, three numbered steps and "Open app settings", which opens the
/// app's Android info page. Shown on API 33+ when access was asked for but
/// capture is still off; the user is never blocked by it.
class RestrictedSettingsGuidance extends ConsumerWidget {
  const RestrictedSettingsGuidance({super.key});

  /// Keys, for tests.
  static const Key openKey = ValueKey('restrictedOpenAppSettings');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final step = AppTypography.body.copyWith(color: colors.inkSecondary);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            l10n.smsRestrictedTitle,
            style: AppTypography.body.copyWith(
              color: colors.inkPrimary,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.s2),
        for (final text in [
          l10n.smsRestrictedStep1,
          l10n.smsRestrictedStep2,
          l10n.smsRestrictedStep3,
        ]) ...[Text(text, style: step), const SizedBox(height: AppSpacing.s1)],
        const SizedBox(height: AppSpacing.s2),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: SecondaryButton(
            key: openKey,
            label: l10n.smsRestrictedOpenAppSettings,
            onPressed: () => unawaited(
              ref.read(smsImportNotifierProvider.notifier).openAppDetails(),
            ),
          ),
        ),
      ],
    );
  }
}
