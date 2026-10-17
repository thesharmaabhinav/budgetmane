import 'package:drift/drift.dart';

/// Key-value storage for `AppSettings`. Keys are the `AppSettings` field
/// names; only `SettingsRepository` reads or writes this table.
@DataClassName('SettingRow')
class Settings extends Table {
  TextColumn get key => text()();
  TextColumn get valueJson => text()();

  @override
  Set<Column> get primaryKey => {key};
}
