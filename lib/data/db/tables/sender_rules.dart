// drift CHECK constraints reference their own column getter.
// ignore_for_file: recursive_getters

import 'package:drift/drift.dart';

/// SMS sender rules (AD-9). Removing a rule sets `disabledAt`.
@DataClassName('SenderRuleRow')
class SenderRules extends Table {
  TextColumn get senderKey => text()();
  TextColumn get bankId => text().nullable()();
  TextColumn get origin =>
      text().check(origin.isIn(const ['registry', 'user']))();
  IntColumn get disabledAt => integer().nullable()();

  @override
  Set<Column> get primaryKey => {senderKey};
}
