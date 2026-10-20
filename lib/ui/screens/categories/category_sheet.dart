import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../domain/errors/model/category_errors.dart';
import '../../../domain/ledger/model/category.dart';
import '../../../l10n/app_localizations.dart';
import '../../../state/categories/categories_provider.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_tokens.dart';
import '../../theme/app_typography.dart';
import '../../theme/category_icons.dart';
import '../../theme/category_palette.dart';
import '../../widgets/buttons/primary_button.dart';
import '../../widgets/buttons/secondary_button.dart';
import '../../widgets/sheets/app_sheet.dart';
import '../settings/settings_sheet_parts.dart';

/// How a [CategorySheet] closed.
enum CategorySheetOutcome {
  /// A save, archive, restore or delete succeeded.
  saved,

  /// The write failed in storage; nothing changed.
  failed,
}

/// Opens the sheet that adds a category (when [category] is null) or edits
/// it. Completes with the outcome, or `null` when dismissed.
Future<CategorySheetOutcome?> showCategorySheet(
  BuildContext context, {
  Category? category,
}) => showAppSheet<CategorySheetOutcome>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) => CategorySheet(category: category),
);

/// A name field with an inline error, an icon grid, a color grid and Save.
/// When editing it also offers Archive (or Restore for an archived
/// category), and Delete when the category is deletable. A refusal shows
/// inline and keeps the sheet open.
class CategorySheet extends ConsumerStatefulWidget {
  const CategorySheet({super.key, this.category});

  /// The category being edited, or null to add one.
  final Category? category;

  /// The icon and color a new category starts with.
  static const String defaultIconKey = 'house';
  static const String defaultColorToken = 'cat-rose';

  /// Keys, for tests.
  static const Key nameFieldKey = ValueKey('categoryName');
  static const Key saveKey = ValueKey('categorySave');
  static const Key archiveKey = ValueKey('categoryArchive');
  static const Key restoreKey = ValueKey('categoryRestore');
  static const Key deleteKey = ValueKey('categoryDelete');
  static const Key refusalKey = ValueKey('categoryRefusal');
  static Key iconKey(String key) => ValueKey('categoryIcon$key');
  static Key colorKey(String token) => ValueKey('categoryColor$token');

  @override
  ConsumerState<CategorySheet> createState() => _CategorySheetState();
}

class _CategorySheetState extends ConsumerState<CategorySheet> {
  late final TextEditingController _name = TextEditingController(
    text: widget.category?.name ?? '',
  );
  late String _icon = switch (widget.category) {
    final c? => CategoryIcons.effectiveKey(c.iconKey),
    null => CategorySheet.defaultIconKey,
  };
  late String _color = switch (widget.category) {
    final c? => CategoryPalette.effectiveToken(c.colorToken),
    null => CategorySheet.defaultColorToken,
  };
  String? _nameError;
  String? _refusal;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  CategoriesNotifier get _notifier => ref.read(categoriesProvider.notifier);

