import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../data/repositories/transaction_repository.dart';
import '../../domain/errors/model/domain_error.dart';
import '../../domain/errors/model/empty_merchant_error.dart';
import '../../domain/errors/model/invalid_amount_error.dart';
import '../../domain/errors/model/invalid_converted_amount_error.dart';
import '../../domain/errors/model/too_many_decimals_error.dart';
import '../../domain/ledger/model/transaction.dart';
import '../../domain/ledger/model/transaction_direction.dart';
import '../../domain/money/model/money.dart';
import '../../domain/money/rules/convert.dart';
import '../../domain/money/rules/parse_money.dart';
import '../../domain/time/rules/local_time.dart';
import '../../domain/time/rules/occurred_at.dart';
import '../clock_provider.dart';
import '../database_provider.dart';
import '../settings/settings_provider.dart';

/// How many rows Home's recent list shows.
const int kRecentTransactionLimit = 5;

/// The [TransactionRepository] over [databaseProvider].
final transactionRepositoryProvider = Provider<TransactionRepository>(
  (ref) => TransactionRepository(ref.watch(databaseProvider), const Uuid()),
);

/// A transaction with its `occurredAt` as a local wall-clock [DateTime], for
/// `DateFormat`. Only the date and time fields of [localOccurredAt] are
/// meaningful; its instant is not `occurredAt`.
class TransactionListItem {
  const TransactionListItem(this.transaction, this.localOccurredAt);

  final Transaction transaction;
  final DateTime localOccurredAt;
}

/// The latest [kRecentTransactionLimit] transactions, newest first.
final recentTransactionsProvider = StreamProvider<List<TransactionListItem>>((
  ref,
) {
  final clock = ref.watch(clockProvider);
  return ref
      .watch(transactionRepositoryProvider)
      .watchRecent(kRecentTransactionLimit)
      .map(
        (list) => [
          for (final t in list)
            TransactionListItem(t, localWallClock(t.occurredAt, clock)),
        ],
      );
});

/// How the user gives the converted amount of a foreign-currency entry.
enum ConvertedEntryMode {
  /// A rate: 1 unit of the entry's currency = ? units of the default.
  rate,

  /// The amount charged in the default currency.
  charged,
}

/// Thrown by [TransactionsNotifier.add] when the entry is refused; each
/// field holds the `DomainError` for that field, or null when it is fine.
/// Nothing is written.
final class TransactionInputError implements Exception {
  const TransactionInputError({
    this.amount,
    this.converted,
    this.merchant,
    this.categoryMissing = false,
  });

  /// `InvalidAmountError`, `TooManyDecimalsError` or `InvalidCurrencyError`.
  final DomainError? amount;

  /// `InvalidRateError`, `InvalidConvertedAmountError`, or a parse error of
  /// the charged amount.
  final DomainError? converted;

  /// `EmptyMerchantError`.
  final DomainError? merchant;

  /// No category was picked.
  final bool categoryMissing;

  bool get isEmpty =>
      amount == null &&
      converted == null &&
      merchant == null &&
      !categoryMissing;

  @override
  String toString() =>
      'TransactionInputError(amount: $amount, converted: $converted, '
      'merchant: $merchant, categoryMissing: $categoryMissing)';
}

/// Runs the transaction commands. The UI writes transactions only through
/// it.
final transactionsProvider = NotifierProvider<TransactionsNotifier, void>(
  TransactionsNotifier.new,
);

class TransactionsNotifier extends Notifier<void> {
  @override
  void build() {}

  /// Today's local date by [clockProvider], at local midnight as a local
  /// [DateTime]: the default and the last selectable date of the picker.
  DateTime today() {
    final clock = ref.read(clockProvider);
    final wall = localWallClock(clock.nowUtcMs(), clock);
    return DateTime(wall.year, wall.month, wall.day);
  }

  /// Adds a manual entry dated the local day of [date] (only its year,
  /// month and day are read) and returns it.
  ///
  /// [amountText] is parsed exactly in [currency]. When [currency] differs
  /// from the default currency, [convertedText] is required: a rate or the
  /// charged amount in the default currency, per [convertedMode]; only the
  /// resulting `Money` is stored.
  ///
  /// Throws a [TransactionInputError] listing every refused field, and a
  /// `DataError` when the write fails. Either way nothing is written.
  Future<Transaction> add({
    required TransactionDirection direction,
    required String amountText,
    required String currency,
    required String merchant,
    required String? categoryId,
    required DateTime date,
    ConvertedEntryMode convertedMode = ConvertedEntryMode.rate,
    String convertedText = '',
  }) async {
    final defaultCurrency = ref.read(settingsProvider).defaultCurrency;
    final clock = ref.read(clockProvider);

    Money? amount;
    DomainError? amountError;
    try {
      amount = parseMoney(amountText, currency);
    } on DomainError catch (e) {
      amountError = e;
    }

    Money? converted;
    DomainError? convertedError;
    if (currency != defaultCurrency) {
      try {
        converted = switch (convertedMode) {
          ConvertedEntryMode.rate when amount != null => convert(
            amount,
            convertedText.trim(),
            defaultCurrency,
          ),
          ConvertedEntryMode.rate => null,
          ConvertedEntryMode.charged => parseMoney(
            convertedText,
            defaultCurrency,
          ),
        };
        if (converted != null && converted.amountMinor <= 0) {
          throw const InvalidConvertedAmountError('rounds to 0');
        }
      } on DomainError catch (e) {
        convertedError = e;
        converted = null;
      }
    }

    DomainError? merchantError;
    try {
      Transaction.checkMerchant(merchant);
    } on EmptyMerchantError catch (e) {
      merchantError = e;
    }

    final input = TransactionInputError(
      amount: amountError,
      converted: convertedError,
      merchant: merchantError,
      categoryMissing: categoryId == null,
    );
    if (!input.isEmpty) throw input;

    try {
      return await ref
          .read(transactionRepositoryProvider)
          .addManual(
            direction: direction,
            amount: amount!,
            converted: converted,
            merchant: merchant,
            categoryId: categoryId!,
            occurredAt: occurredAtFor(date.year, date.month, date.day, clock),
            createdAtUtcMs: clock.nowUtcMs(),
          );
    } on InvalidAmountError catch (e) {
      throw TransactionInputError(amount: e);
    } on TooManyDecimalsError catch (e) {
      throw TransactionInputError(amount: e);
    } on InvalidConvertedAmountError catch (e) {
      throw TransactionInputError(converted: e);
    } on EmptyMerchantError catch (e) {
      throw TransactionInputError(merchant: e);
    }
  }
}
