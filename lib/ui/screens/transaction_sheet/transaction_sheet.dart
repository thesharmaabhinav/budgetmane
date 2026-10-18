import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../domain/errors/model/domain_error.dart';
import '../../../domain/errors/model/too_many_decimals_error.dart';
import '../../../domain/ledger/model/transaction_direction.dart';
import '../../../domain/money/model/iso4217.dart';
import '../../../l10n/app_localizations.dart';
import '../../../state/categories/categories_provider.dart';
import '../../../state/settings/settings_provider.dart';
import '../../../state/transactions/transactions_provider.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_tokens.dart';
import '../../theme/app_typography.dart';
import '../../widgets/buttons/primary_button.dart';
import '../../widgets/sheets/app_sheet.dart';
import '../settings/currency_sheet.dart';
import '../settings/settings_sheet_parts.dart';
import 'transaction_sheet_parts.dart';

/// Opens the sheet that adds a transaction. Completes with `true` once one
/// is saved, or `null` when dismissed.
Future<bool?> showTransactionSheet(BuildContext context) => showAppSheet<bool>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) => const TransactionSheet(),
);

/// Direction, amount, currency, a converted amount for a foreign currency,
/// merchant, category and date, then Save.
///
/// It starts on Debit, the default currency, today and no category, with
/// focus on the amount. Validation runs on Save: each refusal shows under
/// its field and the sheet stays open with nothing written.
class TransactionSheet extends ConsumerStatefulWidget {
  const TransactionSheet({super.key});

  /// Keys, for tests.
  static const Key debitKey = ValueKey('txDebit');
  static const Key creditKey = ValueKey('txCredit');
  static const Key amountFieldKey = ValueKey('txAmount');
  static const Key currencyKey = ValueKey('txCurrency');
  static const Key convertedGroupKey = ValueKey('txConverted');
  static const Key rateModeKey = ValueKey('txRateMode');
  static const Key chargedModeKey = ValueKey('txChargedMode');
  static const Key convertedFieldKey = ValueKey('txConvertedField');
  static const Key merchantFieldKey = ValueKey('txMerchant');
  static const Key categoryErrorKey = ValueKey('txCategoryError');
  static const Key dateKey = ValueKey('txDate');
  static const Key saveFailedKey = ValueKey('txSaveFailed');
  static const Key saveKey = ValueKey('txSave');
  static Key categoryKey(String id) => ValueKey('txCategory$id');

  @override
  ConsumerState<TransactionSheet> createState() => _TransactionSheetState();
}

class _TransactionSheetState extends ConsumerState<TransactionSheet> {
  final _amount = TextEditingController();
  final _converted = TextEditingController();
  final _merchant = TextEditingController();

  TransactionDirection _direction = TransactionDirection.debit;
  late String _currency = ref.read(settingsProvider).defaultCurrency;
  ConvertedEntryMode _mode = ConvertedEntryMode.rate;
  String? _categoryId;
  late DateTime _date = _notifier.today();

  String? _amountError;
  String? _convertedError;
  String? _merchantError;
  bool _categoryMissing = false;
  bool _saveFailed = false;
  bool _busy = false;

  TransactionsNotifier get _notifier => ref.read(transactionsProvider.notifier);

  @override
  void dispose() {
    _amount.dispose();
    _converted.dispose();
    _merchant.dispose();
    super.dispose();
  }

  Future<void> _pickCurrency() async {
    final l10n = AppLocalizations.of(context);
    final code = await showCurrencySheet(
      context,
      current: _currency,
      title: l10n.ledgerCurrency,
    );
    if (code == null || !mounted || code == _currency) return;
    setState(() {
      _currency = code;
      _convertedError = null;
      _converted.clear();
      _mode = ConvertedEntryMode.rate;
    });
  }

  Future<void> _pickDate() async {
    final today = _notifier.today();
    final picked = await showDatePicker(
      context: context,
      initialDate: _date.isAfter(today) ? today : _date,
      firstDate: DateTime(today.year - 100),
      lastDate: today,
      currentDate: today,
    );
    if (picked == null || !mounted) return;
    setState(() => _date = picked);
  }

  String _amountMessage(AppLocalizations l10n, DomainError error) =>
      switch (error) {
        TooManyDecimalsError(:final currency) =>
          l10n.ledgerAmountTooManyDecimals(
            currency,
            Iso4217.minorUnits(currency) ?? 0,
          ),
        _ => l10n.ledgerAmountInvalid,
      };

