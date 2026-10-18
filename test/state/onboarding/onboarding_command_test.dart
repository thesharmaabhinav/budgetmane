import 'package:budgetmane/data/db/app_database.dart';
import 'package:budgetmane/data/errors/data_error.dart';
import 'package:budgetmane/data/repositories/settings_repository.dart';
import 'package:budgetmane/domain/errors/model/invalid_currency_error.dart';
import 'package:budgetmane/domain/errors/model/invalid_period_start_day_error.dart';
import 'package:budgetmane/domain/settings/model/app_settings.dart';
import 'package:budgetmane/state/commands/onboarding_command.dart';
import 'package:budgetmane/state/database_provider.dart';
import 'package:budgetmane/state/onboarding/onboarding_draft_provider.dart';
import 'package:budgetmane/state/settings/settings_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../data/repositories/settings_repository_test.dart'
    show failSettingsWrites;
import '../../support/test_database.dart';

void main() {
  late AppDatabase db;
  late ProviderContainer c;

  setUp(() {
    db = openTestDatabase();
    c = ProviderContainer.test(
      overrides: [databaseProvider.overrideWithValue(db)],
    );
  });
  tearDown(() => db.close());

  Future<List<SettingRow>> rows() => db.select(db.settings).get();

  Future<AppSettings> stored() => SettingsRepository(db).load();

  /// A step write that stores a probe row through the same database.
  Future<void> Function() probe(String key, List<String> log) => () async {
    log.add(key);
    await db
        .into(db.settings)
        .insert(SettingsCompanion.insert(key: key, valueJson: 'true'));
  };

  void pick(ProviderContainer c) {
    final draft = c.read(onboardingDraftProvider.notifier);
    draft.setPeriodStartDay(15);
    draft.setDefaultCurrency('USD');
    draft.setTheme(ThemeChoice.dark);
  }

  test(
    'the draft starts from the loaded settings and stays in memory',
    () async {
      await SettingsRepository(db)
          .save(AppSettings(periodStartDay: 5, defaultCurrency: 'EUR'));
      await c.read(settingsProvider.notifier).load();
      expect(c.read(onboardingDraftProvider), c.read(settingsProvider));

      final before = await rows();
      pick(c);
      expect(c.read(onboardingDraftProvider).periodStartDay, 15);
      expect(c.read(settingsProvider).periodStartDay, 5);
      expect(await rows(), before);
    },
  );

  test('the draft validates like AppSettings', () {
    final draft = c.read(onboardingDraftProvider.notifier);
    expect(
      () => draft.setPeriodStartDay(32),
      throwsA(isA<InvalidPeriodStartDayError>()),
    );
    expect(
      () => draft.setDefaultCurrency('XYZ1'),
      throwsA(isA<InvalidCurrencyError>()),
    );
    expect(c.read(onboardingDraftProvider), AppSettings());
  });

  test('complete stores the draft with onboardingDone and adopts it', () async {
    await c.read(settingsProvider.notifier).load();
    pick(c);
    await c.read(onboardingCommandProvider).complete(const []);

    final expected = AppSettings(
      periodStartDay: 15,
      defaultCurrency: 'USD',
      theme: ThemeChoice.dark,
      onboardingDone: true,
    );
    expect(await stored(), expected);
    expect(c.read(settingsProvider), expected);
  });

  test('complete with defaults stores the defaults and the flag', () async {
    await c.read(onboardingCommandProvider).complete(const []);
    expect(await stored(), AppSettings(onboardingDone: true));
    expect(c.read(settingsProvider).onboardingDone, isTrue);
  });

  test('step writes run in order, before the settings save', () async {
    final log = <String>[];
    var settingsWhenWriting = <SettingRow>[];
    await c.read(onboardingCommandProvider).complete([
      probe('first', log),
      () async {
        log.add('second');
        settingsWhenWriting = await rows();
      },
    ]);
    expect(log, ['first', 'second']);
    // Only the first probe row existed when the second write ran.
    expect(settingsWhenWriting.map((r) => r.key), ['first']);
    expect((await rows()).map((r) => r.key), contains('first'));
    expect((await stored()).onboardingDone, isTrue);
  });

  test(
    'already-onboarded stored settings are adopted, not overwritten',
    () async {
      final onboarded = AppSettings(
        periodStartDay: 12,
        defaultCurrency: 'EUR',
        theme: ThemeChoice.dark,
        onboardingDone: true,
      );
      await SettingsRepository(db).save(onboarded);
      final before = await rows();
      final log = <String>[];
      // The container never loaded, so the draft holds the defaults.
      await c.read(onboardingCommandProvider).complete([probe('probe', log)]);
      expect(log, isEmpty);
      expect(await rows(), before);
      expect(c.read(settingsProvider), onboarded);
    },
  );

  test(
    'a throwing write rolls back every write and leaves the state',
    () async {
      await c.read(settingsProvider.notifier).load();
      pick(c);
      final log = <String>[];
      await expectLater(
        c.read(onboardingCommandProvider).complete([
          probe('first', log),
          () async => throw Exception('step failed'),
        ]),
        throwsA(isA<DataError>()),
      );
      expect(log, ['first']);
      expect(await rows(), isEmpty);
      expect(c.read(settingsProvider), AppSettings());
      expect(c.read(onboardingDraftProvider).periodStartDay, 15);
    },
  );

  test('a failing settings save rolls back the step writes too', () async {
    await SettingsRepository(db).save(AppSettings(periodStartDay: 3));
    await c.read(settingsProvider.notifier).load();
    final before = await rows();
    pick(c);
    await failSettingsWrites(db, key: 'theme');

    await expectLater(
      c.read(onboardingCommandProvider).complete([probe('probe', [])]),
      throwsA(isA<DataError>()),
    );
    expect(await rows(), before);
    expect((await stored()).onboardingDone, isFalse);
    expect(c.read(settingsProvider), AppSettings(periodStartDay: 3));
  });

  test('a DataError from a write passes through unchanged', () async {
    const error = DataError('boom');
    await expectLater(
      c.read(onboardingCommandProvider).complete([() async => throw error]),
      throwsA(same(error)),
    );
  });

  test('a retry after the fault clears succeeds', () async {
    await failSettingsWrites(db);
    final command = c.read(onboardingCommandProvider);
    await expectLater(command.complete(const []), throwsA(isA<DataError>()));
    await db.customStatement('DROP TRIGGER fail_settings');
    await command.complete(const []);
    expect((await stored()).onboardingDone, isTrue);
  });

  test('adopt sets the state without writing and counts as loaded', () async {
    final notifier = c.read(settingsProvider.notifier);
    notifier.adopt(AppSettings(periodStartDay: 9, onboardingDone: true));
    expect(c.read(settingsProvider).periodStartDay, 9);
    expect(await rows(), isEmpty);
    // A setter no longer loads (which would reset to the stored defaults).
    await notifier.setTheme(ThemeChoice.light);
    expect(
      await stored(),
      AppSettings(
        periodStartDay: 9,
        onboardingDone: true,
        theme: ThemeChoice.light,
      ),
    );
  });
}