  /// Runs [action]; on success closes with `saved`, on a refusal shows it
  /// inline, and on a storage failure closes with `failed`.
  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    final l10n = AppLocalizations.of(context);
    setState(() {
      _busy = true;
      _nameError = null;
      _refusal = null;
    });
    void refuse({String? name, String? refusal}) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _nameError = name;
        _refusal = refusal;
      });
    }

    try {
      await action();
      if (mounted) Navigator.of(context).pop(CategorySheetOutcome.saved);
    } on EmptyCategoryNameError {
      refuse(name: l10n.categoriesNameEmpty);
    } on DuplicateCategoryNameError {
      refuse(name: l10n.categoriesNameDuplicate);
    } on CategoryRemovalRefusedError catch (error) {
      refuse(
        refusal: switch (error.reason) {
          CategoryRemovalReason.transfers => l10n.categoriesRefusedTransfers,
          CategoryRemovalReason.lastActive => l10n.categoriesRefusedLast,
        },
      );
    } on CategoryHasBudgetError {
      refuse(refusal: l10n.categoriesRefusedBudget);
    } on Exception {
      if (mounted) Navigator.of(context).pop(CategorySheetOutcome.failed);
    }
  }

  void _save() => _run(() async {
    final category = widget.category;
    if (category == null) {
      await _notifier.add(name: _name.text, iconKey: _icon, colorToken: _color);
    } else {
      await _notifier.rename(
        category.id,
        name: _name.text,
        iconKey: _icon,
        colorToken: _color,
      );
    }
  });

  Future<void> _delete(Category category) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        content: Text(l10n.categoriesDeleteConfirm(category.name)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.categoriesDelete),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _run(() => _notifier.delete(category.id));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final category = widget.category;
    final deletable =
        category != null &&
        (ref.watch(deletableCategoryIdsProvider).value?.contains(category.id) ??
            false);
    final refusal = _refusal;
    final brightness = Theme.of(context).brightness;
    final tint = CategoryPalette.resolve(_color).resolve(brightness);

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: settingsSheetPadding(context),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SettingsSheetTitle(category?.name ?? l10n.categoriesAdd),
            const SizedBox(height: AppSpacing.s4),
            TextField(
              key: CategorySheet.nameFieldKey,
              controller: _name,
              autofocus: category == null,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.done,
              style: AppTypography.body.copyWith(color: colors.inkPrimary),
              decoration: InputDecoration(
                labelText: l10n.categoriesName,
                labelStyle: AppTypography.body.copyWith(
                  color: colors.inkSecondary,
                ),
                errorText: _nameError,
                errorMaxLines: 3,
                prefixIcon: Icon(
                  CategoryIcons.resolve(_icon).fill,
                  size: AppIconSize.small.value,
                  color: tint,
                ),
                filled: true,
                fillColor: colors.surfaceRaised2,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.s5),
            _GroupLabel(l10n.categoriesIcon),
            const SizedBox(height: AppSpacing.s2),
            Wrap(
              spacing: AppSpacing.s2,
              runSpacing: AppSpacing.s2,
              children: [
                for (final MapEntry(:key, :value) in CategoryIcons.all.entries)
                  _IconCell(
                    key: CategorySheet.iconKey(key),
                    icon: value,
                    label: l10n.categoriesIconName(key),
                    selected: key == _icon,
                    tint: tint,
                    onTap: () => setState(() => _icon = key),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.s5),
            _GroupLabel(l10n.categoriesColor),
            const SizedBox(height: AppSpacing.s2),
            Wrap(
              spacing: AppSpacing.s2,
              runSpacing: AppSpacing.s2,
              children: [
                for (final token in CategoryPalette.tokens)
                  _SwatchCell(
                    key: CategorySheet.colorKey(token),
                    color: CategoryPalette.resolve(token).resolve(brightness),
                    label: l10n.categoriesColorName(
                      token.substring('cat-'.length),
                    ),
                    selected: token == _color,
                    onTap: () => setState(() => _color = token),
                  ),
              ],
            ),
            if (refusal != null) ...[
              const SizedBox(height: AppSpacing.s4),
              Semantics(
                liveRegion: true,
                child: Row(
                  key: CategorySheet.refusalKey,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      PhosphorIconsRegular.warningCircle,
                      size: AppIconSize.small.value,
                      color: colors.hpDebt,
                    ),
                    const SizedBox(width: AppSpacing.s2),
                    Expanded(
                      child: Text(
                        refusal,
                        style: AppTypography.body.copyWith(
                          color: colors.inkPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.s6),
            PrimaryButton(
              key: CategorySheet.saveKey,
              label: l10n.categoriesSave,
              onPressed: _busy ? null : _save,
            ),
            if (category != null) ...[
              const SizedBox(height: AppSpacing.s2),
              if (category.isArchived)
                SecondaryButton(
                  key: CategorySheet.restoreKey,
                  label: l10n.categoriesRestore,
                  onPressed: _busy
                      ? null
                      : () => _run(() => _notifier.restore(category.id)),
                )
              else
                SecondaryButton(
                  key: CategorySheet.archiveKey,
                  label: l10n.categoriesArchive,
                  onPressed: _busy
                      ? null
                      : () => _run(() => _notifier.archive(category.id)),
                ),
              if (deletable) ...[
                const SizedBox(height: AppSpacing.s2),
                SecondaryButton(
                  key: CategorySheet.deleteKey,
                  label: l10n.categoriesDelete,
                  onPressed: _busy ? null : () => _delete(category),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

/// A `label-caps` heading above a grid.
class _GroupLabel extends StatelessWidget {
  const _GroupLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(
      text.toUpperCase(),
      style: AppTypography.labelCaps.copyWith(
        color: context.colors.inkSecondary,
      ),
    ),
  );
}

/// One icon choice, 48dp. The selected one shows the Fill glyph in the
/// chosen color inside an ember ring.
class _IconCell extends StatelessWidget {
  const _IconCell({
    super.key,
    required this.icon,
    required this.label,
    required this.selected,
    required this.tint,
    required this.onTap,
  });

  final CategoryIconPair icon;
  final String label;
  final bool selected;
  final Color tint;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: SizedBox.square(
        dimension: AppSpacing.touchMin,
        child: Material(
          color: colors.surfaceRaised2,
          shape: CircleBorder(
            side: selected
                ? BorderSide(color: colors.ember, width: 2)
                : BorderSide.none,
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Center(
              child: Icon(
                selected ? icon.fill : icon.regular,
                size: AppIconSize.medium.value,
                color: selected ? tint : colors.inkSecondary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One color choice: a 48dp target around a color disc. The selected one
/// gets an ember ring and a check.
class _SwatchCell extends StatelessWidget {
  const _SwatchCell({
    super.key,
    required this.color,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  /// Diameter of the color disc inside the target.
  static const double discSize = 32;

  final Color color;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: SizedBox.square(
        dimension: AppSpacing.touchMin,
        child: Material(
          type: MaterialType.transparency,
          shape: CircleBorder(
            side: selected
                ? BorderSide(color: colors.ember, width: 2)
                : BorderSide.none,
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Center(
              child: SizedBox.square(
                dimension: discSize,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                  ),
                  child: selected
                      ? Icon(
                          PhosphorIconsRegular.check,
                          size: AppIconSize.small.value,
                          color: colors.surfaceRaised,
                        )
                      : null,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
