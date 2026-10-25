import 'dart:io';

import 'package:budgetmane/data/backup/backup_file_picker.dart';
import 'package:budgetmane/data/backup/backup_service.dart';
import 'package:budgetmane/data/db/app_database.dart';
import 'package:budgetmane/data/repositories/settings_repository.dart';
import 'package:budgetmane/domain/backup/model/backup_manifest.dart';
import 'package:budgetmane/domain/settings/model/app_settings.dart';
import 'package:budgetmane/state/backup/backup_export_provider.dart';
import 'package:budgetmane/state/backup/restoring_provider.dart';
import 'package:budgetmane/state/clock_provider.dart';
import 'package:budgetmane/state/commands/restore_command.dart';
import 'package:budgetmane/state/database_provider.dart';
import 'package:budgetmane/state/settings/settings_provider.dart';
import 'package:budgetmane/state/sms/sms_import_notifier.dart';
import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_sms_channels.dart';
import '../../support/fixed_clock.dart';
import '../../support/still_clock_tick.dart';

/// Copies [zip] on each pick, or cancels when [zip] is null.
class _Picker implements BackupFilePicker {
  File? zip;
  int picks = 0;

  @override
  Future<bool> pickZip(String destinationPath) async {
    picks++;
    final source = zip;
    if (source == null) return false;
    source.copySync(destinationPath);
    return true;
  }
}

