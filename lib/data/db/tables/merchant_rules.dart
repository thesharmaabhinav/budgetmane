import 'package:drift/drift.dart';

import 'categories.dart';

/// What the user taught the importer: SMS from the merchant with
/// `merchantKey` lands in `categoryId` (schema v3). `merchant` is the display
/// name the rule was learned from; `updatedAt` is UTC epoch ms. Deleting a
/// category deletes its rules.
@DataClassName('MerchantRuleRow')
class MerchantRules extends Table {
  TextColumn get merchantKey => text()();
  TextColumn get merchant => text()();
  TextColumn get categoryId =>
      text().references(Categories, #id, onDelete: KeyAction.cascade)();
  IntColumn get updatedAt => integer()();

  @override
  Set<Column> get primaryKey => {merchantKey};
}
