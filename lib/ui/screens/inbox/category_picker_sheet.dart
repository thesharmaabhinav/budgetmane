import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/ledger/model/category.dart';
import '../../../l10n/app_localizations.dart';
import '../../../state/budget/budgets_provider.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_tokens.dart';
import '../../theme/app_typography.dart';
import '../../widgets/sheets/app_sheet.dart';
import '../settings/settings_sheet_parts.dart';
import '../transaction_sheet/transaction_sheet_parts.dart';

/// Opens the review card's category picker for a row in [currentId];
/// completes with the tapped category's id, or `null` when dismissed.
Future<String?> showCategoryPickerSheet(
  BuildContext context, {
  required String currentId,
}) => showAppSheet<String>(
  context: context,
  isScrollControlled: true,
  builder: (_) => CategoryPickerSheet(currentId: currentId),
);

/// The unarchived categories plus [currentId]'s, as chips: those with an
/// active budget first ("With a budget"), then the rest ("Other
/// categories"), each group by name. With no budgeted category the single
/// group has no label. The current category is selected.
class CategoryPickerSheet extends ConsumerWidget {
  const CategoryPickerSheet({super.key, required this.currentId});

  /// The row's category, shown selected.
  final String currentId;

  /// The largest share of the screen height the sheet takes.
  static const double maxHeightFactor = 0.85;

  /// Keys, for tests.
  static const Key budgetedGroupKey = ValueKey('categoryPickerBudgeted');
  static const Key othersGroupKey = ValueKey('categoryPickerOthers');
  static const Key errorKey = ValueKey('categoryPickerError');
  static Key categoryKey(String id) => ValueKey('categoryPicker$id');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final options = ref.watch(categoryPickerProvider(currentId));
    final value = options.value;
    final padding = settingsSheetPadding(context);

    Widget group(Key key, String? label, List<Category> categories) => Column(
      key: key,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (label != null) ...[
          TransactionGroupLabel(label),
          const SizedBox(height: AppSpacing.s2),
        ],
        Wrap(
          spacing: AppSpacing.s2,
          runSpacing: AppSpacing.s2,
          children: [
            for (final c in categories)
              TransactionCategoryChip(
                key: categoryKey(c.id),
                category: c,
                selected: c.id == currentId,
                onTap: () => Navigator.of(context).pop(c.id),
              ),
          ],
        ),
      ],
    );

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight:
            MediaQuery.sizeOf(context).height *
            CategoryPickerSheet.maxHeightFactor,
      ),
      child: SingleChildScrollView(
        padding: padding,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SettingsSheetTitle(l10n.smsReviewCategoryTitle),
            const SizedBox(height: AppSpacing.s4),
            if (options.hasError)
              Semantics(
                liveRegion: true,
                child: Text(
                  l10n.smsReviewCategoryLoadFailed,
                  key: errorKey,
                  style: AppTypography.body.copyWith(
                    color: colors.inkSecondary,
                  ),
                ),
              )
            else if (value != null) ...[
              if (value.budgeted.isNotEmpty) ...[
                group(
                  budgetedGroupKey,
                  l10n.smsReviewCategoryBudgeted,
                  value.budgeted,
                ),
                if (value.others.isNotEmpty)
                  const SizedBox(height: AppSpacing.s5),
              ],
              if (value.others.isNotEmpty)
                group(
                  othersGroupKey,
                  value.budgeted.isEmpty ? null : l10n.smsReviewCategoryOthers,
                  value.others,
                ),
            ],
          ],
        ),
      ),
    );
  }
}
