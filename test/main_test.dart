import 'package:budgetmane/data/db/app_database.dart';
import 'package:budgetmane/data/platform/platform_channel_client.dart';
import 'package:budgetmane/data/repositories/settings_repository.dart';
import 'package:budgetmane/data/sms/sms_channel_client.dart';
import 'package:budgetmane/domain/ledger/model/category_seed.dart';
import 'package:budgetmane/domain/ledger/model/transaction_direction.dart';
import 'package:budgetmane/domain/money/model/money.dart';
import 'package:budgetmane/domain/parsing/model/banks.dart';
import 'package:budgetmane/domain/settings/model/app_settings.dart';
import 'package:budgetmane/main.dart';
import 'package:budgetmane/l10n/app_localizations.dart';
import 'package:budgetmane/state/backup/restore_interrupted_provider.dart';
import 'package:budgetmane/state/clock_provider.dart';
import 'package:budgetmane/state/database_provider.dart';
import 'package:budgetmane/state/settings/settings_provider.dart';
import 'package:budgetmane/state/transactions/transactions_provider.dart';
import 'package:budgetmane/ui/shell/registrations.dart';
import 'package:budgetmane/ui/theme/category_icons.dart';
import 'package:budgetmane/ui/theme/category_palette.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fixed_clock.dart';
import 'support/test_database.dart';

