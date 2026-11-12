import 'dart:async';

import 'package:budgetmane/data/backup/backup_delivery.dart';
import 'package:budgetmane/data/backup/backup_service.dart';
import 'package:budgetmane/data/db/app_database.dart';
import 'package:budgetmane/data/errors/data_error.dart';
import 'package:budgetmane/data/repositories/settings_repository.dart';
import 'package:budgetmane/domain/backup/model/backup_manifest.dart';
import 'package:budgetmane/domain/backup/rules/backup_file_name.dart';
import 'package:budgetmane/domain/ledger/model/transaction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_direction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_origin.dart';
import 'package:budgetmane/domain/ledger/model/transaction_status.dart';
import 'package:budgetmane/domain/money/model/money.dart';
import 'package:budgetmane/domain/settings/model/app_settings.dart';
import 'package:budgetmane/domain/settings/model/app_version.dart';
import 'package:budgetmane/l10n/app_localizations.dart';
import 'package:budgetmane/ui/shell/registrations.dart';
import 'package:budgetmane/state/about/app_version_provider.dart';
import 'package:budgetmane/state/backup/backup_export_provider.dart';
import 'package:budgetmane/state/backup/backup_nudge_provider.dart';
import 'package:budgetmane/state/categories/categories_provider.dart';
import 'package:budgetmane/state/clock_provider.dart';
import 'package:budgetmane/state/clock_tick_provider.dart';
import 'package:budgetmane/state/database_provider.dart';
import 'package:budgetmane/state/settings/settings_provider.dart';
import 'package:budgetmane/state/transactions/transactions_provider.dart';
import 'package:budgetmane/ui/screens/backup/backup_reminder_card.dart';
import 'package:budgetmane/ui/screens/backup/export_choice_sheet.dart';
import 'package:budgetmane/ui/screens/home/review_prompt.dart';
import 'package:budgetmane/ui/shell/shell_entries.dart';
import 'package:budgetmane/ui/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../data/repositories/settings_repository_test.dart'
    show failSettingsWrites;
import '../../support/fixed_clock.dart';
import '../../support/test_database.dart';
import '../shell/shell_harness.dart' show english;

/// A tick the test moves by hand, with no midnight timer.
class _Tick extends ClockTickNotifier {
  @override
  int build() => ref.watch(clockProvider).nowUtcMs();

  void set(int nowUtcMs) => state = nowUtcMs;
}

/// A [BackupService] that writes nothing and hands a fake path to the
/// delivery, so widget tests stay out of real file I/O.
class _FakeService extends BackupService {
  _FakeService(AppDatabase db)
    : super(
        () => db,
        tempDirectory: () => throw UnimplementedError(),
        databaseFile: () => throw UnimplementedError(),
      );

  /// When set, the export fails before delivery.
  Object? failure;

  @override
  Future<String?> export({
    required BackupManifest manifest,
    required String fileName,
    required Future<bool> Function(String zipPath) deliver,
  }) async {
    if (failure case final failure?) throw DataError(failure);
    return await deliver('/tmp/backup-export/$fileName') ? fileName : null;
  }
}

/// Records each delivery and answers with [outcome].
class _FakeDelivery implements BackupDelivery {
  FutureOr<bool> Function() outcome = () => true;
  final calls = <String>[];

  @override
  Future<bool> share(String path, String name) async {
    calls.add('share');
    return outcome();
  }

  @override
  Future<bool> save(String path, String name) async {
    calls.add('save');
    return outcome();
  }
}

