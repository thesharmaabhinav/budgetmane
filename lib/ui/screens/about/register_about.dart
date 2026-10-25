import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../l10n/app_localizations.dart';
import '../../shell/registrations.dart';
import '../../shell/shell_entries.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/rows/pref_row.dart';
import 'about_screen.dart';

/// The You section id of the About link.
const String kAboutSectionId = 'about';

/// Bundled license texts that no package registers, shown on Flutter's
/// licenses page: Kharcha's MIT notice and Nunito's OFL.
const Map<String, String> kBundledLicenseAssets = {
  'Kharcha': 'assets/licenses/kharcha-MIT.txt',
  'Nunito': 'assets/fonts/Nunito-OFL.txt',
};

bool _licensesAdded = false;

/// Adds [kBundledLicenseAssets] to the [LicenseRegistry], once per process.
void _addBundledLicenses() {
  if (_licensesAdded) return;
  _licensesAdded = true;
  LicenseRegistry.addLicense(() async* {
    for (final MapEntry(key: package, value: asset)
        in kBundledLicenseAssets.entries) {
      yield LicenseEntryWithLineBreaks([
        package,
      ], await rootBundle.loadString(asset));
    }
  });
}

/// Adds the "About" link to the You tab; it pushes [AboutScreen] onto the
/// tab's navigator. Also registers the bundled third-party license texts.
void registerAbout(AppRegistrations r) {
  _addBundledLicenses();
  _registerSection(r);
}

void _registerSection(AppRegistrations r) => r.addYouSection(
  YouOrder.about,
  YouSection(
    id: kAboutSectionId,
    // The Settings group above leaves no gap below itself.
    builder: (context) => Padding(
      padding: const EdgeInsets.only(top: AppSpacing.s4),
      child: PrefGroup(
        children: [
          PrefRow(
            icon: PhosphorIconsRegular.info,
            label: AppLocalizations.of(context).aboutYouLink,
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const AboutScreen()),
            ),
          ),
        ],
      ),
    ),
  ),
);
