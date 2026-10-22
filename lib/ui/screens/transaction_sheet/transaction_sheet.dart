import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../domain/errors/model/domain_error.dart';
import '../../../domain/errors/model/too_many_decimals_error.dart';
import '../../../domain/ledger/model/category.dart';
import '../../../domain/ledger/model/transaction.dart';
import '../../../domain/ledger/model/transaction_direction.dart';
import '../../../domain/ledger/model/transaction_origin.dart';
import '../../../domain/ledger/model/transaction_status.dart';
import '../../../domain/money/model/iso4217.dart';
import '../../../l10n/app_localizations.dart';
import '../../../state/categories/categories_provider.dart';
import '../../../state/settings/settings_provider.dart';
import '../../../state/transactions/transactions_provider.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_tokens.dart';
import '../../theme/app_typography.dart';
import '../../widgets/buttons/primary_button.dart';
import '../../widgets/buttons/secondary_button.dart';
import '../../widgets/raw_sms_block.dart';
import '../../widgets/sheets/app_sheet.dart';
import '../settings/currency_sheet.dart';
import '../settings/settings_sheet_parts.dart';
import 'transaction_sheet_parts.dart';

/// How the transaction sheet closed, when it did not just get dismissed.
sealed class TransactionSheetOutcome {
  const TransactionSheetOutcome();
}

/// The entry was added or edited.
final class TransactionSaved extends TransactionSheetOutcome {
  const TransactionSaved();
}

/// The edited entry was deleted; [transaction] is what was stored, for Undo.
/// When it has a `sourceHash` it was kept as ignored instead, with no Undo.
final class TransactionDeleted extends TransactionSheetOutcome {
  const TransactionDeleted(this.transaction);

  final Transaction transaction;
}

/// Opens the sheet that adds a transaction, or edits [editing] when given.
/// Completes with the outcome, or `null` when dismissed.
Future<TransactionSheetOutcome?> showTransactionSheet(
  BuildContext context, {
  TransactionListItem? editing,
}) => showAppSheet<TransactionSheetOutcome>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) => TransactionSheet(editing: editing),
);

/// Direction, amount, currency, a converted amount for a foreign currency,
/// merchant, category and date, then Save.
///
/// Adding, it starts on Debit, the default currency, today and no category,
/// with focus on the amount. Editing, every field starts from [editing]
/// (a converted amount as the charged amount), nothing is focused, an
/// imported entry shows its original SMS, and Delete is offered on manual
/// entries and on imports not already ignored. Saving a review row approves
/// it. Validation runs on Save: each refusal
/// shows under its field and the sheet stays open with nothing written.
class TransactionSheet extends ConsumerStatefulWidget {
  const TransactionSheet({super.key, this.editing});

  /// The entry being edited, or null to add one.
  final TransactionListItem? editing;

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
  static const Key deleteKey = ValueKey('txDelete');
  static const Key deleteFailedKey = ValueKey('txDeleteFailed');
  static const Key rawLabelKey = ValueKey('txRawLabel');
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
  bool _deleteFailed = false;
  bool _busy = false;

  TransactionsNotifier get _notifier => ref.read(transactionsProvider.notifier);

  @override
  void initState() {
    super.initState();
    final editing = widget.editing;
    if (editing == null) return;
    final t = editing.transaction;
    final local = editing.localOccurredAt;
    _direction = t.direction;
    _currency = t.amount.currency;
    _amount.text = moneyInputText(t.amount);
    _merchant.text = t.merchant;
    _categoryId = t.categoryId;
    _date = DateTime(local.year, local.month, local.day);
    final converted = t.converted;
    if (converted != null &&
        converted.currency == ref.read(settingsProvider).defaultCurrency) {
      _mode = ConvertedEntryMode.charged;
      _converted.text = moneyInputText(converted);
    }
  }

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
      _deleteFailed = false;
    });
    try {
      final editing = widget.editing;
      if (editing == null) {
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
      } else {
        await _notifier.edit(
          editing.transaction,
          direction: _direction,
          amountText: _amount.text,
          currency: _currency,
          merchant: _merchant.text,
          categoryId: _categoryId,
          date: _date,
          convertedMode: _mode,
          convertedText: _converted.text,
        );
      }
      if (mounted) Navigator.of(context).pop(const TransactionSaved());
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

  /// Deletes the edited entry (an import is kept as ignored) and closes with
  /// [TransactionDeleted]; a failure keeps the sheet open with
  /// `ledgerDeleteFailed`.
  Future<void> _delete() async {
    final editing = widget.editing;
    if (_busy || editing == null) return;
    setState(() {
      _busy = true;
      _saveFailed = false;
      _deleteFailed = false;
    });
    try {
      final deleted = await _notifier.delete(editing.transaction.id);
      if (mounted) Navigator.of(context).pop(TransactionDeleted(deleted));
    } on Exception {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _deleteFailed = true;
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
    final editing = widget.editing;
    final categories = [
      ...?ref.watch(activeCategoriesProvider).value,
      // An edited entry's archived category stays visible and selected.
      if (editing != null)
        for (final Category c in ref.watch(categoriesProvider).value ?? [])
          if (c.isArchived && c.id == editing.transaction.categoryId) c,
    ];
    // Manual rows, and imports not already ignored (deleting an import
    // keeps it as ignored, the AD-9 tombstone).
    final canDelete =
        editing != null &&
        (editing.transaction.origin == TransactionOrigin.manual ||
            editing.transaction.status != TransactionStatus.ignored);
    final rawBody = editing?.transaction.rawBody;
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
            SettingsSheetTitle(
              editing == null ? l10n.ledgerSheetTitle : l10n.ledgerEditTitle,
            ),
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
              autofocus: editing == null,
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
            if (rawBody != null) ...[
              const SizedBox(height: AppSpacing.s5),
              Text(
                l10n.smsRawLabel,
                key: TransactionSheet.rawLabelKey,
                style: AppTypography.labelCaps.copyWith(
                  color: colors.inkSecondary,
                ),
              ),
              const SizedBox(height: AppSpacing.s2),
              RawSmsBlock(body: rawBody),
            ],
            if (_saveFailed)
              TransactionFailure(
                l10n.ledgerSaveFailed,
                key: TransactionSheet.saveFailedKey,
              ),
            if (_deleteFailed)
              TransactionFailure(
                l10n.ledgerDeleteFailed,
                key: TransactionSheet.deleteFailedKey,
              ),
            const SizedBox(height: AppSpacing.s6),
            PrimaryButton(
              key: TransactionSheet.saveKey,
              label: l10n.ledgerSave,
              onPressed: _busy ? null : _save,
            ),
            if (canDelete) ...[
              const SizedBox(height: AppSpacing.s3),
              SecondaryButton(
                key: TransactionSheet.deleteKey,
                label: l10n.ledgerDelete,
                foregroundColor: colors.debit,
                onPressed: _busy ? null : _delete,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
