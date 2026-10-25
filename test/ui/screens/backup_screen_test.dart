import 'dart:async';

import 'package:budgetmane/data/backup/backup_delivery.dart';
import 'package:budgetmane/data/backup/backup_service.dart';
import 'package:budgetmane/data/db/app_database.dart';
import 'package:budgetmane/data/errors/data_error.dart';
import 'package:budgetmane/data/platform/platform_channel_client.dart';
import 'package:budgetmane/domain/backup/model/backup_manifest.dart';
import 'package:budgetmane/domain/settings/model/app_version.dart';
import 'package:budgetmane/l10n/app_localizations.dart';
import 'package:budgetmane/main.dart';
import 'package:budgetmane/state/about/app_version_provider.dart';
import 'package:budgetmane/state/backup/backup_export_provider.dart';
import 'package:budgetmane/state/clock_provider.dart';
import 'package:budgetmane/state/database_provider.dart';
import 'package:budgetmane/ui/screens/about/register_about.dart';
import 'package:budgetmane/ui/screens/backup/backup_screen.dart';
import 'package:budgetmane/ui/screens/backup/export_choice_sheet.dart';
import 'package:budgetmane/ui/screens/backup/register_backup.dart';
import 'package:budgetmane/ui/screens/settings/register_settings.dart';
import 'package:budgetmane/ui/shell/registrations.dart';
import 'package:budgetmane/ui/shell/shell_entries.dart';
import 'package:budgetmane/ui/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fixed_clock.dart';
import '../../support/onboarded.dart';
import '../../support/still_clock_tick.dart';
import '../../support/test_database.dart';
import '../shell/shell_harness.dart' show english;

/// A [BackupService] that writes nothing and hands a fake path to the
/// delivery, so widget tests stay out of real file I/O.
class _FakeService extends BackupService {
  _FakeService(super.db)
    : super(tempDirectory: () => throw UnimplementedError());

  /// When set, the export fails before delivery with this error.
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
  final calls = <(String, String)>[];

  @override
  Future<bool> share(String path, String name) async {
    calls.add(('share', name));
    return outcome();
  }

  @override
  Future<bool> save(String path, String name) async {
    calls.add(('save', name));
    return outcome();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppLocalizations l10n;

  // 2026-10-25 14:03:09 IST.
  final now = localMs(ist, 2026, 10, 25, 14, 3) + 9000;
  const fileName = 'budgetmane-backup-20261025-140309.zip';

  setUpAll(() async {
    l10n = await english();
  });

  group('registration', () {
    test('Backup is registered at YouOrder.backup, between Settings and '
        'About', () {
      final r = buildRegistrations();
      final ids = [for (final s in r.youSections.entries) s.id];
      final backup = ids.indexOf(kBackupSectionId);
      expect(backup, greaterThan(ids.indexOf(kSettingsSectionId)));
      expect(backup, lessThan(ids.indexOf(kAboutSectionId)));
      expect(
        () => r.addYouSection(
          YouOrder.backup,
          YouSection(id: 'probe', builder: (_) => const SizedBox()),
        ),
        throwsArgumentError,
      );
    });

    group('in the app', () {
      const channel = MethodChannel(kPlatformChannel);
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      late AppDatabase db;
      late ProviderContainer container;

      setUp(() async {
        db = openTestDatabase();
        container = ProviderContainer(
          overrides: [
            databaseProvider.overrideWithValue(db),
            stillClockTickOverride(),
          ],
        );
        await markOnboarded(container);
      });

      tearDown(() async {
        messenger.setMockMethodCallHandler(channel, null);
        container.dispose();
        await db.close();
      });

      testWidgets('the You tab shows Backup between Settings and About; it '
          'pushes the Backup screen', (tester) async {
        messenger.setMockMethodCallHandler(channel, (call) async {
          return switch (call.method) {
            'hasNotify' => false,
            _ => throw MissingPluginException(),
          };
        });
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: BudgetManeApp(registrations: buildRegistrations()),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text(l10n.appTabYou));
        await tester.pumpAndSettle();
        final link = find.text(l10n.backupYouLink);
        await Scrollable.ensureVisible(tester.element(link), alignment: 0.5);
        await tester.pumpAndSettle();
        final y = tester.getTopLeft(link).dy;
        expect(
          y,
          greaterThan(tester.getTopLeft(find.text(l10n.appYouSettings)).dy),
        );
        expect(y, lessThan(tester.getTopLeft(find.text(l10n.aboutYouLink)).dy));
        await tester.tap(link);
        await tester.pumpAndSettle();
        expect(find.byType(BackupScreen), findsOneWidget);
        expect(find.text(l10n.backupTitle), findsOneWidget);
      });
    });
  });

