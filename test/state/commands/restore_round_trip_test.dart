import 'dart:async';
import 'dart:io';

import 'package:budgetmane/data/backup/backup_file_picker.dart';
import 'package:budgetmane/data/backup/backup_service.dart';
import 'package:budgetmane/data/db/app_database.dart';
import 'package:budgetmane/data/repositories/award_repository.dart';
import 'package:budgetmane/data/repositories/settings_repository.dart';
import 'package:budgetmane/domain/backup/model/backup_manifest.dart';
import 'package:budgetmane/domain/game/model/game_snapshot.dart';
import 'package:budgetmane/domain/game/rules/level.dart';
import 'package:budgetmane/domain/game/rules/terms.dart';
import 'package:budgetmane/domain/game/rules/xp.dart';
import 'package:budgetmane/domain/settings/model/app_settings.dart';
import 'package:budgetmane/state/award_evaluator.dart';
import 'package:budgetmane/state/backup/backup_export_provider.dart';
import 'package:budgetmane/state/backup/restoring_provider.dart';
import 'package:budgetmane/state/budget/budget_views_provider.dart';
import 'package:budgetmane/state/categories/categories_provider.dart';
import 'package:budgetmane/state/clock_provider.dart';
import 'package:budgetmane/state/commands/restore_command.dart';
import 'package:budgetmane/state/database_provider.dart';
import 'package:budgetmane/state/game/award_repository_provider.dart';
import 'package:budgetmane/state/game_snapshot_provider.dart';
import 'package:budgetmane/state/settings/settings_provider.dart';
import 'package:budgetmane/state/sms/sender_repository_provider.dart';
import 'package:budgetmane/state/sms/sms_import_notifier.dart';
import 'package:budgetmane/state/sms/sms_sender_mirror_provider.dart';
import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_sms_channels.dart';
import '../../support/fixed_clock.dart';
import '../../support/still_clock_tick.dart';
import '../../support/test_database.dart';

/// A UPI debit to Swiggy in HDFC's format.
const _swiggy =
    'Rs.250.00 debited from A/c XX4521 on 12-10-26 to VPA swiggy@icici. '
    'UPI Ref 628512341111.';

/// A low-confidence spend: always imported for review, so never counted.
const _generic = 'Rs. 92.50 was spent on your card';

const _hdfc = 'VM-HDFCBK-T';

/// Records every [unlock] call that wrote ids.
class _RecordingAwards extends AwardRepository {
  _RecordingAwards(super.db, this.log);

  final List<List<String>> log;

  @override
  Future<void> unlock(Iterable<String> ids, int unlockedAt) {
    log.add(ids.toList());
    return super.unlock(ids, unlockedAt);
  }
}

class _Picker implements BackupFilePicker {
  _Picker(this.zip);

  final File zip;

  @override
  Future<bool> pickZip(String destinationPath) async {
    zip.copySync(destinationPath);
    return true;
  }
}

/// The game values the round trip must reproduce.
typedef _Game = ({
  List<(String, int?, int?, int)> budgets,
  int totalXp,
  int level,
  int logStreak,
});

_Game _gameOf(GameSnapshot snapshot) {
  final xp = totalXp(snapshot, snapshot.nowUtcMs);
  return (
    budgets: [
      for (final v in deriveBudgetViews(snapshot))
        (v.budget.id, v.hp?.amountMinor, v.maxHp?.amountMinor, v.periodStreak),
    ]..sort((a, b) => a.$1.compareTo(b.$1)),
    totalXp: xp,
    level: level(xp),
    logStreak: logStreak(snapshot),
  );
}

Future<void> _settle() async {
  for (var i = 0; i < 20; i++) {
    await pumpEventQueue();
  }
}

