import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/errors/data_error.dart';
import '../../data/repositories/transaction_repository.dart';
import '../../domain/errors/model/domain_error.dart';
import '../../domain/ledger/model/transaction.dart';
import '../../domain/ledger/model/transaction_direction.dart';
import '../../domain/ledger/model/transaction_status.dart';
import '../../domain/ledger/rules/merchant_key.dart';
import '../../domain/money/model/money.dart';
import '../../domain/parsing/model/banks.dart';
import '../database_provider.dart';
import '../merchant_rules/merchant_rules_provider.dart';
import '../transactions/transactions_provider.dart';

/// The [RecategorizeCommand].
final recategorizeCommandProvider = Provider<RecategorizeCommand>(
  RecategorizeCommand.new,
);

/// Changes a review row's category and remembers the choice for its
/// merchant, in one `db.transaction` (AD-3: `transactions` and
/// `merchant_rules`).
///
/// When the row's merchant is learnable (`learnableMerchantKey`), the rule
/// for its key is upserted and every other row still in `review` with that
/// key moves to the same category. Otherwise only the row changes. Any
/// failure rolls everything back.
class RecategorizeCommand {
  RecategorizeCommand(this._ref);

  final Ref _ref;

  /// The review card's category chip: sets row [id]'s category to
  /// [categoryId] and leaves it in `review`, then learns.
  ///
  /// Throws a [DataError] when the row is missing or no longer in review,
  /// or a write fails; nothing is written then.
  Future<void> pick(String id, String categoryId) => _run(() async {
    final before = await _transactions.setCategory(id, categoryId);
    if (before.status != TransactionStatus.review) {
      throw DataError(StateError('Transaction $id is not in review'));
    }
    await _learn(before, categoryId, exceptId: id);
  });

  /// Save in the transaction sheet on the review row [original] when its
  /// category changed: `updateManual(approve: true)` with these fields,
  /// then learns from [original]'s merchant (the parsed one, which later
  /// imports carry). Returns the stored row.
  ///
  /// Throws the [Transaction] constructor's `DomainError`s and
  /// [DataError]s; either way nothing is written.
  Future<Transaction> approveEdit(
    Transaction original, {
    required TransactionDirection direction,
    required Money amount,
    Money? converted,
    required String merchant,
    required String categoryId,
    required int occurredAt,
  }) => _run(() async {
    final updated = await _transactions.updateManual(
      original.id,
      direction: direction,
      amount: amount,
      converted: converted,
      merchant: merchant,
      categoryId: categoryId,
      occurredAt: occurredAt,
      approve: true,
    );
    await _learn(original, categoryId, exceptId: original.id);
    return updated;
  });

  Future<void> _learn(
    Transaction source,
    String categoryId, {
    required String exceptId,
  }) async {
    final key = learnableMerchantKey(source, banks);
    if (key == null) return;
    await _ref
        .read(merchantRuleRepositoryProvider)
        .upsert(
          merchantKey: key,
          merchant: source.merchant,
          categoryId: categoryId,
        );
    final waiting = reviewIdsForMerchant(
      await _transactions.getReview(),
      key,
      exceptId: exceptId,
    );
    await _transactions.setCategoryForReview(waiting, categoryId);
  }

  TransactionRepository get _transactions =>
      _ref.read(transactionRepositoryProvider);

  /// Runs [body] in one `db.transaction`. `DomainError`s and [DataError]s
  /// pass through; any other exception becomes a [DataError].
  Future<T> _run<T>(Future<T> Function() body) async {
    try {
      return await _ref.read(databaseProvider).transaction(body);
    } on DomainError {
      rethrow;
    } on DataError {
      rethrow;
    } on Exception catch (error, stackTrace) {
      throw DataError(error, stackTrace);
    }
  }
}
