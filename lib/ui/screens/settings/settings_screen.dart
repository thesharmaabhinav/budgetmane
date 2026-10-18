// The layout follows GymMane's lib/screens/settings_screen.dart, GPLv3.
// See CREDITS.md.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../l10n/app_localizations.dart';
import '../../../state/settings/settings_provider.dart';
import '../../shell/shell_insets.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_tokens.dart';
import '../../theme/app_typography.dart';
import '../../widgets/rows/pref_row.dart';
import 'currency_sheet.dart';
import 'period_day_sheet.dart';
import 'theme_sheet.dart';

/// Settings, pushed from the You tab: a back header and the "General" group
/// (period start day, default currency, theme).
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  /// Row keys, for tests.
  static const Key periodDayRowKey = ValueKey('settingsPeriodDayRow');
  static const Key currencyRowKey = ValueKey('settingsCurrencyRow');
  static const Key themeRowKey = ValueKey('settingsThemeRow');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);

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
          _BackHeader(title: l10n.settingsTitle),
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
        ],
      ),
    );
  }
}

/// A back button and the screen title.
class _BackHeader extends StatelessWidget {
  const _BackHeader({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Row(
      children: [
        IconButton(
          onPressed: () => Navigator.of(context).maybePop(),
          tooltip: MaterialLocalizations.of(context).backButtonTooltip,
          icon: Icon(
            PhosphorIconsRegular.caretLeft,
            size: AppIconSize.medium.value,
            color: colors.inkPrimary,
          ),
        ),
        const SizedBox(width: AppSpacing.s1),
        Expanded(
          child: Semantics(
            header: true,
            child: Text(
              title,
              style: AppTypography.title.copyWith(color: colors.inkPrimary),
            ),
          ),
        ),
      ],
    );
  }
}