Future<GameSnapshot> _snapshot(ProviderContainer c) async {
  final done = Completer<GameSnapshot>();
  final sub = c.listen<AsyncValue<GameSnapshot>>(gameSnapshotProvider, (
    _,
    next,
  ) {
    if (next case AsyncData(:final value) when !done.isCompleted) {
      done.complete(value);
    }
  }, fireImmediately: true);
  try {
    return await done.future;
  } finally {
    sub.close();
  }
}

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  // 2026-10-25 14:03 IST.
  int istMs(int y, int m, int d, [int h = 0, int min = 0]) =>
      localMs(ist, y, m, d, h, min);
  final now = istMs(2026, 10, 25, 14, 3);
  final clock = FixedClock(now, offsetAt: fixedZone(ist));
  final received = now - const Duration(hours: 2).inMilliseconds;

  late Directory temp;

  setUp(() async {
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    temp = await Directory.systemTemp.createTemp('restore_round_trip');
  });

  tearDown(() async {
    if (temp.existsSync()) await temp.delete(recursive: true);
  });

  /// A container like `bootstrap`'s over [overrides], onboarded with SMS
  /// capture on and available.
  Future<ProviderContainer> start(
    List<Override> overrides,
    FakeSmsChannel sms,
    List<List<String>> unlocks,
  ) async {
    final c = ProviderContainer(
      overrides: [
        ...overrides,
        clockProvider.overrideWithValue(clock),
        stillClockTickOverride(),
        ...fakeSmsChannelOverrides(FakePlatformChannel(), sms),
        awardRepositoryProvider.overrideWith(
          (ref) => _RecordingAwards(ref.watch(databaseProvider), unlocks),
        ),
        backupServiceProvider.overrideWith(
          (ref) => BackupService(
            () => ref.read(databaseProvider),
            tempDirectory: () async => temp,
            databaseFile: () async => File('${temp.path}/b.sqlite'),
          ),
        ),
      ],
    );
    await c.read(categoryRepositoryProvider).seedIfEmpty();
    await c.read(senderRepositoryProvider).applyRegistry();
    await c
        .read(settingsRepositoryProvider)
        .save(AppSettings(onboardingDone: true, readSms: true));
    await c.read(settingsProvider.notifier).load();
    c
      ..listen(smsSenderMirrorProvider, (_, _) {})
      ..listen(smsImportNotifierProvider, (_, _) {})
      ..listen(awardEvaluatorProvider, (_, _) {});
    await _settle();
    return c;
  }

  Future<Map<String, String>> categoryIds(AppDatabase db) async => {
    for (final c in await db.select(db.categories).get()) c.slug: c.id,
  };

  Future<void> addTransaction(
    AppDatabase db,
    String id,
    String categoryId,
    int amountMinor,
    int at, {
    String direction = 'debit',
  }) => db
      .into(db.transactions)
      .insert(
        TransactionsCompanion.insert(
          id: id,
          direction: direction,
          amountMinor: amountMinor,
          currency: 'INR',
          merchant: 'Shop $id',
          categoryId: categoryId,
          occurredAt: at,
          createdAt: at,
          origin: 'manual',
          status: 'manual',
        ),
      );

  /// Install A's ledger: two budgets (one carrying a penalty), limit
  /// versions, a reset and transactions across several periods.
  Future<void> seedA(AppDatabase db) async {
    final ids = await categoryIds(db);
    final food = ids['food']!;
    final travel = ids['travel']!;
    await db.batch((b) {
      b
        ..insert(
          db.budgets,
          BudgetsCompanion.insert(
            id: 'budget-food',
            categoryId: food,
            currency: 'INR',
            carryPenalty: true,
            startedAt: istMs(2026, 7, 1),
          ),
        )
        ..insert(
          db.budgets,
          BudgetsCompanion.insert(
            id: 'budget-travel',
            categoryId: travel,
            currency: 'INR',
            carryPenalty: false,
            startedAt: istMs(2026, 8, 1),
          ),
        )
        ..insert(
          db.budgetLimits,
          BudgetLimitsCompanion.insert(
            budgetId: 'budget-food',
            limitMinor: 100000,
            currency: 'INR',
            effectiveFrom: istMs(2026, 7, 1),
          ),
        )
        ..insert(
          db.budgetLimits,
          BudgetLimitsCompanion.insert(
            budgetId: 'budget-travel',
            limitMinor: 50000,
            currency: 'INR',
            effectiveFrom: istMs(2026, 8, 1),
          ),
        )
        ..insert(
          db.budgetLimits,
          BudgetLimitsCompanion.insert(
            budgetId: 'budget-travel',
            limitMinor: 60000,
            currency: 'INR',
            effectiveFrom: istMs(2026, 9, 1),
          ),
        )
        ..insert(
          db.budgetResets,
          BudgetResetsCompanion.insert(
            budgetId: 'budget-travel',
            at: istMs(2026, 9, 15, 12),
          ),
        );
    });
    // July overspent (debt carries into August), then under budget.
    await addTransaction(db, 'f-jul', food, 120000, istMs(2026, 7, 10, 12));
    await addTransaction(db, 'f-aug', food, 30000, istMs(2026, 8, 10, 12));
    await addTransaction(
      db,
      'f-aug-refund',
      food,
      5000,
      istMs(2026, 8, 12, 12),
      direction: 'credit',
    );
    await addTransaction(db, 'f-sep', food, 20000, istMs(2026, 9, 10, 12));
    await addTransaction(db, 't-aug', travel, 40000, istMs(2026, 8, 20, 12));
    await addTransaction(db, 't-sep', travel, 10000, istMs(2026, 9, 20, 12));
    // A three-day log streak up to today (too short for log-streak-7).
    for (var day = 23; day <= 25; day++) {
      await addTransaction(
        db,
        'f-oct-$day',
        food,
        1000,
        istMs(2026, 10, day, 9),
      );
    }
  }

  test('a backup of install A restored onto install B reproduces A', () async {
    // Install A: an in-memory database, evaluated and exported.
    final dbA = openTestDatabase();
    final smsA = FakeSmsChannel();
    final unlocksA = <List<String>>[];
    final a = await start(
      [databaseProvider.overrideWithValue(dbA)],
      smsA,
      unlocksA,
    );
    await seedA(dbA);
    smsA.addPending(_hdfc, _swiggy, received);
    await a.read(smsImportNotifierProvider.notifier).drain();
    await _settle();
    final gameA = _gameOf(await _snapshot(a));
    final awardsA = [
      for (final u in await AwardRepository(dbA).all())
        (u.awardId, u.unlockedAt),
    ]..sort((x, y) => x.$1.compareTo(y.$1));
    expect(awardsA, isNotEmpty);
    expect([
      for (final (id, _) in awardsA) id,
    ], isNot(contains('log-streak-7')));
    expect(gameA.budgets, hasLength(2));
    expect(gameA.logStreak, greaterThan(0));
    final hashesA = [
      for (final t in await dbA.select(dbA.transactions).get())
        if (t.sourceHash != null) t.sourceHash,
    ];
    expect(hashesA, hasLength(1));

    final zip = File('${temp.path}/backup.zip');
    await BackupService(
      () => dbA,
      tempDirectory: () async => temp,
      databaseFile: () async => File('${temp.path}/a.sqlite'),
    ).export(
      manifest: BackupManifest(
        schemaVersion: dbA.schemaVersion,
        appVersion: '0.1.0+1',
        exportedAtUtcMs: now,
      ),
      fileName: 'a.zip',
      deliver: (path) async {
        File(path).copySync(zip.path);
        return true;
      },
    );
    a.dispose();
    await dbA.close();

    // Install B: a file database in a slot, with its own rows and unlocks.
    final fileB = File('${temp.path}/b.sqlite');
    final opened = <AppDatabase>[];
    AppDatabase openB() {
      final db = AppDatabase(NativeDatabase(fileB));
      opened.add(db);
      return db;
    }

    final slot = DatabaseSlot(openB(), open: openB);
    final smsB = FakeSmsChannel();
    final unlocksB = <List<String>>[];
    final b = await start(
      [
        ...databaseSlotOverrides(slot),
        backupFilePickerProvider.overrideWithValue(_Picker(zip)),
      ],
      smsB,
      unlocksB,
    );
    addTearDown(() async {
      b.dispose();
      for (final db in opened) {
        await db.close();
      }
    });
    final dbB = slot.current;
    await dbB
        .into(dbB.categories)
        .insert(
          CategoriesCompanion.insert(
            id: 'cat-b-only',
            name: 'B only',
            iconKey: 'tag',
            colorToken: 'catFood',
            slug: 'b-only',
          ),
        );
    await addTransaction(dbB, 'b-only-tx', 'cat-b-only', 777, now - 1000);
    // B's own week-long log streak: an evaluation of a stale pre-restore
    // snapshot would unlock log-streak-7 into the restored table.
    for (var day = 18; day <= 24; day++) {
      await addTransaction(
        dbB,
        'b-only-$day',
        'cat-b-only',
        100,
        istMs(2026, 10, day, 9),
      );
    }
    await AwardRepository(dbB).unlock(['level-30'], now - 1000);
    await b.read(senderRepositoryProvider).remove('HDFCBK');
    await _settle();
    expect(smsB.pushes.last, isNot(contains('HDFCBK')));
    expect([
      for (final u in await AwardRepository(dbB).all()) u.awardId,
    ], contains('log-streak-7'));

    // Pending on the device: one already in the backup, one new.
    smsB
      ..addPending(_hdfc, _swiggy, received)
      ..addPending(_hdfc, _generic, received + 60000);
    unlocksB.clear();
    final pushesBefore = smsB.pushes.length;
    final restoringSeen = <bool>[];
    b.listen(restoringProvider, (_, v) => restoringSeen.add(v));

    final notifier = b.read(backupRestoreProvider.notifier);
    expect(await notifier.pick(), isA<RestorePickReady>());
    expect(b.read(backupRestoreProvider), RestorePhase.ready);
    final outcome = await notifier.restore();
    expect(outcome, RestoreOutcome.restored);
    expect(b.read(backupRestoreProvider), RestorePhase.idle);
    for (var i = 0; i < 50 && smsB.pending.isNotEmpty; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    await _settle();

    final db = b.read(databaseProvider);
    expect(db, same(slot.current));
    expect(db, isNot(same(dbB)));

    // The game values and the unlocks are A's.
    final gameB = _gameOf(await _snapshot(b));
    expect(gameB.budgets, gameA.budgets);
    expect(gameB.totalXp, gameA.totalXp);
    expect(gameB.level, gameA.level);
    expect(gameB.logStreak, gameA.logStreak);
    final awardsB = [
      for (final u in await AwardRepository(db).all())
        (u.awardId, u.unlockedAt),
    ]..sort((x, y) => x.$1.compareTo(y.$1));
    expect(awardsB, awardsA);
    // The evaluator wrote nothing across the restore (A had unlocked every
    // eligible award; a stale snapshot would have unlocked B's).
    expect(unlocksB, isEmpty);

    // No B-only row survives.
    final slugs = {
      for (final c in await db.select(db.categories).get()) c.slug,
    };
    expect(slugs, isNot(contains('b-only')));
    final txIds = {
      for (final t in await db.select(db.transactions).get()) t.id,
    };
    expect(txIds, isNot(contains('b-only-tx')));

    // The flag cleared, the drain imported the new message and skipped the
    // duplicate, and the mirror pushed the restored keys.
    expect(b.read(restoringProvider), isFalse);
    expect(restoringSeen, [true, false]);
    expect(smsB.pending, isEmpty);
    final hashesB = [
      for (final t in await db.select(db.transactions).get())
        if (t.sourceHash != null) t.sourceHash,
    ];
    expect(hashesB, hasLength(2));
    expect(hashesB, containsAll(hashesA));
    expect(smsB.pushes.length, greaterThan(pushesBefore));
    expect(smsB.pushes.last, contains('HDFCBK'));

    // Settings: capture was available, so readSms stays on.
    final settings = await SettingsRepository(db).load();
    expect(settings.readSms, isTrue);
    expect(settings.notificationAccessAsked, isFalse);
    expect(b.read(settingsProvider), settings);
  });
}
