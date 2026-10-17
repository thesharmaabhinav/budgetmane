import 'package:drift/drift.dart';

import 'budgets.dart';

/// Manual budget resets (AD-6). `at` is UTC epoch ms.
@DataClassName('BudgetResetRow')
class BudgetResets extends Table {
  TextColumn get budgetId => text().references(Budgets, #id)();
  IntColumn get at => integer()();

  @override
  Set<Column> get primaryKey => {budgetId, at};
}
