import 'package:drift/drift.dart';

/// Transaction categories. `slug` is stable and UNIQUE; `archivedAt` is UTC
/// epoch ms.
@DataClassName('CategoryRow')
class Categories extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get iconKey => text()();
  TextColumn get colorToken => text()();
  TextColumn get slug => text().unique()();
  IntColumn get archivedAt => integer().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}
