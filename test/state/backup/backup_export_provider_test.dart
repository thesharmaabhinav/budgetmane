import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:budgetmane/data/backup/backup_delivery.dart';
import 'package:budgetmane/data/backup/backup_service.dart';
import 'package:budgetmane/data/db/app_database.dart';
import 'package:budgetmane/data/platform/platform_channel_client.dart';
import 'package:budgetmane/data/repositories/settings_repository.dart';
import 'package:budgetmane/domain/backup/model/backup_target.dart';
import 'package:budgetmane/domain/settings/model/app_settings.dart';
import 'package:budgetmane/state/backup/backup_export_provider.dart';
import 'package:budgetmane/state/clock_provider.dart';
import 'package:budgetmane/state/database_provider.dart';
import 'package:budgetmane/state/settings/settings_provider.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../data/repositories/settings_repository_test.dart'
    show failSettingsWrites;
import '../../support/fixed_clock.dart';
import '../../support/test_database.dart';

/// A [BackupDelivery] that records each call and answers with [outcome].
class FakeDelivery implements BackupDelivery {
  /// What the next delivery completes with; a thrown error fails it.
  FutureOr<bool> Function() outcome = () => true;

  final calls = <(String target, String name, Map<String, Object?> manifest)>[];

  Future<bool> _deliver(String target, String path, String name) async {
    final archive = ZipDecoder().decodeBytes(await File(path).readAsBytes());
    final manifest = jsonDecode(
      utf8.decode(archive.findFile(BackupService.manifestEntry)!.content),
    ) as Map<String, Object?>;
    calls.add((target, name, manifest));
    return outcome();
  }

  @override
  Future<bool> share(String path, String name) => _deliver('share', path, name);

  @override
  Future<bool> save(String path, String name) => _deliver('save', path, name);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel(kPlatformChannel);
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  // 2026-10-25 14:03:09 IST.
  final now = localMs(ist, 2026, 10, 25, 14, 3) + 9000;
  const fileName = 'budgetmane-backup-20261025-140309.zip';

  late AppDatabase db;
  late Directory temp;
  late FakeDelivery delivery;
  late ProviderContainer container;

  void mockVersion() =>
      messenger.setMockMethodCallHandler(channel, (call) async {
        return switch (call.method) {
          'appVersion' => {'name': '0.1.0', 'buildNumber': 1},
          _ => throw MissingPluginException(),
        };
      });

  bool exportDirEmpty() {
    final dir = Directory('${temp.path}/${BackupService.exportFolder}');
    return !dir.existsSync() || dir.listSync().isEmpty;
  }

  setUp(() async {
    db = openTestDatabase();
    temp = await Directory.systemTemp.createTemp('backup_export_test');
    delivery = FakeDelivery();
    container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        clockProvider.overrideWithValue(
          FixedClock(now, offsetAt: fixedZone(ist)),
        ),
        backupServiceProvider.overrideWith(
          (ref) => BackupService(
            () => db,
            tempDirectory: () async => temp,
            databaseFile: () async => File('${temp.path}/budgetmane.sqlite'),
          ),
        ),
        backupDeliveryProvider.overrideWithValue(delivery),
      ],
    );
  });

  tearDown(() async {
    messenger.setMockMethodCallHandler(channel, null);
    container.dispose();
    await db.close();
    if (temp.existsSync()) await temp.delete(recursive: true);
  });

  BackupExportNotifier notifier() =>
      container.read(backupExportProvider.notifier);

  test('Share completes with the file name and the manifest', () async {
    mockVersion();
    final result = await notifier().export(BackupTarget.share);
    expect(result, isA<ExportDone>());
    expect((result as ExportDone).fileName, fileName);
    expect(delivery.calls, hasLength(1));
    final (target, name, manifest) = delivery.calls.single;
    expect(target, 'share');
    expect(name, fileName);
    expect(manifest, {
      'format': 1,
      'schemaVersion': 4,
      'appVersion': '0.1.0+1',
      'exportedAt': DateTime.fromMillisecondsSinceEpoch(
        now,
        isUtc: true,
      ).toIso8601String(),
    });
    expect(manifest['exportedAt'], '2026-10-25T08:33:09.000Z');
    expect(container.read(backupExportProvider), isFalse);
    expect(exportDirEmpty(), isTrue);
  });

  test('Save goes to the save dialog', () async {
    mockVersion();
    final result = await notifier().export(BackupTarget.save);
    expect((result as ExportDone).fileName, fileName);
    expect(delivery.calls.single.$1, 'save');
  });

  test('a cancelled delivery is ExportCancelled', () async {
    mockVersion();
    delivery.outcome = () => false;
    expect(await notifier().export(BackupTarget.share), isA<ExportCancelled>());
    expect(container.read(backupExportProvider), isFalse);
    expect(exportDirEmpty(), isTrue);
  });

  test('a delivery failure is ExportFailed', () async {
    mockVersion();
    delivery.outcome = () => throw const FileSystemException('no space');
    expect(await notifier().export(BackupTarget.save), isA<ExportFailed>());
    expect(container.read(backupExportProvider), isFalse);
    expect(exportDirEmpty(), isTrue);
  });

  test('a second export while one runs is ExportBusy', () async {
    mockVersion();
    final release = Completer<bool>();
    delivery.outcome = () => release.future;
    final first = notifier().export(BackupTarget.share);
    expect(container.read(backupExportProvider), isTrue);
    expect(await notifier().export(BackupTarget.save), isA<ExportBusy>());
    // Wait until the first export reaches the delivery.
    while (delivery.calls.isEmpty) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    release.complete(true);
    expect(await first, isA<ExportDone>());
    expect(delivery.calls, hasLength(1));
    expect(container.read(backupExportProvider), isFalse);
  });

  group('the last backup', () {
    Future<AppSettings> stored() => SettingsRepository(db).load();

    test(
      'ExportDone records the manifest time and clears the snooze',
      () async {
        mockVersion();
        await SettingsRepository(db)
            .save(AppSettings(backupNudgeSnoozedUntil: now + 1000));
        expect(await notifier().export(BackupTarget.save), isA<ExportDone>());
        expect(container.read(settingsProvider).lastBackupAt, now);
        expect(
          container.read(settingsProvider).backupNudgeSnoozedUntil,
          isNull,
        );
        expect((await stored()).lastBackupAt, now);
        expect((await stored()).backupNudgeSnoozedUntil, isNull);
      },
    );

    test('a cancelled or failed export records nothing', () async {
      mockVersion();
      delivery.outcome = () => false;
      expect(
        await notifier().export(BackupTarget.share),
        isA<ExportCancelled>(),
      );
      delivery.outcome = () => throw const FileSystemException('no space');
      expect(await notifier().export(BackupTarget.save), isA<ExportFailed>());
      expect(container.read(settingsProvider).lastBackupAt, isNull);
      expect((await stored()).lastBackupAt, isNull);
    });

    test('a failed record still completes ExportDone', () async {
      mockVersion();
      await failSettingsWrites(db);
      final result = await notifier().export(BackupTarget.save);
      expect(result, isA<ExportDone>());
      expect(container.read(settingsProvider).lastBackupAt, isNull);
      expect(container.read(backupExportProvider), isFalse);
    });
  });

  test('a channel failure writes appVersion "unknown"', () async {
    // No handler: the version call fails.
    final result = await notifier().export(BackupTarget.share);
    expect(result, isA<ExportDone>());
    expect(delivery.calls.single.$3['appVersion'], 'unknown');
  });
}
