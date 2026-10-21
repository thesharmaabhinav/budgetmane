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

  /// The ledger order: newest `occurredAt` first, then newest `createdAt`,
  /// then id.
  static final List<OrderClauseGenerator<$TransactionsTable>> _newestFirst = [
    (t) => OrderingTerm.desc(t.occurredAt),
    (t) => OrderingTerm.desc(t.createdAt),
    (t) => OrderingTerm.desc(t.id),
  ];

  /// The latest [limit] transactions, newest first (see [watchAll]).
  Stream<List<Transaction>> watchRecent(int limit) =>
      (_db.select(_db.transactions)
            ..orderBy(_newestFirst)
            ..limit(limit))
          .watch()
          .map((rows) => [for (final r in rows) _toModel(r)]);

  /// Every transaction: newest `occurredAt` first, then newest `createdAt`,
  /// then id.
  Stream<List<Transaction>> watchAll() =>
      (_db.select(_db.transactions)..orderBy(_newestFirst)).watch().map(
        (rows) => [for (final r in rows) _toModel(r)],
      );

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

  /// Edits the transaction [id] and returns it as stored. Only `direction`,
  /// `amount`, `converted`, `merchant` (trimmed), `categoryId` and
  /// `occurredAt` are written; `id`, `createdAt`, `capturedAt`, `origin`,
  /// `status` and the import fields keep their stored values.
  ///
  /// The merged entry is validated by the [Transaction] constructor first, so
  /// its `DomainError`s write nothing. Throws a [DataError] when no row has
  /// [id] or the write fails.
  Future<Transaction> updateManual(
    String id, {
    required TransactionDirection direction,
    required Money amount,
    Money? converted,
    required String merchant,
    required String categoryId,
    required int occurredAt,
  }) => _guard(
    () => _db.transaction(() async {
      final existing = _toModel(await _rowById(id));
      final updated = Transaction(
        id: existing.id,
        direction: direction,
        amount: amount,
        converted: converted,
        merchant: merchant.trim(),
        categoryId: categoryId,
        occurredAt: occurredAt,
        createdAt: existing.createdAt,
        capturedAt: existing.capturedAt,
        origin: existing.origin,
        status: existing.status,
        sourceHash: existing.sourceHash,
        rawBody: existing.rawBody,
        sender: existing.sender,
        senderKey: existing.senderKey,
      );
      await (_db.update(_db.transactions)..where((t) => t.id.equals(id))).write(
        TransactionsCompanion(
          direction: Value(updated.direction.name),
          amountMinor: Value(updated.amount.amountMinor),
          currency: Value(updated.amount.currency),
          convertedAmountMinor: Value(updated.converted?.amountMinor),
          convertedCurrency: Value(updated.converted?.currency),
          merchant: Value(updated.merchant),
          categoryId: Value(updated.categoryId),
          occurredAt: Value(updated.occurredAt),
        ),
      );
      return updated;
    }),
  );

  /// Deletes the transaction [id] and returns it as it was stored, so
  /// [restore] can put it back. Throws a [DataError] when no row has [id] or
  /// the write fails.
  Future<Transaction> delete(String id) => _guard(
    () => _db.transaction(() async {
      final existing = _toModel(await _rowById(id));
      await (_db.delete(_db.transactions)..where((t) => t.id.equals(id))).go();
      return existing;
    }),
  );

  /// Re-inserts [transaction] exactly as given (same id, `createdAt` and
  /// every other field): the Undo of [delete]. Throws a [DataError] when the
  /// write fails, for example when the id is already stored.
  Future<void> restore(Transaction transaction) => _guard(() async {
    await _db.into(_db.transactions).insert(_toCompanion(transaction));
  });

  /// The row [id], or a [DataError] when there is none.
  Future<TransactionRow> _rowById(String id) async {
    final row = await (_db.select(
      _db.transactions,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    if (row == null) throw DataError(StateError('No transaction $id'));
    return row;
  }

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
        capturedAt: Value(t.capturedAt),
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
      capturedAt: r.capturedAt,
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
