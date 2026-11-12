import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../domain/errors/model/domain_error.dart';
import '../../domain/ledger/model/transaction.dart';
import '../../domain/ledger/model/transaction_direction.dart';
import '../../domain/ledger/model/transaction_origin.dart';
import '../../domain/ledger/model/transaction_status.dart';
import '../../domain/money/model/money.dart';
import '../../domain/parsing/model/sms_import.dart';
import '../../domain/parsing/rules/normalize_body.dart';
import '../../domain/parsing/rules/sender.dart';
import '../../domain/parsing/rules/source_hash.dart';
import '../db/app_database.dart';
import '../errors/data_error.dart';

/// The only writer of the `transactions` table (AD-3). Epic 1 owns the
/// manual-entry path; [importSms] is the only SMS import path (AD-9).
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

  /// The `review` rows, in ledger order (newest first, see [watchAll]).
  Stream<List<Transaction>> watchReview() =>
      (_db.select(_db.transactions)
            ..where((t) => t.status.equals(TransactionStatus.review.name))
            ..orderBy(_newestFirst))
          .watch()
          .map((rows) => [for (final r in rows) _toModel(r)]);

  /// The `review` rows now, in ledger order: a one-time read of
  /// [watchReview].
  Future<List<Transaction>> getReview() => _guard(() async {
    final rows =
        await (_db.select(_db.transactions)
              ..where((t) => t.status.equals(TransactionStatus.review.name))
              ..orderBy(_newestFirst))
            .get();
    return [for (final r in rows) _toModel(r)];
  });

  /// How many rows are `review`: a SQL `COUNT`, re-emitted on every change.
  Stream<int> watchReviewCount() {
    final count = _db.transactions.id.count();
    return (_db.selectOnly(_db.transactions)
          ..addColumns([count])
          ..where(
            _db.transactions.status.equals(TransactionStatus.review.name),
          ))
        .watchSingle()
        .map((row) => row.read(count) ?? 0);
  }

  /// Writes only the `status` of row [id] and returns the row as it was
  /// before, so the caller can put the old status back.
  ///
  /// Throws a [DataError] when no row has [id], and a
  /// `DataError(StateError)` when [id] is a non-imported (`origin` manual)
  /// row whose `status` is `manual` and [status] is anything else: manual
  /// entries have no review state. Either way nothing is written.
  Future<Transaction> setStatus(String id, TransactionStatus status) => _guard(
    () => _db.transaction(() async {
      final existing = _toModel(await _rowById(id));
      if (existing.origin == TransactionOrigin.manual &&
          existing.status == TransactionStatus.manual &&
          status != TransactionStatus.manual) {
        throw DataError(
          StateError('Manual transaction $id has no review state'),
        );
      }
      await (_db.update(_db.transactions)..where((t) => t.id.equals(id))).write(
        TransactionsCompanion(status: Value(status.name)),
      );
      return existing;
    }),
  );

  /// Writes only the `categoryId` of row [id] and returns the row as it was
  /// before. Throws a [DataError] when no row has [id] or the write fails
  /// (for example an unknown [categoryId]); either way nothing is written.
  Future<Transaction> setCategory(String id, String categoryId) => _guard(
    () => _db.transaction(() async {
      final existing = _toModel(await _rowById(id));
      await (_db.update(_db.transactions)..where((t) => t.id.equals(id))).write(
        TransactionsCompanion(categoryId: Value(categoryId)),
      );
      return existing;
    }),
  );

  /// Moves the rows [ids] that are still `review` to [categoryId], writing
  /// only `categoryId`, and returns how many moved. Rows in any other
  /// status, and unknown ids, are left alone. Throws a [DataError] when the
  /// write fails.
  Future<int> setCategoryForReview(Iterable<String> ids, String categoryId) =>
      _guard(() async {
        final list = ids.toList();
        if (list.isEmpty) return 0;
        return (_db.update(_db.transactions)..where(
              (t) =>
                  t.id.isIn(list) &
                  t.status.equals(TransactionStatus.review.name),
            ))
            .write(TransactionsCompanion(categoryId: Value(categoryId)));
      });

  /// Imports one SMS in one `db.transaction` (AD-9 Importing).
  ///
  /// A [PasteImport] is a [Duplicate] when its `senderKey`
  /// (`normalizeSender(rawSender)`, null when blank or invalid) is non-null
  /// and any row has that `senderKey` and the same `normalizeBody` body, or
  /// when any row has its `pasteSourceHash`. Otherwise it is stored as
  /// `paste`/`review`, dated now, with no `capturedAt`.
  ///
  /// A [CapturedImport] is a [Duplicate] only when a row has its
  /// `capturedSourceHash`. Otherwise it claims the first unclaimed paste row
  /// (same `senderKey` and normalized body, `sourceHash` still its paste
  /// hash) in `(createdAt, id)` order: that row takes the captured hash and,
  /// when it had none, `capturedAt = min(receivedAtMs, nowMs)`; nothing else
  /// changes. With no such row it is stored as `sms` with its own status,
  /// dated `receivedAtMs`.
  ///
  /// New rows keep the raw body and the raw sender. Throws the
  /// [Transaction] constructor's `DomainError`s and [DataError]s; either way
  /// nothing is written.
  Future<ImportResult> importSms(SmsImport sms) => _guard(
    () => _db.transaction(
      () => switch (sms) {
        PasteImport() => _importPaste(sms),
        CapturedImport() => _importCaptured(sms),
      },
    ),
  );

  Future<ImportResult> _importPaste(PasteImport sms) async {
    final senderKey = normalizeSender(sms.rawSender);
    final hash = pasteSourceHash(sms.rawSender, sms.body);
    if (senderKey != null) {
      final body = normalizeBody(sms.body);
      final matches = [
        for (final row in await _rowsWithSenderKey(senderKey))
          if (normalizeBody(row.rawBody ?? '') == body) _status(row),
      ];
      if (matches.isNotEmpty) {
        // A copy still waiting in review wins: "Already in your Inbox."
        return Duplicate(
          matches.contains(TransactionStatus.review)
              ? TransactionStatus.review
              : matches.first,
        );
      }
    }
    final existing = await _rowWithHash(hash);
    if (existing != null) return Duplicate(_status(existing));
    return _insertImport(
      sms,
      origin: TransactionOrigin.paste,
      status: TransactionStatus.review,
      occurredAt: sms.nowMs,
      capturedAt: null,
      sourceHash: hash,
      senderKey: senderKey,
    );
  }

  Future<ImportResult> _importCaptured(CapturedImport sms) async {
    final hash = capturedSourceHash(sms.senderKey, sms.body, sms.receivedAtMs);
    final existing = await _rowWithHash(hash);
    if (existing != null) return Duplicate(_status(existing));
    final capturedAt = sms.receivedAtMs < sms.nowMs
        ? sms.receivedAtMs
        : sms.nowMs;
    final body = normalizeBody(sms.body);
    for (final row in await _rowsWithSenderKey(
      sms.senderKey,
      pasteOnly: true,
    )) {
      final rawBody = row.rawBody!;
      if (normalizeBody(rawBody) != body ||
          row.sourceHash != pasteSourceHash(row.sender ?? '', rawBody)) {
        continue;
      }
      await (_db.update(
        _db.transactions,
      )..where((t) => t.id.equals(row.id))).write(
        TransactionsCompanion(
          sourceHash: Value(hash),
          capturedAt: Value(row.capturedAt ?? capturedAt),
        ),
      );
      return Claimed(_toModel(await _rowById(row.id)));
    }
    return _insertImport(
      sms,
      origin: TransactionOrigin.sms,
      status: sms.status,
      occurredAt: sms.receivedAtMs,
      capturedAt: capturedAt,
      sourceHash: hash,
      senderKey: sms.senderKey,
    );
  }

  /// Builds the new row through the [Transaction] constructor, so its
  /// `DomainError`s write nothing, and inserts it.
  Future<Inserted> _insertImport(
    SmsImport sms, {
    required TransactionOrigin origin,
    required TransactionStatus status,
    required int occurredAt,
    required int? capturedAt,
    required String sourceHash,
    required String? senderKey,
  }) async {
    final parsed = sms.parsed;
    final transaction = Transaction(
      id: _uuid.v4(),
      direction: parsed.direction,
      amount: parsed.amount,
      merchant: parsed.merchant,
      categoryId: sms.categoryId,
      occurredAt: occurredAt,
      createdAt: sms.nowMs,
      capturedAt: capturedAt,
      origin: origin,
      status: status,
      sourceHash: sourceHash,
      rawBody: sms.body,
      sender: sms.rawSender,
      senderKey: senderKey,
    );
    await _db.into(_db.transactions).insert(_toCompanion(transaction));
    return Inserted(transaction);
  }

  /// The rows with [senderKey], in `(createdAt, id)` order (the
  /// `transactions_sender_key` index). With [pasteOnly], only `paste` rows
  /// with a `rawBody`: the claim candidates.
  Future<List<TransactionRow>> _rowsWithSenderKey(
    String senderKey, {
    bool pasteOnly = false,
  }) =>
      (_db.select(_db.transactions)
            ..where((t) => t.senderKey.equals(senderKey))
            ..where(
              (t) => pasteOnly
                  ? t.origin.equals(TransactionOrigin.paste.name) &
                        t.rawBody.isNotNull()
                  : const Constant(true),
            )
            ..orderBy([
              (t) => OrderingTerm.asc(t.createdAt),
              (t) => OrderingTerm.asc(t.id),
            ]))
          .get();

  Future<TransactionRow?> _rowWithHash(String hash) => (_db.select(
    _db.transactions,
  )..where((t) => t.sourceHash.equals(hash))).getSingleOrNull();

  static TransactionStatus _status(TransactionRow row) =>
      TransactionStatus.values.byName(row.status);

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
  /// `status` and the import fields keep their stored values. With
  /// [approve], `status` is also set to `manual`: Save on a review row
  /// approves it (UX-DR20).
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
    bool approve = false,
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
        status: approve ? TransactionStatus.manual : existing.status,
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
          status: approve ? Value(updated.status.name) : const Value.absent(),
        ),
      );
      return updated;
    }),
  );

  /// Deletes the transaction [id] and returns it as it was stored.
  ///
  /// A row with a `sourceHash` (an import) is never hard-deleted: it is kept
  /// with `status = ignored`, the AD-9 tombstone, so the same SMS never
  /// comes back. Any other row is removed, and [restore] can put it back.
  /// Throws a [DataError] when no row has [id] or the write fails.
  Future<Transaction> delete(String id) => _guard(
    () => _db.transaction(() async {
      final existing = _toModel(await _rowById(id));
      if (existing.sourceHash != null) {
        await (_db.update(
          _db.transactions,
        )..where((t) => t.id.equals(id))).write(
          TransactionsCompanion(status: Value(TransactionStatus.ignored.name)),
        );
      } else {
        await (_db.delete(
          _db.transactions,
        )..where((t) => t.id.equals(id))).go();
      }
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
