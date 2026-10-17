import 'package:drift/drift.dart';

import 'budgets.dart';

/// Insert-only limit versions (AD-6), in the budget's currency.
@DataClassName('BudgetLimitRow')
class BudgetLimits extends Table {
  TextColumn get budgetId => text().references(Budgets, #id)();
  IntColumn get limitMinor => integer()();
  TextColumn get currency => text().withLength(min: 3, max: 3)();
  IntColumn get effectiveFrom => integer()();

  @override
  Set<Column> get primaryKey => {budgetId, effectiveFrom};
}
