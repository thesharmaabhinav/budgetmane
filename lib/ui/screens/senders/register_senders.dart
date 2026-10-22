import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../l10n/app_localizations.dart';
import '../../shell/registrations.dart';
import '../../shell/shell_entries.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/rows/pref_row.dart';
import 'senders_screen.dart';

/// The You section id of the Senders link.
const String kSendersSectionId = 'senders';

/// Adds the "Senders" link to the You tab; it pushes [SendersScreen] onto
/// the tab's navigator.
void registerSenders(AppRegistrations r) => r.addYouSection(
  YouOrder.senders,
  YouSection(
    id: kSendersSectionId,
    builder: (context) => Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.s4),
      child: PrefGroup(
        children: [
          PrefRow(
            icon: PhosphorIconsRegular.chatText,
            label: AppLocalizations.of(context).smsSendersTitle,
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const SendersScreen()),
            ),
          ),
        ],
      ),
    ),
  ),
);
