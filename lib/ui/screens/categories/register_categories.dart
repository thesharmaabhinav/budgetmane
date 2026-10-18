import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../l10n/app_localizations.dart';
import '../../shell/registrations.dart';
import '../../shell/shell_entries.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/rows/pref_row.dart';
import 'categories_screen.dart';

/// The You section id of the Categories link.
const String kCategoriesSectionId = 'categories';

/// Adds the "Categories" link to the You tab; it pushes [CategoriesScreen]
/// onto the tab's navigator.
void registerCategories(AppRegistrations r) => r.addYouSection(
  YouOrder.categories,
  YouSection(
    id: kCategoriesSectionId,
    builder: (context) => Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.s4),
      child: PrefGroup(
        children: [
          PrefRow(
            icon: PhosphorIconsRegular.tag,
            label: AppLocalizations.of(context).appYouCategories,
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const CategoriesScreen()),
            ),
          ),
        ],
      ),
    ),
  ),
);
