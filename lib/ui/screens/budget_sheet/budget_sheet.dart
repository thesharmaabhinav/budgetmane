import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../domain/errors/model/domain_error.dart';
import '../../../domain/errors/model/too_many_decimals_error.dart';
import '../../../domain/money/model/iso4217.dart';
import '../../../l10n/app_localizations.dart';
import '../../../state/budget/budgets_provider.dart';
import '../../../state/settings/settings_provider.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_tokens.dart';
import '../../theme/app_typography.dart';
import '../../widgets/buttons/primary_button.dart';
import '../../widgets/sheets/app_sheet.dart';
import '../settings/currency_sheet.dart';
import '../settings/settings_sheet_parts.dart';
import '../transaction_sheet/transaction_sheet_parts.dart';

/// Opens the sheet that creates a budget. Completes with `true` once one is
/// created, or `null` when dismissed.
Future<bool?> showBudgetSheet(BuildContext context) => showAppSheet<bool>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) => const BudgetSheet(),
);

/// A category picker (unarchived categories without an active budget), the
/// currency (the default currency to start), the limit and the carry
/// toggle, then Create budget.
///
/// Validation runs on save through `BudgetsNotifier.create`: each refusal
/// shows under its field, and a storage refusal or failure shows above the
/// button; either way the sheet stays open. A created budget closes it.
class BudgetSheet extends ConsumerStatefulWidget {
  const BudgetSheet({super.key});

  /// Keys, for tests.
  static const Key limitFieldKey = ValueKey('budgetLimit');
  static const Key currencyKey = ValueKey('budgetCurrency');
  static const Key carryKey = ValueKey('budgetCarry');
  static const Key categoryErrorKey = ValueKey('budgetCategoryError');
  static const Key noCategoriesKey = ValueKey('budgetNoCategories');
  static const Key saveFailedKey = ValueKey('budgetSaveFailed');
  static const Key saveKey = ValueKey('budgetSave');
  static Key categoryKey(String id) => ValueKey('budgetCategory$id');

  @override
  ConsumerState<BudgetSheet> createState() => _BudgetSheetState();
}

class _BudgetSheetState extends ConsumerState<BudgetSheet> {
  final _limit = TextEditingController();
  late String _currency = ref.read(settingsProvider).defaultCurrency;
  String? _categoryId;
  bool _carry = false;

  String? _limitError;
  bool _categoryMissing = false;
  bool _saveFailed = false;
  bool _busy = false;

  @override
  void dispose() {
    _limit.dispose();
    super.dispose();
  }

  Future<void> _pickCurrency() async {
    final l10n = AppLocalizations.of(context);
    final code = await showCurrencySheet(
      context,
      current: _currency,
      title: l10n.budgetCurrency,
    );
    if (code == null || !mounted || code == _currency) return;
    setState(() {
      _currency = code;
      _limitError = null;
    });
  }

  /// The picked category while the picker still offers it; a category that
  /// got a budget or was archived meanwhile drops out of the choice.
  String? _selectedId() {
    final offered = ref.read(budgetableCategoriesProvider).value;
    final picked = offered?.any((c) => c.id == _categoryId) ?? false;
    return picked ? _categoryId : null;
  }

  String _limitMessage(AppLocalizations l10n, DomainError error) =>
      switch (error) {
        TooManyDecimalsError(:final currency) =>
          l10n.budgetLimitTooManyDecimals(
            currency,
            Iso4217.minorUnits(currency) ?? 0,
          ),
        _ => l10n.budgetLimitInvalid,
      };