  Future<void> _save() async {
    if (_busy) return;
    final l10n = AppLocalizations.of(context);
    setState(() {
      _busy = true;
      _amountError = null;
      _convertedError = null;
      _merchantError = null;
      _categoryMissing = false;
      _saveFailed = false;
    });
    try {
      await _notifier.add(
        direction: _direction,
        amountText: _amount.text,
        currency: _currency,
        merchant: _merchant.text,
        categoryId: _categoryId,
        date: _date,
        convertedMode: _mode,
        convertedText: _converted.text,
      );
      if (mounted) Navigator.of(context).pop(true);
    } on TransactionInputError catch (error) {
      if (!mounted) return;
      final amount = error.amount;
      setState(() {
        _busy = false;
        _amountError = amount == null ? null : _amountMessage(l10n, amount);
        _convertedError = error.converted == null
            ? null
            : l10n.ledgerConvertedInvalid;
        _merchantError = error.merchant == null
            ? null
            : l10n.ledgerMerchantEmpty;
        _categoryMissing = error.categoryMissing;
      });
    } on Exception {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _saveFailed = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final defaultCurrency = ref.watch(
      settingsProvider.select((s) => s.defaultCurrency),
    );
    final foreign = _currency != defaultCurrency;
    final categories = ref.watch(activeCategoriesProvider).value ?? const [];
    final dateText = DateFormat.yMMMd(l10n.localeName).format(_date);
    final currencyName = l10n.settingsCurrencyName(_currency);

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: settingsSheetPadding(context),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SettingsSheetTitle(l10n.ledgerSheetTitle),
            const SizedBox(height: AppSpacing.s4),
            TransactionSegments<TransactionDirection>(
              options: [
                (
                  value: TransactionDirection.debit,
                  label: l10n.ledgerDebit,
                  key: TransactionSheet.debitKey,
                ),
                (
                  value: TransactionDirection.credit,
                  label: l10n.ledgerCredit,
                  key: TransactionSheet.creditKey,
                ),
              ],
              selected: _direction,
              onSelect: (d) => setState(() => _direction = d),
            ),
            const SizedBox(height: AppSpacing.s4),
            TextField(
              key: TransactionSheet.amountFieldKey,
              controller: _amount,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              textInputAction: TextInputAction.next,
              style: AppTypography.moneyRow.copyWith(color: colors.inkPrimary),
              decoration: transactionFieldDecoration(
                context,
                label: l10n.ledgerAmount,
                error: _amountError,
              ),
            ),
            const SizedBox(height: AppSpacing.s3),
            TransactionPickerField(
              key: TransactionSheet.currencyKey,
              icon: PhosphorIconsRegular.coins,
              label: l10n.ledgerCurrency,
              value: '$_currency  $currencyName',
              semanticLabel: l10n.ledgerCurrencySemantics(
                _currency,
                currencyName,
              ),
              onTap: _pickCurrency,
            ),
            if (foreign) ...[
              const SizedBox(height: AppSpacing.s5),
              Column(
                key: TransactionSheet.convertedGroupKey,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TransactionGroupLabel(l10n.ledgerConverted),
                  const SizedBox(height: AppSpacing.s2),
                  TransactionSegments<ConvertedEntryMode>(
                    options: [
                      (
                        value: ConvertedEntryMode.rate,
                        label: l10n.ledgerEnterRate,
                        key: TransactionSheet.rateModeKey,
                      ),
                      (
                        value: ConvertedEntryMode.charged,
                        label: l10n.ledgerEnterCharged,
                        key: TransactionSheet.chargedModeKey,
                      ),
                    ],
                    selected: _mode,
                    onSelect: (m) => setState(() {
                      if (m != _mode) _converted.clear();
                      _mode = m;
                    }),
                  ),
                  const SizedBox(height: AppSpacing.s3),
                  TextField(
                    key: TransactionSheet.convertedFieldKey,
                    controller: _converted,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    textInputAction: TextInputAction.next,
                    style: AppTypography.moneyRow.copyWith(
                      color: colors.inkPrimary,
                    ),
                    decoration: transactionFieldDecoration(
                      context,
                      label: switch (_mode) {
                        ConvertedEntryMode.rate => l10n.ledgerRateHint(
                          _currency,
                          defaultCurrency,
                        ),
                        ConvertedEntryMode.charged => l10n.ledgerChargedHint(
                          defaultCurrency,
                        ),
                      },
                      error: _convertedError,
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: AppSpacing.s4),
            TextField(
              key: TransactionSheet.merchantFieldKey,
              controller: _merchant,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.done,
              style: AppTypography.body.copyWith(color: colors.inkPrimary),
              decoration: transactionFieldDecoration(
                context,
                label: l10n.ledgerMerchant,
                error: _merchantError,
              ),
            ),
            const SizedBox(height: AppSpacing.s5),
            TransactionGroupLabel(l10n.ledgerCategory),
            const SizedBox(height: AppSpacing.s2),
            Wrap(
              spacing: AppSpacing.s2,
              runSpacing: AppSpacing.s2,
              children: [
                for (final c in categories)
                  TransactionCategoryChip(
                    key: TransactionSheet.categoryKey(c.id),
                    category: c,
                    selected: c.id == _categoryId,
                    onTap: () => setState(() {
                      _categoryId = c.id;
                      _categoryMissing = false;
                    }),
                  ),
              ],
            ),
            if (_categoryMissing)
              TransactionFieldError(
                l10n.ledgerCategoryEmpty,
                key: TransactionSheet.categoryErrorKey,
              ),
            const SizedBox(height: AppSpacing.s5),
            TransactionPickerField(
              key: TransactionSheet.dateKey,
              icon: PhosphorIconsRegular.calendarBlank,
              label: l10n.ledgerDate,
              value: dateText,
              semanticLabel: l10n.ledgerDateSemantics(dateText),
              onTap: _pickDate,
            ),
            if (_saveFailed) ...[
              const SizedBox(height: AppSpacing.s4),
              Semantics(
                liveRegion: true,
                child: Row(
                  key: TransactionSheet.saveFailedKey,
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
                        l10n.ledgerSaveFailed,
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
              key: TransactionSheet.saveKey,
              label: l10n.ledgerSave,
              onPressed: _busy ? null : _save,
            ),
          ],
        ),
      ),
    );
  }
}
