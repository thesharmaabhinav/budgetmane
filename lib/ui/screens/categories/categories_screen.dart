import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../domain/ledger/model/category.dart';
import '../../../l10n/app_localizations.dart';
import '../../../state/categories/categories_provider.dart';
import '../../shell/shell_insets.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_tokens.dart';
import '../../theme/app_typography.dart';
import '../../theme/category_icons.dart';
import '../../theme/category_palette.dart';
import '../../widgets/headers/back_header.dart';
import '../../widgets/rows/pref_row.dart';
import 'category_sheet.dart';

/// Categories, pushed from the You tab: an "Add category" row and the
/// active categories, then an "Archived" group when any are archived.
/// Tapping a row opens [CategorySheet].
class CategoriesScreen extends ConsumerWidget {
  const CategoriesScreen({super.key});

  /// The "Add category" row's key, for tests.
  static const Key addRowKey = ValueKey('categoriesAddRow');

  /// The key of the row for the category [id], for tests.
  static Key rowKey(String id) => ValueKey('categoryRow$id');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final all = ref.watch(categoriesProvider).value ?? const <Category>[];
    final active = [
      for (final c in all)
        if (!c.isArchived) c,
    ];
    final archived = [
      for (final c in all)
        if (c.isArchived) c,
    ];

    /// Opens the sheet; a failed save shows `categoriesSaveFailed`.
    Future<void> open(Category? category) async {
      final messenger = ScaffoldMessenger.of(context);
      final margin = EdgeInsets.fromLTRB(
        AppSpacing.marginMobile,
        0,
        AppSpacing.marginMobile,
        ShellInsets.scrollBottom(context),
      );
      final outcome = await showCategorySheet(context, category: category);
      if (outcome != CategorySheetOutcome.failed) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text(l10n.categoriesSaveFailed),
          behavior: SnackBarBehavior.floating,
          margin: margin,
        ),
      );
    }

    return Scaffold(
      backgroundColor: colors.pageBg,
      body: ListView(
        padding: ShellInsets.scroll(context),
        children: [
          BackHeader(title: l10n.categoriesTitle),
          const SizedBox(height: AppSpacing.s4),
          PrefGroup(
            children: [
              PrefRow(
                key: addRowKey,
                icon: PhosphorIconsRegular.plus,
                label: l10n.categoriesAdd,
                onTap: () => open(null),
              ),
              for (final c in active)
                CategoryListRow(
                  key: rowKey(c.id),
                  category: c,
                  onTap: () => open(c),
                ),
            ],
          ),
          if (archived.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.s6),
            PrefGroup(
              label: l10n.categoriesArchivedGroup,
              children: [
                for (final c in archived)
                  CategoryListRow(
                    key: rowKey(c.id),
                    category: c,
                    onTap: () => open(c),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// One category: its icon in its color, then its name and a caret. At least
/// [PrefRow.minHeight] tall; TalkBack reads it as one button named after the
/// category.
class CategoryListRow extends StatelessWidget {
  const CategoryListRow({
    super.key,
    required this.category,
    required this.onTap,
  });

  final Category category;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final tint = CategoryPalette.resolve(category.colorToken)
        .resolve(Theme.of(context).brightness);
    return Semantics(
      button: true,
      label: category.name,
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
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
                    CategoryIcons.resolve(category.iconKey).regular,
                    size: AppIconSize.small.value,
                    color: tint,
                  ),
                  const SizedBox(width: AppSpacing.s3),
                  Expanded(
                    child: Text(
                      category.name,
                      style: AppTypography.body.copyWith(
                        color: colors.inkPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.s2),
                  Icon(
                    PhosphorIconsRegular.caretRight,
                    size: AppIconSize.small.value,
                    color: colors.inkSecondary,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
