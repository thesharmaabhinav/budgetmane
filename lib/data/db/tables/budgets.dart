import 'package:drift/drift.dart';

import 'categories.dart';

/// Budgets (AD-6). `categoryId` and `currency` never change; "delete" sets
/// `endedAt`. At most one budget per category has `endedAt IS NULL`.
@DataClassName('BudgetRow')
@TableIndex.sql(
  'CREATE UNIQUE INDEX budgets_one_active ON budgets (category_id) '
  'WHERE ended_at IS NULL',
)
class Budgets extends Table {
  TextColumn get id => text()();
  TextColumn get categoryId => text().references(Categories, #id)();
  TextColumn get currency => text().withLength(min: 3, max: 3)();
  BoolColumn get carryPenalty => boolean()();
  IntColumn get startedAt => integer()();
  IntColumn get endedAt => integer().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}