void main() {
  const day = Duration.millisecondsPerDay;
  // 2026-11-12 10:00 IST.
  final start = localMs(ist, 2026, 11, 12, 10);
  late AppLocalizations l10n;
  late AppDatabase db;
  late MutableClock clock;
  late _FakeService service;
  late _FakeDelivery delivery;
  late ProviderContainer container;

  setUpAll(() async => l10n = await english());

  setUp(() async {
    db = openTestDatabase();
    clock = MutableClock(start, offsetAt: fixedZone(ist));
    service = _FakeService(db);
    delivery = _FakeDelivery();
    container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        clockProvider.overrideWithValue(clock),
        clockTickProvider.overrideWith(_Tick.new),
        appVersionProvider.overrideWith(
          (ref) async => const AppVersion('0.1.0', 1),
        ),
        backupServiceProvider.overrideWithValue(service),
        backupDeliveryProvider.overrideWithValue(delivery),
      ],
    );
    await container.read(categoryRepositoryProvider).seedIfEmpty();
  });

  tearDown(() async {
    container.dispose();
    await db.close();
  });

  /// Stores [settings] and loads them, outside the fake async zone.
  Future<void> store(WidgetTester tester, AppSettings settings) =>
      tester.runAsync(() async {
        await SettingsRepository(db).save(settings);
        await container.read(settingsProvider.notifier).load();
      });

  /// Adds one ledger entry created at [createdAt] that occurred at
  /// [occurredAt] (default: [createdAt]).
  Future<void> addEntry(
    WidgetTester tester,
    int createdAt, {
    int? occurredAt,
  }) => tester.runAsync(() async {
    final food = (await db.select(db.categories).get()).first.id;
    await container
        .read(transactionRepositoryProvider)
        .restore(
          Transaction(
            id: 'tx-$createdAt',
            direction: TransactionDirection.debit,
            amount: Money(45000, 'INR'),
            merchant: 'Swiggy',
            categoryId: food,
            occurredAt: occurredAt ?? createdAt,
            createdAt: createdAt,
            origin: TransactionOrigin.manual,
            status: TransactionStatus.manual,
          ),
        );
  });

  Future<void> pumpCard(WidgetTester tester) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          theme: AppTheme.light,
          home: Scaffold(
            body: ListView(children: const [BackupReminderCard()]),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Moves the clock to [nowUtcMs] and ticks.
  Future<void> tickTo(WidgetTester tester, int nowUtcMs) async {
    clock.now = nowUtcMs;
    (container.read(clockTickProvider.notifier) as _Tick).set(nowUtcMs);
    await tester.pumpAndSettle();
  }

  final card = find.byKey(BackupReminderCard.cardKey);

  testWidgets('fresh install: no backup and an empty ledger shows no card', (
    tester,
  ) async {
    await store(tester, AppSettings(onboardingDone: true));
    await pumpCard(tester);
    expect(card, findsNothing);
    await tickTo(tester, start + 30 * day);
    expect(card, findsNothing);
  });

  testWidgets('new user: no card at 6 days; at 7 days it says "haven\'t '
      'backed up yet", without a restart', (tester) async {
    await store(tester, AppSettings(onboardingDone: true));
    await addEntry(tester, start);
    await addEntry(tester, start + 2 * day);
    await pumpCard(tester);
    await tickTo(tester, start + 6 * day);
    expect(card, findsNothing);

    await tickTo(tester, start + 7 * day);
    expect(card, findsOneWidget);
    expect(l10n.backupNudgeNever, "You haven't backed up yet.");
    expect(find.text(l10n.backupNudgeNever), findsOneWidget);
  });

  testWidgets('stale backup: 9 days ago says "9 days ago"', (tester) async {
    await store(
      tester,
      AppSettings(onboardingDone: true, lastBackupAt: start - 9 * day),
    );
    await pumpCard(tester);
    expect(card, findsOneWidget);
    expect(l10n.backupNudgeDaysAgo(9), 'Last backup was 9 days ago.');
    expect(find.text(l10n.backupNudgeDaysAgo(9)), findsOneWidget);
    expect(find.text(l10n.backupNudgeBackUp), findsOneWidget);
    expect(find.text(l10n.backupNudgeLater), findsOneWidget);
  });

  testWidgets('recent backup: 2 days ago shows no card, even with an old '
      'ledger', (tester) async {
    await store(
      tester,
      AppSettings(onboardingDone: true, lastBackupAt: start - 2 * day),
    );
    await addEntry(tester, start - 90 * day);
    await pumpCard(tester);
    expect(card, findsNothing);
  });

  testWidgets('clock moved back: a backup after now shows no card', (
    tester,
  ) async {
    await store(
      tester,
      AppSettings(onboardingDone: true, lastBackupAt: start + 5 * day),
    );
    await pumpCard(tester);
    expect(card, findsNothing);
  });

  testWidgets('a backup exported today: the card appears once the clock '
      'passes 7 days', (tester) async {
    await store(tester, AppSettings(onboardingDone: true, lastBackupAt: start));
    await pumpCard(tester);
    expect(card, findsNothing);
    await tickTo(tester, start + 7 * day - 1);
    expect(card, findsNothing);
    await tickTo(tester, start + 7 * day);
    expect(card, findsOneWidget);
    expect(find.text(l10n.backupNudgeDaysAgo(7)), findsOneWidget);
  });

  testWidgets('Later hides it; it returns 3 days later if still due', (
    tester,
  ) async {
    await store(
      tester,
      AppSettings(onboardingDone: true, lastBackupAt: start - 9 * day),
    );
    await pumpCard(tester);
    await tester.tap(find.byKey(BackupReminderCard.laterKey));
    await tester.pumpAndSettle();
    expect(card, findsNothing);
    expect(
      container.read(settingsProvider).backupNudgeSnoozedUntil,
      start + 3 * day,
    );
    final stored = await tester.runAsync(() => SettingsRepository(db).load());
    expect(stored!.backupNudgeSnoozedUntil, start + 3 * day);

    await tickTo(tester, start + 3 * day - 1);
    expect(card, findsNothing);
    await tickTo(tester, start + 3 * day);
    expect(card, findsOneWidget);
    expect(find.text(l10n.backupNudgeDaysAgo(12)), findsOneWidget);
  });

  testWidgets('never backed up: Later hides it; it returns 3 days later', (
    tester,
  ) async {
    await store(tester, AppSettings(onboardingDone: true));
    await addEntry(tester, start - 8 * day);
    await pumpCard(tester);
    expect(find.text(l10n.backupNudgeNever), findsOneWidget);
    await tester.tap(find.byKey(BackupReminderCard.laterKey));
    await tester.pumpAndSettle();
    expect(card, findsNothing);
    expect(
      container.read(settingsProvider).backupNudgeSnoozedUntil,
      start + 3 * day,
    );

    await tickTo(tester, start + 3 * day - 1);
    expect(card, findsNothing);
    await tickTo(tester, start + 3 * day);
    expect(card, findsOneWidget);
    expect(find.text(l10n.backupNudgeNever), findsOneWidget);
  });

  testWidgets('the oldest entry is its createdAt, not its occurredAt: an '
      'entry dated 30 days ago but added yesterday shows no card', (
    tester,
  ) async {
    await store(tester, AppSettings(onboardingDone: true));
    await addEntry(tester, start - day, occurredAt: start - 30 * day);
    await pumpCard(tester);
    expect(card, findsNothing);
  });

  testWidgets('a failed snooze save leaves the card, with no crash', (
    tester,
  ) async {
    await store(
      tester,
      AppSettings(onboardingDone: true, lastBackupAt: start - 9 * day),
    );
    await pumpCard(tester);
    await tester.runAsync(() => failSettingsWrites(db));
    await tester.tap(find.byKey(BackupReminderCard.laterKey));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(card, findsOneWidget);
    expect(container.read(settingsProvider).backupNudgeSnoozedUntil, isNull);
  });

  group('Back up', () {
    Future<void> backUp(WidgetTester tester, Key option) async {
      await tester.tap(find.byKey(BackupReminderCard.backUpKey));
      await tester.pumpAndSettle();
      expect(find.byType(ExportChoiceSheet), findsOneWidget);
      await tester.tap(find.byKey(option));
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pumpAndSettle();
    }

    testWidgets('Save done: lastBackupAt is the export time, the snooze is '
        'cleared, the card is gone and the snackbar names the file; the '
        'Backup screen date is today', (tester) async {
      // A snooze that has already ended.
      await store(
        tester,
        AppSettings(
          onboardingDone: true,
          lastBackupAt: start - 12 * day,
          backupNudgeSnoozedUntil: start - day,
        ),
      );
      await pumpCard(tester);
      expect(card, findsOneWidget);
      await backUp(tester, ExportChoiceSheet.saveKey);

      expect(delivery.calls, ['save']);
      expect(card, findsNothing);
      final settings = container.read(settingsProvider);
      expect(settings.lastBackupAt, start);
      expect(settings.backupNudgeSnoozedUntil, isNull);
      expect(
        find.text(l10n.backupExported(backupFileName(start, clock))),
        findsOneWidget,
      );
      expect(
        container.read(lastBackupDateProvider),
        DateTime.utc(2026, 11, 12, 10),
      );
    });

    testWidgets('a cancelled delivery keeps the card and shows nothing', (
      tester,
    ) async {
      delivery.outcome = () => false;
      await store(
        tester,
        AppSettings(onboardingDone: true, lastBackupAt: start - 9 * day),
      );
      await pumpCard(tester);
      await backUp(tester, ExportChoiceSheet.shareKey);
      expect(delivery.calls, ['share']);
      expect(card, findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
      expect(container.read(settingsProvider).lastBackupAt, start - 9 * day);
    });

    testWidgets('a failure shows the failure snackbar and keeps the card', (
      tester,
    ) async {
      service.failure = Exception('disk full');
      await store(
        tester,
        AppSettings(onboardingDone: true, lastBackupAt: start - 9 * day),
      );
      await pumpCard(tester);
      await backUp(tester, ExportChoiceSheet.saveKey);
      expect(find.text(l10n.backupExportFailed), findsOneWidget);
      expect(card, findsOneWidget);
      expect(container.read(settingsProvider).lastBackupAt, start - 9 * day);
    });
  });

  testWidgets('both buttons are at least 48dp and labelled; at a text scale '
      'of 2.0 nothing overflows', (tester) async {
    final handle = tester.ensureSemantics();
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    tester.view.devicePixelRatio = 3;
    tester.view.physicalSize = const Size(360 * 3, 740 * 3);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    addTearDown(tester.view.reset);
    await store(tester, AppSettings(onboardingDone: true));
    await addEntry(tester, start - 8 * day);
    await pumpCard(tester);
    expect(card, findsOneWidget);
    expect(tester.takeException(), isNull);
    for (final key in [
      BackupReminderCard.backUpKey,
      BackupReminderCard.laterKey,
    ]) {
      final size = tester.getSize(find.byKey(key));
      expect(size.height, greaterThanOrEqualTo(48));
      expect(size.width, greaterThanOrEqualTo(48));
    }
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    handle.dispose();
  });

  test('registered in the backupReminder slot, right after reviewPrompt', () {
    final r = buildRegistrations();
    expect(r.homeSlots[HomeSlot.backupReminder], isNotNull);
    expect(
      HomeSlot.values.indexOf(HomeSlot.backupReminder),
      HomeSlot.values.indexOf(HomeSlot.reviewPrompt) + 1,
    );
    final reviewPrompt = r.homeSlots[HomeSlot.reviewPrompt]!;
    final reminder = r.homeSlots[HomeSlot.backupReminder]!;
    final context = _FakeContext();
    expect(reviewPrompt(context), isA<ReviewPrompt>());
    expect(reminder(context), isA<BackupReminderCard>());
  });
}

/// A [BuildContext] for calling slot builders that ignore it.
class _FakeContext extends Fake implements BuildContext {}
