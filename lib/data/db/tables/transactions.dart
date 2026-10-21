// drift CHECK constraints reference their own column getter.
// ignore_for_file: recursive_getters

import 'package:drift/drift.dart';

import 'categories.dart';

/// The ledger (AD-4, AD-8, AD-9). Timestamps are UTC epoch ms; money is a
/// `…Minor` integer plus a 3-letter currency. `createdAt`, `capturedAt` and
/// `origin` are immutable. `capturedAt` is when a captured SMS arrived, set
/// only by SMS import (including a paste row that import claims); manual
/// entries have a null `sourceHash` and a null `capturedAt`.
@DataClassName('TransactionRow')
@TableIndex(name: 'transactions_occurred_at', columns: {#occurredAt})
@TableIndex(name: 'transactions_category_id', columns: {#categoryId})
@TableIndex(name: 'transactions_sender_key', columns: {#senderKey})
class Transactions extends Table {
  TextColumn get id => text()();
  TextColumn get direction =>
      text().check(direction.isIn(const ['debit', 'credit']))();
  IntColumn get amountMinor => integer()();
  TextColumn get currency => text().withLength(min: 3, max: 3)();
  IntColumn get convertedAmountMinor => integer().nullable()();
  TextColumn get convertedCurrency =>
      text().withLength(min: 3, max: 3).nullable()();
  TextColumn get merchant => text()();
  TextColumn get categoryId => text().references(Categories, #id)();
  IntColumn get occurredAt => integer()();
  IntColumn get createdAt => integer()();
  IntColumn get capturedAt => integer().nullable()();
  TextColumn get origin =>
      text().check(origin.isIn(const ['manual', 'sms', 'paste']))();
  TextColumn get status => text().check(
    status.isIn(const ['auto', 'review', 'ignored', 'manual']),
  )();
  TextColumn get sourceHash => text().nullable().unique()();
  TextColumn get rawBody => text().nullable()();
  TextColumn get sender => text().nullable()();
  TextColumn get senderKey => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}