  group('the screen', () {
    late AppDatabase db;
    late _FakeService service;
    late _FakeDelivery delivery;

    setUp(() {
      db = openTestDatabase();
      service = _FakeService(db);
      delivery = _FakeDelivery();
    });

    tearDown(() => db.close());

    Future<void> pumpBackup(WidgetTester tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            clockProvider.overrideWithValue(
              FixedClock(now, offsetAt: fixedZone(ist)),
            ),
            appVersionProvider.overrideWith(
              (ref) async => const AppVersion('0.1.0', 1),
            ),
            backupServiceProvider.overrideWithValue(service),
            backupDeliveryProvider.overrideWithValue(delivery),
          ],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            theme: AppTheme.light,
            home: const BackupScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    Future<void> exportTo(WidgetTester tester, Key option) async {
      await tester.tap(find.byKey(BackupScreen.exportRowKey));
      await tester.pumpAndSettle();
      expect(find.text(l10n.backupExportChoiceTitle), findsOneWidget);
      await tester.tap(find.byKey(option));
      await tester.pumpAndSettle();
    }

    testWidgets('the notice is visible above Export, as one node', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpBackup(tester);
      expect(
        l10n.backupNotice,
        "Backups aren't encrypted. Anyone with the file can read your "
        'spending.',
      );
      expect(find.text(l10n.backupNotice), findsOneWidget);
      expect(
        tester.getBottomLeft(find.byKey(BackupScreen.noticeKey)).dy,
        lessThanOrEqualTo(
          tester.getTopLeft(find.byKey(BackupScreen.exportRowKey)).dy,
        ),
      );
      expect(
        tester.getSemantics(find.byKey(BackupScreen.noticeKey)).label,
        l10n.backupNotice,
      );
      expect(
        tester.getSemantics(find.byKey(BackupScreen.exportRowKey)),
        matchesSemantics(
          label: l10n.backupExport,
          isButton: true,
          hasTapAction: true,
        ),
      );
      handle.dispose();
    });

    testWidgets('Share shows the file name', (tester) async {
      await pumpBackup(tester);
      await exportTo(tester, ExportChoiceSheet.shareKey);
      expect(delivery.calls, [('share', fileName)]);
      expect(find.text(l10n.backupExported(fileName)), findsOneWidget);
    });

    testWidgets('Save to device shows the file name', (tester) async {
      await pumpBackup(tester);
      await exportTo(tester, ExportChoiceSheet.saveKey);
      expect(delivery.calls, [('save', fileName)]);
      expect(find.text(l10n.backupExported(fileName)), findsOneWidget);
    });

    testWidgets('a cancelled delivery shows no snackbar', (tester) async {
      delivery.outcome = () => false;
      await pumpBackup(tester);
      await exportTo(tester, ExportChoiceSheet.shareKey);
      expect(delivery.calls, hasLength(1));
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('dismissing the choice sheet exports nothing', (tester) async {
      await pumpBackup(tester);
      await tester.tap(find.byKey(BackupScreen.exportRowKey));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(find.byType(ExportChoiceSheet), findsNothing);
      expect(delivery.calls, isEmpty);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('a failure shows the localized message', (tester) async {
      service.failure = Exception('disk full');
      await pumpBackup(tester);
      await exportTo(tester, ExportChoiceSheet.saveKey);
      expect(delivery.calls, isEmpty);
      expect(find.text(l10n.backupExportFailed), findsOneWidget);
      expect(find.textContaining('disk full'), findsNothing);
    });

    testWidgets('a delivery failure shows the localized message', (
      tester,
    ) async {
      delivery.outcome = () => throw const FormatException('plugin');
      await pumpBackup(tester);
      await exportTo(tester, ExportChoiceSheet.shareKey);
      expect(find.text(l10n.backupExportFailed), findsOneWidget);
    });

    testWidgets('a tap while exporting is ignored', (tester) async {
      final release = Completer<bool>();
      delivery.outcome = () => release.future;
      await pumpBackup(tester);
      await exportTo(tester, ExportChoiceSheet.shareKey);
      await tester.tap(find.byKey(BackupScreen.exportRowKey));
      await tester.pumpAndSettle();
      expect(find.byType(ExportChoiceSheet), findsNothing);
      release.complete(true);
      await tester.pumpAndSettle();
      expect(delivery.calls, hasLength(1));
      expect(find.text(l10n.backupExported(fileName)), findsOneWidget);
    });

    group('at a text scale of 2.0', () {
      setUp(() {
        TestWidgetsFlutterBinding
                .instance
                .platformDispatcher
                .textScaleFactorTestValue =
            2.0;
      });
      tearDown(() {
        TestWidgetsFlutterBinding.instance.platformDispatcher
            .clearTextScaleFactorTestValue();
      });

      testWidgets('the screen, the sheet and the snackbar do not overflow', (
        tester,
      ) async {
        final handle = tester.ensureSemantics();
        tester.view.devicePixelRatio = 3;
        tester.view.physicalSize = const Size(360 * 3, 740 * 3);
        addTearDown(tester.view.reset);
        await pumpBackup(tester);
        expect(
          MediaQuery.textScalerOf(tester.element(find.byType(BackupScreen)))
              .scale(10),
          20,
        );
        expect(tester.takeException(), isNull);
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

        // The notice wraps; Export may sit below the fold, still tappable.
        await tester.ensureVisible(find.byKey(BackupScreen.exportRowKey));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(BackupScreen.exportRowKey));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await tester.tap(find.byKey(ExportChoiceSheet.saveKey));
        await tester.pumpAndSettle();
        expect(find.text(l10n.backupExported(fileName)), findsOneWidget);
        expect(tester.takeException(), isNull);
        handle.dispose();
      });
    });
  });
}
