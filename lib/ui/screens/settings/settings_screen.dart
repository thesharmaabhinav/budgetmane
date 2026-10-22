// The layout follows GymMane's lib/screens/settings_screen.dart, GPLv3.
// See CREDITS.md.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../domain/parsing/model/sms_capture_state.dart';
import '../../../l10n/app_localizations.dart';
import '../../../state/settings/settings_provider.dart';
import '../../../state/sms/sms_capture_available_provider.dart';
import '../../../state/sms/sms_capture_settings_command.dart';
import '../../shell/shell_insets.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/headers/back_header.dart';
import '../../widgets/rows/pref_row.dart';
import '../../widgets/rows/pref_switch_row.dart';
import '../../widgets/sms_capture_card.dart';
import 'currency_sheet.dart';
import 'period_day_sheet.dart';
import 'theme_sheet.dart';

/// Settings, pushed from the You tab: a back header, the "General" group
/// (period start day, default currency, theme) and the "SMS" group
/// (auto-add, and SMS capture while it is off or available), with the SMS
/// capture card while capture is off or unavailable.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  /// Row keys, for tests.
  static const Key periodDayRowKey = ValueKey('settingsPeriodDayRow');
  static const Key currencyRowKey = ValueKey('settingsCurrencyRow');
  static const Key themeRowKey = ValueKey('settingsThemeRow');
  static const Key autoAddRowKey = ValueKey('settingsAutoAddRow');
  static const Key autoAddSwitchKey = ValueKey('settingsAutoAddSwitch');
  static const Key captureRowKey = ValueKey('settingsCaptureRow');
  static const Key captureSwitchKey = ValueKey('settingsCaptureSwitch');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);
    final captureCommand = ref.read(smsCaptureSettingsCommandProvider.notifier);
    final capture = switch (ref.watch(smsCaptureAvailableProvider)) {
      AsyncData(:final value) => value,
      _ => null,
    };
    // The capture switch only where it can work: off or available.
    final showSwitch =
        capture is SmsCaptureOff || capture is SmsCaptureAvailable;
    final showCard =
        capture is SmsCaptureOff || capture is SmsCaptureUnavailable;

    /// Runs [save]; on failure shows `settingsSaveFailed` and leaves the
    /// stored value as it was.
    Future<void> commit(Future<void> Function() save) async {
      if (!context.mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      final margin = EdgeInsets.fromLTRB(
        AppSpacing.marginMobile,
        0,
        AppSpacing.marginMobile,
        ShellInsets.scrollBottom(context),
      );
      try {
        await save();
      } on Exception {
        messenger.showSnackBar(
          SnackBar(
            content: Text(l10n.settingsSaveFailed),
            behavior: SnackBarBehavior.floating,
            margin: margin,
          ),
        );
      }
    }

    return Scaffold(
      backgroundColor: colors.pageBg,
      body: ListView(
        padding: ShellInsets.scroll(context),
        children: [
          BackHeader(title: l10n.settingsTitle),
          const SizedBox(height: AppSpacing.s4),
          PrefGroup(
            label: l10n.settingsGroupGeneral,
            children: [
              PrefRow(
                key: periodDayRowKey,
                icon: PhosphorIconsRegular.calendarBlank,
                label: l10n.settingsPeriodStartDay,
                value: settings.periodStartDay.toString(),
                onTap: () async {
                  final day = await showPeriodDaySheet(
                    context,
                    current: settings.periodStartDay,
                  );
                  if (day == null || day == settings.periodStartDay) return;
                  await commit(() => notifier.setPeriodStartDay(day));
                },
              ),
              PrefRow(
                key: currencyRowKey,
                icon: PhosphorIconsRegular.coins,
                label: l10n.settingsDefaultCurrency,
                value: settings.defaultCurrency,
                onTap: () async {
                  final code = await showCurrencySheet(
                    context,
                    current: settings.defaultCurrency,
                  );
                  if (code == null || code == settings.defaultCurrency) return;
                  await commit(() => notifier.setDefaultCurrency(code));
                },
              ),
              PrefRow(
                key: themeRowKey,
                icon: themeChoiceIcon(settings.theme),
                label: l10n.settingsTheme,
                value: themeChoiceLabel(l10n, settings.theme),
                onTap: () async {
                  final theme = await showThemeSheet(
                    context,
                    current: settings.theme,
                  );
                  if (theme == null || theme == settings.theme) return;
                  await commit(() => notifier.setTheme(theme));
                },
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.s6),
          PrefGroup(
            label: l10n.smsSettingsGroup,
            children: [
              PrefSwitchRow(
                key: autoAddRowKey,
                switchKey: autoAddSwitchKey,
                icon: PhosphorIconsRegular.lightning,
                label: l10n.smsAutoAdd,
                hint: l10n.smsAutoAddHint,
                value: settings.autoAdd,
                onChanged: (value) => commit(() => notifier.setAutoAdd(value)),
              ),
              if (showSwitch)
                PrefSwitchRow(
                  key: captureRowKey,
                  switchKey: captureSwitchKey,
                  icon: PhosphorIconsRegular.chatText,
                  label: l10n.smsSettingsCapture,
                  hint: l10n.smsSettingsRevokeHint,
                  value: settings.readSms,
                  onChanged: (value) => commit(
                    () => value
                        ? captureCommand.turnOn()
                        : captureCommand.turnOff(),
                  ),
                ),
            ],
          ),
          if (showCard) ...[
            const SizedBox(height: AppSpacing.s4),
            const SmsCaptureCard(),
          ],
        ],
      ),
    );
  }
}