void main() {
  // bootstrap creates SmsImportNotifier, which listens to the app lifecycle
  // and calls the (here unregistered) platform channels.
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;

  setUp(() => db = openTestDatabase());
  tearDown(() => db.close());

  testWidgets('bootstrap loads the stored theme before the first frame', (
    tester,
  ) async {
    late ProviderContainer container;
    await tester.runAsync(() async {
      await SettingsRepository(db)
          .save(AppSettings(theme: ThemeChoice.dark, onboardingDone: true));
      container = (await bootstrap(db)).container;
    });
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: BudgetManeApp(registrations: buildRegistrations()),
      ),
    );

    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.themeMode, ThemeMode.dark);
    expect(container.read(settingsProvider).onboardingDone, isTrue);

    // Unmount and dispose now, so the clock tick's midnight timer is
    // cancelled before the pending-timer check.
    await tester.pumpWidget(const SizedBox());
    container.dispose();
  });

  testWidgets('bootstrap with restoreInterrupted: the first screen shows '
      'the restore notice once', (tester) async {
    late ProviderContainer container;
    await tester.runAsync(() async {
      container = (await bootstrap(db, restoreInterrupted: true)).container;
    });
    addTearDown(container.dispose);
    expect(container.read(restoreInterruptedProvider), isTrue);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: BudgetManeApp(registrations: buildRegistrations()),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    final l10n = AppLocalizations.of(
      tester.element(find.byType(Scaffold).first),
    );
    expect(find.text(l10n.backupRestoreInterrupted), findsOneWidget);
    expect(container.read(restoreInterruptedProvider), isFalse);

    await tester.pumpWidget(const SizedBox());
    container.dispose();
  });

  testWidgets('bootstrap applies the overrides it is given', (tester) async {
    final clock = FixedClock(DateTime.utc(2026, 10, 24).millisecondsSinceEpoch);
    late ProviderContainer container;
    await tester.runAsync(() async {
      container = (await bootstrap(
        db,
        overrides: [clockProvider.overrideWithValue(clock)],
      )).container;
    });
    addTearDown(container.dispose);

    expect(container.read(clockProvider), same(clock));
  });

  test('bootstrap without restoreInterrupted owes no notice', () async {
    final container = (await bootstrap(db)).container;
    addTearDown(container.dispose);
    expect(container.read(restoreInterruptedProvider), isFalse);
  });

  test('bootstrap puts the database in a slot that databaseProvider '
      'resolves through', () async {
    final other = openTestDatabase();
    addTearDown(other.close);
    final container = (await bootstrap(db, reopen: () => other)).container;
    addTearDown(container.dispose);

    final slot = container.read(databaseSlotProvider);
    expect(slot.current, same(db));
    expect(container.read(databaseProvider), same(db));
    expect(slot.open(), same(other));

    slot.current = other;
    container.invalidate(databaseProvider);
    expect(container.read(databaseProvider), same(other));
  });

  test('bootstrap falls back to the defaults when loading fails', () async {
    // Fault injection on the throwaway in-memory test database only.
    await db.customStatement('DROP TABLE settings');
    final container = (await bootstrap(db)).container;
    addTearDown(container.dispose);
    expect(container.read(settingsProvider), AppSettings());
  });

  test('bootstrap seeds the eight categories once', () async {
    for (var run = 0; run < 2; run++) {
      final container = (await bootstrap(db)).container;
      container.dispose();
    }
    final rows = await db.select(db.categories).get();
    expect(rows, hasLength(kCategorySeeds.length));
    expect(rows.map((r) => r.slug).toSet(), {
      for (final s in kCategorySeeds) s.slug,
    });
    for (final row in rows) {
      expect(
        CategoryPalette.tokens,
        contains(row.colorToken),
        reason: row.slug,
      );
      expect(CategoryIcons.all, contains(row.iconKey), reason: row.slug);
    }
  });

  test('bootstrap applies the bank registry once', () async {
    final owner = {
      for (final b in banks)
        for (final k in b.senderKeys) k: b.bankId,
    };
    final container = (await bootstrap(db)).container;
    container.dispose();
    final first = await db.select(db.senderRules).get();
    expect(first, hasLength(owner.length));
    for (final row in first) {
      expect(row.origin, 'registry');
      expect(row.bankId, owner[row.senderKey]);
      expect(row.disabledAt, isNull);
    }

    final again = (await bootstrap(db)).container;
    again.dispose();
    final second = await db.select(db.senderRules).get();
    expect(second, first);
  });

  test('bootstrap still loads settings when the registry fails', () async {
    // Fault injection on the throwaway in-memory test database only.
    await db.customStatement('DROP TABLE sender_rules');
    await SettingsRepository(db).save(AppSettings(theme: ThemeChoice.dark));
    final container = (await bootstrap(db)).container;
    addTearDown(container.dispose);
    expect(container.read(settingsProvider).theme, ThemeChoice.dark);
  });

  test('bootstrap still loads settings when seeding fails', () async {
    // Fault injection on the throwaway in-memory test database only.
    await db.customStatement('DROP TABLE categories');
    await SettingsRepository(db).save(AppSettings(theme: ThemeChoice.dark));
    final container = (await bootstrap(db)).container;
    addTearDown(container.dispose);
    expect(container.read(settingsProvider).theme, ThemeChoice.dark);
  });

  test('bootstrap unlocks first-log when a transaction is added', () async {
    final container = (await bootstrap(db)).container;
    addTearDown(container.dispose);
    final food = (await db.select(db.categories).get()).first;
    final now = DateTime.now().millisecondsSinceEpoch;
    await container
        .read(transactionRepositoryProvider)
        .addManual(
          direction: TransactionDirection.debit,
          amount: Money(100, 'INR'),
          merchant: 'Shop',
          categoryId: food.id,
          occurredAt: now,
          createdAtUtcMs: now,
        );

    final deadline = DateTime.now().add(const Duration(seconds: 5));
    var ids = <String>[];
    while (DateTime.now().isBefore(deadline)) {
      ids = [for (final r in await db.select(db.awardUnlocks).get()) r.awardId];
      if (ids.isNotEmpty) break;
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(ids, ['first-log']);
  });

  test('bootstrap starts SMS listener recovery once', () async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const platform = MethodChannel(kPlatformChannel);
    const sms = MethodChannel(kSmsChannel);
    final smsCalls = <String>[];
    messenger.setMockMethodCallHandler(platform, (call) async {
      expect(call.method, 'hasNotify');
      return true;
    });
    messenger.setMockMethodCallHandler(sms, (call) async {
      smsCalls.add(call.method);
      return switch (call.method) {
        'recoverListener' => 'connected',
        'status' => {
          'listenerEnabled': true,
          'listenerConnected': true,
          'apiLevel': 34,
          'lowRam': false,
          'hasDefaultSmsApp': true,
        },
        _ => null,
      };
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(platform, null);
      messenger.setMockMethodCallHandler(sms, null);
    });

    final container = (await bootstrap(db)).container;
    addTearDown(container.dispose);
    await pumpEventQueue();

    expect(smsCalls.where((m) => m == 'recoverListener'), hasLength(1));
  });

  for (final (name, reply, expected) in [
    ('true', true, true),
    ('false', false, false),
    ('a failing call', null, false),
  ]) {
    test(
      'bootstrap returns smsCapture $expected for a flavor flag of $name',
      () async {
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        const platform = MethodChannel(kPlatformChannel);
        messenger.setMockMethodCallHandler(platform, (call) async {
          if (reply == null) throw PlatformException(code: 'boom');
          return reply;
        });
        addTearDown(() => messenger.setMockMethodCallHandler(platform, null));

        final booted = await bootstrap(db);
        addTearDown(booted.container.dispose);
        expect(booted.smsCapture, expected);
      },
    );
  }
}
