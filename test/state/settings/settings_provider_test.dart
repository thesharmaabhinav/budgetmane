import 'package:budgetmane/data/db/app_database.dart';
import 'package:budgetmane/data/errors/data_error.dart';
import 'package:budgetmane/data/repositories/settings_repository.dart';
import 'package:budgetmane/domain/errors/model/invalid_currency_error.dart';
import 'package:budgetmane/domain/errors/model/invalid_period_start_day_error.dart';
import 'package:budgetmane/domain/settings/model/app_settings.dart';
import 'package:budgetmane/state/database_provider.dart';
import 'package:budgetmane/state/settings/settings_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../data/repositories/settings_repository_test.dart'
    show failSettingsWrites;
import '../../support/test_database.dart';

void main() {
  late AppDatabase db;

  setUp(() => db = openTestDatabase());
  tearDown(() => db.close());

  ProviderContainer container() => ProviderContainer.test(
    overrides: [databaseProvider.overrideWithValue(db)],
  );

  Future<int> rowCount() async => (await db.select(db.settings).get()).length;

  test('build returns the defaults without touching the database', () {
    final c = ProviderContainer.test();
    expect(c.read(settingsProvider), AppSettings());
  });

  test('databaseProvider throws until it is overridden', () {
    final c = ProviderContainer.test();
    expect(() => c.read(databaseProvider), throwsA(anything));
  });

  test('load on a fresh database gives the defaults', () async {
    final c = container();
    await c.read(settingsProvider.notifier).load();
    expect(c.read(settingsProvider), AppSettings());
  });

  test(
    'each setter persists across a fresh container on the same DB',
    () async {
      final first = container();
      final notifier = first.read(settingsProvider.notifier);
      await notifier.setPeriodStartDay(15);
      await notifier.setDefaultCurrency('EUR');
      await notifier.setTheme(ThemeChoice.amoled);
      final expected = AppSettings(
        periodStartDay: 15,
        defaultCurrency: 'EUR',
        theme: ThemeChoice.amoled,
      );
      expect(first.read(settingsProvider), expected);

      final second = container();
      expect(second.read(settingsProvider), AppSettings());
      await second.read(settingsProvider.notifier).load();
      expect(second.read(settingsProvider), expected);
    },
  );

  test(
    'invalid values throw the typed DomainError and write nothing',
    () async {
      final c = container();
      final notifier = c.read(settingsProvider.notifier);
      await expectLater(
        notifier.setPeriodStartDay(0),
        throwsA(isA<InvalidPeriodStartDayError>()),
      );
      await expectLater(
        notifier.setPeriodStartDay(32),
        throwsA(isA<InvalidPeriodStartDayError>()),
      );
      await expectLater(
        notifier.setDefaultCurrency('inr'),
        throwsA(isA<InvalidCurrencyError>()),
      );
      expect(c.read(settingsProvider), AppSettings());
      expect(await rowCount(), 0);
    },
  );

  test(
    'a failed save throws DataError and leaves the state unchanged',
    () async {
      final c = container();
      final notifier = c.read(settingsProvider.notifier);
      await notifier.setPeriodStartDay(5);
      await failSettingsWrites(db);

      await expectLater(
        notifier.setDefaultCurrency('EUR'),
        throwsA(isA<DataError>()),
      );
      expect(c.read(settingsProvider), AppSettings(periodStartDay: 5));
    },
  );

  test('a setter before load keeps the other stored fields', () async {
    await SettingsRepository(db).save(AppSettings(onboardingDone: true));
    final c = container();
    await c.read(settingsProvider.notifier).setTheme(ThemeChoice.dark);

    final reloaded = await SettingsRepository(db).load();
    expect(reloaded.onboardingDone, isTrue);
    expect(reloaded.theme, ThemeChoice.dark);
    expect(c.read(settingsProvider), reloaded);
  });

  test('a setter whose first load fails writes nothing and throws', () async {
    final c = container();
    // Fault injection on the throwaway in-memory test database only.
    await db.customStatement('DROP TABLE settings');
    await expectLater(
      c.read(settingsProvider.notifier).setTheme(ThemeChoice.dark),
      throwsA(isA<DataError>()),
    );
    expect(c.read(settingsProvider), AppSettings());
  });

  test('picking the current value writes nothing', () async {
    final c = container();
    await c.read(settingsProvider.notifier).setDefaultCurrency('INR');
    expect(await rowCount(), 0);
  });

  test('changing the currency touches only the settings table', () async {
    final c = container();
    await c.read(settingsProvider.notifier).setDefaultCurrency('EUR');
    expect(await db.select(db.transactions).get(), isEmpty);
    expect(await db.select(db.budgets).get(), isEmpty);
    expect(await db.select(db.budgetLimits).get(), isEmpty);
  });

  test('markSwipeHintSeen persists across a reload', () async {
    final first = container();
    expect(first.read(settingsProvider).swipeHintSeen, isFalse);
    await first.read(settingsProvider.notifier).markSwipeHintSeen();
    expect(first.read(settingsProvider).swipeHintSeen, isTrue);

    final second = container();
    await second.read(settingsProvider.notifier).load();
    expect(second.read(settingsProvider).swipeHintSeen, isTrue);
  });

  test('markAwardsShelfOpened persists across a reload', () async {
    final first = container();
    expect(first.read(settingsProvider).awardsShelfOpenedAt, isNull);
    await first.read(settingsProvider.notifier).markAwardsShelfOpened(1234);
    expect(first.read(settingsProvider).awardsShelfOpenedAt, 1234);
    await first.read(settingsProvider.notifier).markAwardsShelfOpened(5678);

    final second = container();
    await second.read(settingsProvider.notifier).load();
    expect(second.read(settingsProvider).awardsShelfOpenedAt, 5678);
  });

  group('backup reminder', () {
    test('snoozeBackupNudge, then recordBackup sets lastBackupAt and clears '
        'the snooze; both persist across a reload', () async {
      final first = container();
      final notifier = first.read(settingsProvider.notifier);
      await notifier.snoozeBackupNudge(9000);
      expect(first.read(settingsProvider).backupNudgeSnoozedUntil, 9000);

      await notifier.recordBackup(1234);
      expect(first.read(settingsProvider).lastBackupAt, 1234);
      expect(first.read(settingsProvider).backupNudgeSnoozedUntil, isNull);

      final second = container();
      await second.read(settingsProvider.notifier).load();
      expect(second.read(settingsProvider).lastBackupAt, 1234);
      expect(second.read(settingsProvider).backupNudgeSnoozedUntil, isNull);
    });

    test('recordRestoredBackup keeps the later of the stored value and the '
        'backup time and sets the snooze, reading the stored settings '
        'first', () async {
      final c = container();
      final notifier = c.read(settingsProvider.notifier);
      await notifier.load();
      // A restore replaced the stored settings behind the notifier.
      await SettingsRepository(db)
          .save(AppSettings(onboardingDone: true, lastBackupAt: 1000));

      await notifier.recordRestoredBackup(
        exportedAtUtcMs: 5000,
        snoozedUntilUtcMs: 9000,
      );
      expect(
        c.read(settingsProvider),
        AppSettings(
          onboardingDone: true,
          lastBackupAt: 5000,
          backupNudgeSnoozedUntil: 9000,
        ),
      );

      await notifier.recordRestoredBackup(
        exportedAtUtcMs: 2000,
        snoozedUntilUtcMs: 9500,
      );
      expect(c.read(settingsProvider).lastBackupAt, 5000);
      final stored = await SettingsRepository(db).load();
      expect(stored.lastBackupAt, 5000);
      expect(stored.backupNudgeSnoozedUntil, 9500);

      // No exportedAt keeps the value and still snoozes.
      await notifier.recordRestoredBackup(
        exportedAtUtcMs: null,
        snoozedUntilUtcMs: 9900,
      );
      expect(c.read(settingsProvider).lastBackupAt, 5000);
      expect(c.read(settingsProvider).backupNudgeSnoozedUntil, 9900);
    });

    test(
      'a failed snooze save throws and leaves the state unchanged',
      () async {
        final c = container();
        final notifier = c.read(settingsProvider.notifier);
        await notifier.load();
        await failSettingsWrites(db);
        await expectLater(
          notifier.snoozeBackupNudge(9000),
          throwsA(isA<DataError>()),
        );
        expect(c.read(settingsProvider).backupNudgeSnoozedUntil, isNull);
      },
    );
  });
}
