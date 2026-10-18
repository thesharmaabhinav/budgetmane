import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../l10n/app_localizations.dart';
import '../../shell/registrations.dart';
import '../../shell/shell_entries.dart';
import '../../widgets/rows/pref_row.dart';
import 'settings_screen.dart';

/// The You section id of the Settings link.
const String kSettingsSectionId = 'settings';

/// Adds the "Settings" link to the You tab; it pushes [SettingsScreen] onto
/// the tab's navigator.
void registerSettings(AppRegistrations r) => r.addYouSection(
  YouOrder.settings,
  YouSection(
    id: kSettingsSectionId,
    builder: (context) => PrefGroup(
      children: [
        PrefRow(
          icon: PhosphorIconsRegular.gear,
          label: AppLocalizations.of(context).appYouSettings,
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const SettingsScreen()),
          ),
        ),
      ],
    ),
  ),
);
