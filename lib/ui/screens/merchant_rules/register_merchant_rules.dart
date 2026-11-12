import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../l10n/app_localizations.dart';
import '../../shell/registrations.dart';
import '../../shell/shell_entries.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/rows/pref_row.dart';
import 'merchant_rules_screen.dart';

/// The You section id of the Merchant rules link.
const String kMerchantRulesSectionId = 'merchantRules';

/// Adds the "Merchant rules" link to the You tab; it pushes
/// [MerchantRulesScreen] onto the tab's navigator.
void registerMerchantRules(AppRegistrations r) => r.addYouSection(
  YouOrder.merchantRules,
  YouSection(
    id: kMerchantRulesSectionId,
    builder: (context) => Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.s4),
      child: PrefGroup(
        children: [
          PrefRow(
            icon: PhosphorIconsRegular.storefront,
            label: AppLocalizations.of(context).merchantRulesTitle,
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const MerchantRulesScreen(),
              ),
            ),
          ),
        ],
      ),
    ),
  ),
);