class _BusyExport extends BackupExportNotifier {
  @override
  bool build() => true;
}

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  final now = localMs(ist, 2026, 10, 25, 14, 3);
  final clock = FixedClock(now, offsetAt: fixedZone(ist));

  late Directory temp;
  late File dbFile;
  late File backupZip;
  late _Picker picker;
  late List<AppDatabase> opened;
  late FakeSmsChannel sms;

  /// When set, the next [open] throws (a step 5 failure), then clears.
  var failNextOpen = false;
  late ProviderContainer container;

  File incoming() => File(
    '${temp.path}${Platform.pathSeparator}${BackupService.incomingFileName}',
  );

  AppDatabase open() {
    if (failNextOpen) {
      failNextOpen = false;
      throw StateError('open failed');
    }
    final db = AppDatabase(NativeDatabase(dbFile));
    opened.add(db);
    return db;
  }

  ProviderContainer make({bool exportBusy = false, bool available = false}) {
    sms = FakeSmsChannel(status: captureStatus(listenerEnabled: available));
    final c = ProviderContainer(
      overrides: [
        ...databaseSlotOverrides(DatabaseSlot(open(), open: open)),
        clockProvider.overrideWithValue(clock),
        stillClockTickOverride(),
        // Capture is off: notification access is not enabled.
        ...fakeSmsChannelOverrides(FakePlatformChannel(), sms),
        backupFilePickerProvider.overrideWithValue(picker),
        backupServiceProvider.overrideWith(
          (ref) => BackupService(
            () => ref.read(databaseProvider),
            tempDirectory: () async => Directory('${temp.path}/tmp'),
            databaseFile: () async => dbFile,
          ),
        ),
        if (exportBusy) backupExportProvider.overrideWith(_BusyExport.new),
      ],
    );
    addTearDown(c.dispose);
    return c;
  }

  setUp(() async {
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    temp = await Directory.systemTemp.createTemp('restore_command_test');
    Directory('${temp.path}/tmp').createSync();
    dbFile = File('${temp.path}/budgetmane.sqlite');
    opened = [];
    picker = _Picker();

    // A backup whose settings have SMS capture on.
    final srcFile = File('${temp.path}/src.sqlite');
    final src = AppDatabase(NativeDatabase(srcFile));
    await SettingsRepository(src).save(
      AppSettings(
        onboardingDone: true,
        readSms: true,
        notificationAccessAsked: true,
      ),
    );
    backupZip = File('${temp.path}/backup.zip');
    await BackupService(
      () => src,
      tempDirectory: () async => Directory('${temp.path}/tmp'),
      databaseFile: () async => srcFile,
    ).export(
      manifest: BackupManifest(
        schemaVersion: src.schemaVersion,
        appVersion: '0.1.0+1',
        exportedAtUtcMs: now,
      ),
      fileName: 'b.zip',
      deliver: (path) async {
        File(path).copySync(backupZip.path);
        return true;
      },
    );
    await src.close();

    container = make();
    await container
        .read(settingsRepositoryProvider)
        .save(AppSettings(onboardingDone: true));
    await container.read(settingsProvider.notifier).load();
  });

  tearDown(() async {
    container.dispose();
    for (final db in opened) {
      await db.close();
    }
    if (temp.existsSync()) await temp.delete(recursive: true);
  });

  BackupRestoreNotifier notifier() =>
      container.read(backupRestoreProvider.notifier);

  test('capture off: the restored readSms and notificationAccessAsked are '
      'reset; the phase goes idle, ready, restoring, idle', () async {
    final phases = <RestorePhase>[];
    container.listen(
      backupRestoreProvider,
      (_, p) => phases.add(p),
      fireImmediately: true,
    );
    picker.zip = backupZip;

    expect(await notifier().pick(), isA<RestorePickReady>());
    expect(incoming().existsSync(), isTrue);
    expect(await notifier().restore(), RestoreOutcome.restored);

    expect(phases, [
      RestorePhase.idle,
      RestorePhase.ready,
      RestorePhase.restoring,
      RestorePhase.idle,
    ]);
    final db = container.read(databaseProvider);
    final stored = await SettingsRepository(db).load();
    expect(stored.onboardingDone, isTrue);
    expect(stored.readSms, isFalse);
    expect(stored.notificationAccessAsked, isFalse);
    expect(container.read(settingsProvider), stored);
    expect(container.read(restoringProvider), isFalse);
    expect(incoming().existsSync(), isFalse);
  });

  test(
    'a step 4–6 failure through the real host rolls back: the original '
    'database is open again, the flag is clear and the lock released',
    () async {
      container.dispose();
      // Windows cannot rename over a file that is still open.
      for (final db in opened) {
        await db.close();
      }
      opened.clear();
      container = make(available: true);
      final db = container.read(databaseProvider);
      await db
          .into(db.categories)
          .insert(
            CategoriesCompanion.insert(
              id: 'cat-original',
              name: 'Original',
              iconKey: 'tag',
              colorToken: 'catFood',
              slug: 'original',
            ),
          );
      await container
          .read(settingsRepositoryProvider)
          .save(AppSettings(onboardingDone: true, readSms: true));
      await container.read(settingsProvider.notifier).load();
      picker.zip = backupZip;
      expect(await notifier().pick(), isA<RestorePickReady>());

      failNextOpen = true;
      expect(await notifier().restore(), RestoreOutcome.rolledBack);

      expect(container.read(backupRestoreProvider), RestorePhase.idle);
      expect(container.read(restoringProvider), isFalse);
      final reopened = container.read(databaseProvider);
      expect(reopened, isNot(same(db)));
      expect(
        [
          for (final c in await reopened.select(reopened.categories).get())
            c.slug,
        ],
        ['original'],
      );
      expect(incoming().existsSync(), isFalse);

      // The drain lock was released: a drain reaches the channel.
      sms.calls.clear();
      await container.read(smsImportNotifierProvider.notifier).drain();
      expect(sms.calls, contains('fetchPending'));
    },
  );

  group('from onboarding (install B not onboarded)', () {
    test('restoring an onboarded backup adopts onboardingDone true', () async {
      await container.read(settingsRepositoryProvider).save(AppSettings());
      await container.read(settingsProvider.notifier).load();
      expect(container.read(settingsProvider).onboardingDone, isFalse);
      picker.zip = backupZip;

      expect(await notifier().pick(), isA<RestorePickReady>());
      expect(await notifier().restore(), RestoreOutcome.restored);

      final stored = await SettingsRepository(container.read(databaseProvider))
          .load();
      expect(stored.onboardingDone, isTrue);
      expect(stored.readSms, isFalse);
      expect(stored.notificationAccessAsked, isFalse);
      expect(container.read(settingsProvider).onboardingDone, isTrue);
      expect(container.read(settingsProvider).readSms, isFalse);
      expect(container.read(settingsProvider).notificationAccessAsked, isFalse);
      expect(container.read(settingsProvider), stored);
    });

    test('a step 4–6 failure leaves onboardingDone false in the provider '
        'and the database', () async {
      container.dispose();
      // Windows cannot rename over a file that is still open.
      for (final db in opened) {
        await db.close();
      }
      opened.clear();
      container = make();
      await container.read(settingsRepositoryProvider).save(AppSettings());
      await container.read(settingsProvider.notifier).load();
      picker.zip = backupZip;
      expect(await notifier().pick(), isA<RestorePickReady>());

      failNextOpen = true;
      expect(await notifier().restore(), RestoreOutcome.rolledBack);

      final stored = await SettingsRepository(container.read(databaseProvider))
          .load();
      expect(stored.onboardingDone, isFalse);
      expect(container.read(settingsProvider).onboardingDone, isFalse);
      expect(container.read(restoringProvider), isFalse);
    });
  });

  test('a cancelled pick changes nothing', () async {
    expect(await notifier().pick(), isA<RestorePickCancelled>());
    expect(picker.picks, 1);
    expect(container.read(backupRestoreProvider), RestorePhase.idle);
    expect(incoming().existsSync(), isFalse);
  });

  test('discard deletes the waiting backup and goes back to idle', () async {
    picker.zip = backupZip;
    expect(await notifier().pick(), isA<RestorePickReady>());
    await notifier().discard();
    expect(container.read(backupRestoreProvider), RestorePhase.idle);
    expect(incoming().existsSync(), isFalse);
    // Nothing waits any more: restore does nothing.
    expect(await notifier().restore(), RestoreOutcome.rolledBack);
    final stored = await SettingsRepository(container.read(databaseProvider))
        .load();
    expect(stored.notificationAccessAsked, isFalse);
    expect(stored.readSms, isFalse);
  });

  test('a file that is not a backup is refused as invalid', () async {
    picker.zip = File('${temp.path}/junk.zip')..writeAsStringSync('junk');
    final pick = await notifier().pick();
    expect(
      pick,
      isA<RestorePickRefused>().having(
        (p) => p.reason,
        'reason',
        RestoreRefusal.invalid,
      ),
    );
    expect(container.read(backupRestoreProvider), RestorePhase.idle);
    expect(incoming().existsSync(), isFalse);
  });

  test('busy: a pick while an export runs, or while a backup waits, does '
      'nothing', () async {
    container.dispose();
    container = make(exportBusy: true);
    picker.zip = backupZip;
    expect(await notifier().pick(), isA<RestorePickCancelled>());
    expect(picker.picks, 0);

    container.dispose();
    container = make();
    expect(await notifier().pick(), isA<RestorePickReady>());
    expect(await notifier().pick(), isA<RestorePickCancelled>());
    expect(picker.picks, 1);
    await notifier().discard();
  });

  test('an existing marker ends in needsRestart without starting', () async {
    File('${temp.path}${Platform.pathSeparator}${BackupService.markerFileName}')
        .writeAsStringSync('1');
    picker.zip = backupZip;
    expect(await notifier().pick(), isA<RestorePickReady>());
    expect(await notifier().restore(), RestoreOutcome.needsRestart);
    expect(container.read(backupRestoreProvider), RestorePhase.needsRestart);
    expect(container.read(restoringProvider), isFalse);
    expect(incoming().existsSync(), isFalse);
  });
}
