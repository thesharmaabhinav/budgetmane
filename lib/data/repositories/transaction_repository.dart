import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../domain/errors/model/domain_error.dart';
import '../../domain/ledger/model/transaction.dart';
import '../../domain/ledger/model/transaction_direction.dart';
import '../../domain/ledger/model/transaction_origin.dart';
import '../../domain/ledger/model/transaction_status.dart';
import '../../domain/money/model/money.dart';
import '../db/app_database.dart';
import '../errors/data_error.dart';

/// The only writer of the `transactions` table (AD-3). Epic 1 owns the
/// manual-entry path; the import paths come with Epic 3.
///
/// Invalid entries are refused by the [Transaction] constructor with a typed
/// `DomainError`; storage failures are [DataError]s.
class TransactionRepository {
  TransactionRepository(this._db, this._uuid);

  final AppDatabase _db;
  final Uuid _uuid;

  /// The latest [limit] transactions: newest `occurredAt` first, then newest
  /// `createdAt`.
  Stream<List<Transaction>> watchRecent(int limit) =>
      (_db.select(_db.transactions)
            ..orderBy([
              (t) => OrderingTerm.desc(t.occurredAt),
              (t) => OrderingTerm.desc(t.createdAt),
              (t) => OrderingTerm.desc(t.id),
            ])
            ..limit(limit))
          .watch()
          .map((rows) => [for (final r in rows) _toModel(r)]);

  /// Adds a manual entry and returns it: a UUID v4 id, `origin` and `status`
  /// `manual`, no `sourceHash`, and [merchant] trimmed.
  ///
  /// Throws the [Transaction] constructor's `DomainError`s, and a
  /// [DataError] when the write fails (for example an unknown
  /// [categoryId]).
  Future<Transaction> addManual({
    required TransactionDirection direction,
    required Money amount,
    Money? converted,
    required String merchant,
    required String categoryId,
    required int occurredAt,
    required int createdAtUtcMs,
  }) => _guard(() async {
    final transaction = Transaction(
      id: _uuid.v4(),
      direction: direction,
      amount: amount,
      converted: converted,
      merchant: merchant.trim(),
      categoryId: categoryId,
      occurredAt: occurredAt,
      createdAt: createdAtUtcMs,
      origin: TransactionOrigin.manual,
      status: TransactionStatus.manual,
    );
    await _db.into(_db.transactions).insert(_toCompanion(transaction));
    return transaction;
  });

  static TransactionsCompanion _toCompanion(Transaction t) =>
      TransactionsCompanion.insert(
        id: t.id,
        direction: t.direction.name,
        amountMinor: t.amount.amountMinor,
        currency: t.amount.currency,
        convertedAmountMinor: Value(t.converted?.amountMinor),
        convertedCurrency: Value(t.converted?.currency),
        merchant: t.merchant,
        categoryId: t.categoryId,
        occurredAt: t.occurredAt,
        createdAt: t.createdAt,
        origin: t.origin.name,
        status: t.status.name,
        sourceHash: Value(t.sourceHash),
        rawBody: Value(t.rawBody),
        sender: Value(t.sender),
        senderKey: Value(t.senderKey),
      );

  static Transaction _toModel(TransactionRow r) {
    final convertedMinor = r.convertedAmountMinor;
    final convertedCurrency = r.convertedCurrency;
    return Transaction(
      id: r.id,
      direction: TransactionDirection.values.byName(r.direction),
      amount: Money(r.amountMinor, r.currency),
      converted: convertedMinor != null && convertedCurrency != null
          ? Money(convertedMinor, convertedCurrency)
          : null,
      merchant: r.merchant,
      categoryId: r.categoryId,
      occurredAt: r.occurredAt,
      createdAt: r.createdAt,
      origin: TransactionOrigin.values.byName(r.origin),
      status: TransactionStatus.values.byName(r.status),
      sourceHash: r.sourceHash,
      rawBody: r.rawBody,
      sender: r.sender,
      senderKey: r.senderKey,
    );
  }

  /// Runs [body], rethrowing storage exceptions as [DataError]. Dart
  /// [Error]s (bugs) pass through unwrapped.
  Future<T> _guard<T>(Future<T> Function() body) async {
    try {
      return await body();
    } on DomainError {
      rethrow;
    } on DataError {
      rethrow;
    } on Exception catch (error, stackTrace) {
      throw DataError(error, stackTrace);
    }
  }
}
