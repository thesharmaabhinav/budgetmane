// The layout follows GymMane's lib/screens/settings_screen.dart, GPLv3.
// See CREDITS.md.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../l10n/app_localizations.dart';
import '../../../state/about/app_version_provider.dart';
import '../../shell/shell_insets.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_tokens.dart';
import '../../theme/app_typography.dart';
import '../../widgets/headers/back_header.dart';
import '../../widgets/rows/pref_row.dart';
import 'license_text_screen.dart';

/// About, pushed from the You tab: the version and build number, the GPLv3
/// text and Flutter's third-party licenses (both offline), and credits.
class AboutScreen extends ConsumerWidget {
  const AboutScreen({super.key});

  /// Row keys, for tests.
  static const Key versionRowKey = ValueKey('aboutVersionRow');
  static const Key licenseRowKey = ValueKey('aboutLicenseRow');
  static const Key thirdPartyRowKey = ValueKey('aboutThirdPartyRow');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    // Loading or a channel failure (`AsyncError`) both read as unknown.
    final version = switch (ref.watch(appVersionProvider)) {
      AsyncData(:final value) => l10n.aboutVersionValue(
        value.name,
        value.buildNumber,
      ),
      _ => null,
    };

    return Scaffold(
      backgroundColor: colors.pageBg,
      body: ListView(
        padding: ShellInsets.scroll(context),
        children: [
          BackHeader(title: l10n.aboutTitle),
          const SizedBox(height: AppSpacing.s4),
          PrefGroup(
            children: [
              _InfoRow(
                key: versionRowKey,
                icon: PhosphorIconsRegular.hash,
                label: l10n.aboutVersion,
                value: version ?? l10n.aboutVersionUnknown,
              ),
              PrefRow(
                key: licenseRowKey,
                icon: PhosphorIconsRegular.scales,
                label: l10n.aboutLicense,
                value: l10n.aboutLicenseValue,
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const LicenseTextScreen(),
                  ),
                ),
              ),
              PrefRow(
                key: thirdPartyRowKey,
                icon: PhosphorIconsRegular.package,
                label: l10n.aboutThirdPartyLicenses,
                onTap: () => showLicensePage(
                  context: context,
                  applicationName: l10n.appTitle,
                  applicationVersion: version,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.s6),
          PrefGroup(
            label: l10n.aboutCreditsGroup,
            children: [
              for (final line in [
                l10n.aboutCreditGymManeArt,
                l10n.aboutCreditGymManeCode,
                l10n.aboutCreditKharcha,
                l10n.aboutCreditNunito,
                l10n.aboutCreditPhosphor,
              ])
                _CreditLine(text: line),
            ],
          ),
        ],
      ),
    );
  }
}

/// A non-tappable row: icon, label and a value that wraps at large text.
/// TalkBack reads it as one node, "label, value".
class _InfoRow extends StatelessWidget {
  const _InfoRow({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      label: '$label, $value',
      excludeSemantics: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: PrefRow.minHeight),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.s4,
            vertical: AppSpacing.s2,
          ),
          child: Row(
            children: [
              Icon(
                icon,
                size: AppIconSize.small.value,
                color: colors.inkSecondary,
              ),
              const SizedBox(width: AppSpacing.s3),
              Expanded(
                flex: 3,
                child: Text(
                  label,
                  style: AppTypography.body.copyWith(color: colors.inkPrimary),
                ),
              ),
              const SizedBox(width: AppSpacing.s3),
              Flexible(
                flex: 2,
                child: Text(
                  value,
                  textAlign: TextAlign.end,
                  style: AppTypography.meta.copyWith(
                    color: colors.inkSecondary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One wrapped credit line in the credits group.
class _CreditLine extends StatelessWidget {
  const _CreditLine({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(
      horizontal: AppSpacing.s4,
      vertical: AppSpacing.s2,
    ),
    child: SizedBox(
      width: double.infinity,
      child: Text(
        text,
        style: AppTypography.body.copyWith(color: context.colors.inkPrimary),
      ),
    ),
  );
}
