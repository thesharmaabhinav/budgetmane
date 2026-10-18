import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../domain/settings/model/app_settings.dart';
import '../../../l10n/app_localizations.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/sheets/app_sheet.dart';
import 'settings_sheet_parts.dart';

/// Opens the theme picker; completes with the tapped choice, or `null` when
/// dismissed.
Future<ThemeChoice?> showThemeSheet(
  BuildContext context, {
  required ThemeChoice current,
}) => showAppSheet<ThemeChoice>(
  context: context,
  isScrollControlled: true,
  builder: (_) => ThemeSheet(current: current),
);

/// The localized name of [theme].
String themeChoiceLabel(AppLocalizations l10n, ThemeChoice theme) =>
    switch (theme) {
      ThemeChoice.system => l10n.settingsThemeSystem,
      ThemeChoice.light => l10n.settingsThemeLight,
      ThemeChoice.dark => l10n.settingsThemeDark,
      ThemeChoice.amoled => l10n.settingsThemeAmoled,
    };

/// The Phosphor glyph for [theme].
IconData themeChoiceIcon(ThemeChoice theme) => switch (theme) {
  ThemeChoice.system => PhosphorIconsRegular.circleHalf,
  ThemeChoice.light => PhosphorIconsRegular.sun,
  ThemeChoice.dark => PhosphorIconsRegular.moon,
  ThemeChoice.amoled => PhosphorIconsRegular.moonStars,
};

/// The four theme choices, with the current one checked.
class ThemeSheet extends StatelessWidget {
  const ThemeSheet({super.key, required this.current});

  final ThemeChoice current;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return SingleChildScrollView(
      padding: settingsSheetPadding(context),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SettingsSheetTitle(l10n.settingsTheme),
          const SizedBox(height: AppSpacing.s3),
          for (final theme in ThemeChoice.values)
            SettingsOptionRow(
              icon: themeChoiceIcon(theme),
              label: themeChoiceLabel(l10n, theme),
              selected: theme == current,
              onTap: () => Navigator.of(context).pop(theme),
            ),
        ],
      ),
    );
  }
}
