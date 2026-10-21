import 'dart:convert';

import 'package:budgetmane/data/db/app_database.dart';
import 'package:budgetmane/data/errors/data_error.dart';
import 'package:budgetmane/data/repositories/settings_repository.dart';
import 'package:budgetmane/domain/settings/model/app_settings.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../domain/settings/app_settings_test.dart' show nonDefaultSettings;
import '../../support/test_database.dart';

/// Makes every insert into `settings` fail, or only those for [key].
Future<void> failSettingsWrites(AppDatabase db, {String? key}) =>
    db.customStatement('''
      CREATE TEMP TRIGGER fail_settings BEFORE INSERT ON settings
      ${key == null ? '' : "WHEN NEW.key = '$key'"}
      BEGIN SELECT RAISE(ABORT, 'write refused'); END;
    ''');

void main() {
  late AppDatabase db;
  late SettingsRepository repository;

  setUp(() {
    db = openTestDatabase();
    repository = SettingsRepository(db);
  });
  tearDown(() => db.close());

  Future<void> putRaw(String key, String valueJson) => db
      .into(db.settings)
      .insert(SettingsCompanion.insert(key: key, valueJson: valueJson));

  test('a fresh database loads the defaults', () async {
    final s = await repository.load();
    expect(s, AppSettings());
    expect(s.periodStartDay, 1);
    expect(s.defaultCurrency, 'INR');
    expect(s.theme, ThemeChoice.system);
  });

  test('save then load on the same database is equal', () async {
    final s = nonDefaultSettings();
    await repository.save(s);
    expect(await repository.load(), s);
    expect(await SettingsRepository(db).load(), s);
  });

  test('save writes one row per field, keyed by field name', () async {
    await repository.save(AppSettings(periodStartDay: 9));
    final rows = await db.select(db.settings).get();
    expect(
      {for (final r in rows) r.key: r.valueJson},
      {
        for (final e in AppSettings(periodStartDay: 9).toJson().entries)
          e.key: jsonEncode(e.value),
      },
    );
  });

  test('saving again overwrites the rows', () async {
    await repository.save(nonDefaultSettings());
    await repository.save(AppSettings());
    expect(await repository.load(), AppSettings());
    expect(
      await db.select(db.settings).get(),
      hasLength(AppSettings().toJson().length),
    );
  });

  test('stale keys from retired settings are ignored', () async {
    // The inbox-scan settings removed by Story 3.8 may still be stored.
    await putRaw('lastScanAt', '1760000000000');
    await putRaw('rescanAfterRestore', 'true');
    await putRaw('smsPermissionAsked', 'true');
    await putRaw('smsRationaleSeen', 'true');
    await putRaw('readSms', 'true');

    expect(await repository.load(), AppSettings(readSms: true));

    // Saving leaves the stale rows alone and they stay ignored.
    await repository.save(AppSettings(notificationAccessAsked: true));
    expect(await repository.load(), AppSettings(notificationAccessAsked: true));
  });

  test('corrupt rows take their defaults and the others load', () async {
    await putRaw('periodStartDay', '"x"');
    await putRaw('theme', '"neon"');
    await putRaw('defaultCurrency', '"EUR"');
    await putRaw('onboardingDone', 'true');
    await putRaw('swipeHintSeen', 'not json');

    final s = await repository.load();
    expect(s.periodStartDay, 1);
    expect(s.theme, ThemeChoice.system);
    expect(s.defaultCurrency, 'EUR');
    expect(s.onboardingDone, isTrue);
    expect(s.swipeHintSeen, isFalse);
  });

  test('an out-of-range periodStartDay takes its default', () async {
    await putRaw('periodStartDay', '40');
    expect((await repository.load()).periodStartDay, 1);
  });

  test('a failed write throws DataError', () async {
    await failSettingsWrites(db);
    expect(
      () => repository.save(nonDefaultSettings()),
      throwsA(isA<DataError>()),
    );
  });

  test('a write failing part-way writes nothing', () async {
    await failSettingsWrites(db, key: 'theme');
    await expectLater(
      repository.save(nonDefaultSettings()),
      throwsA(isA<DataError>()),
    );
    expect(await db.select(db.settings).get(), isEmpty);
    expect(await repository.load(), AppSettings());
  });

  test('a failed read throws DataError', () async {
    // Fault injection on the throwaway in-memory test database only.
    await db.customStatement('DROP TABLE settings');
    await expectLater(repository.load(), throwsA(isA<DataError>()));
  });
}