  Future<void> _save() async {
    if (_busy) return;
    final l10n = AppLocalizations.of(context);
    setState(() {
      _busy = true;
      _limitError = null;
      _categoryMissing = false;
      _saveFailed = false;
    });
    try {
      await ref
          .read(budgetsProvider.notifier)
          .create(
            categoryId: _selectedId(),
            amountText: _limit.text,
            currency: _currency,
            carryPenalty: _carry,
          );
      if (mounted) Navigator.of(context).pop(true);
    } on BudgetInputError catch (error) {
      if (!mounted) return;
      final limit = error.limit;
      setState(() {
        _busy = false;
        _limitError = limit == null ? null : _limitMessage(l10n, limit);
        _categoryMissing = error.categoryMissing;
      });
    } on Exception {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _saveFailed = true;
      });
    } finally {
      // An Error (a bug) still propagates, but Create stays usable.
      if (mounted && _busy) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final categories = ref.watch(budgetableCategoriesProvider).value;
    final selectedId = _selectedId();
    final currencyName = l10n.settingsCurrencyName(_currency);

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: settingsSheetPadding(context),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SettingsSheetTitle(l10n.budgetNew),
            const SizedBox(height: AppSpacing.s4),
            TransactionGroupLabel(l10n.budgetCategory),
            const SizedBox(height: AppSpacing.s2),
            if (categories != null && categories.isEmpty)
              Text(
                l10n.budgetAllBudgeted,
                key: BudgetSheet.noCategoriesKey,
                style: AppTypography.body.copyWith(color: colors.inkSecondary),
              )
            else
              Wrap(
                spacing: AppSpacing.s2,
                runSpacing: AppSpacing.s2,
                children: [
                  for (final c in categories ?? const [])
                    TransactionCategoryChip(
                      key: BudgetSheet.categoryKey(c.id),
                      category: c,
                      selected: c.id == selectedId,
                      onTap: () => setState(() {
                        _categoryId = c.id;
                        _categoryMissing = false;
                      }),
                    ),
                ],
              ),
            if (_categoryMissing)
              TransactionFieldError(
                l10n.budgetCategoryEmpty,
                key: BudgetSheet.categoryErrorKey,
              ),
            const SizedBox(height: AppSpacing.s5),
            TransactionPickerField(
              key: BudgetSheet.currencyKey,
              icon: PhosphorIconsRegular.coins,
              label: l10n.budgetCurrency,
              value: l10n.budgetCurrencyValue(_currency, currencyName),
              semanticLabel: l10n.budgetCurrencySemantics(
                _currency,
                currencyName,
              ),
              onTap: _pickCurrency,
            ),
            const SizedBox(height: AppSpacing.s3),
            TextField(
              key: BudgetSheet.limitFieldKey,
              controller: _limit,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              textInputAction: TextInputAction.done,
              style: AppTypography.moneyRow.copyWith(color: colors.inkPrimary),
              decoration: transactionFieldDecoration(
                context,
                label: l10n.budgetLimit,
                error: _limitError,
              ),
            ),
            const SizedBox(height: AppSpacing.s3),
            _CarryToggle(
              key: BudgetSheet.carryKey,
              value: _carry,
              onChanged: (v) => setState(() => _carry = v),
            ),
            if (_saveFailed)
              TransactionFailure(
                l10n.budgetSaveFailed,
                key: BudgetSheet.saveFailedKey,
              ),
            const SizedBox(height: AppSpacing.s6),
            PrimaryButton(
              key: BudgetSheet.saveKey,
              label: l10n.budgetSave,
              onPressed: _busy ? null : _save,
            ),
          ],
        ),
      ),
    );
  }
}

/// The carry switch with its label and the `budgetCarryHint` beneath, read
/// by TalkBack as one toggle.
class _CarryToggle extends StatelessWidget {
  const _CarryToggle({super.key, required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    return MergeSemantics(
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: () => onChanged(!value),
          borderRadius: BorderRadius.circular(AppRadius.md),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: AppSpacing.touchMin),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.s2),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.budgetCarry,
                          style: AppTypography.body.copyWith(
                            color: colors.inkPrimary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.s1 / 2),
                        Text(
                          l10n.budgetCarryHint,
                          style: AppTypography.meta.copyWith(
                            color: colors.inkSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpacing.s3),
                  Switch(
                    value: value,
                    onChanged: onChanged,
                    activeThumbColor: colors.onEmber,
                    activeTrackColor: colors.ember,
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
