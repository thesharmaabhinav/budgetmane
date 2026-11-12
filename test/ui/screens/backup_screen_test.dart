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
import 'package:budgetmane/state/commands/restore_command.dart';
import 'package:budgetmane/state/database_provider.dart';
import 'package:budgetmane/ui/screens/about/register_about.dart';
import 'package:budgetmane/ui/screens/backup/backup_screen.dart';
import 'package:budgetmane/ui/screens/backup/export_choice_sheet.dart';
import 'package:budgetmane/ui/screens/backup/register_backup.dart';
import 'package:budgetmane/ui/screens/backup/restore_confirm_dialog.dart';
import 'package:budgetmane/ui/screens/backup/restoring_screen.dart';
import 'package:budgetmane/ui/screens/settings/register_settings.dart';
import 'package:budgetmane/ui/shell/registrations.dart';
import 'package:budgetmane/ui/shell/shell_entries.dart';
import 'package:budgetmane/ui/shell/shell_navigation.dart';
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
  _FakeService(AppDatabase db)
    : super(
        () => db,
        tempDirectory: () => throw UnimplementedError(),
        databaseFile: () => throw UnimplementedError(),
      );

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

/// A restore flow that answers [pickResult] and, after [gate], [outcome].
class _FakeRestore extends BackupRestoreNotifier {
  RestorePick pickResult = const RestorePickReady();
  RestoreOutcome outcome = RestoreOutcome.restored;
  Completer<void>? gate;
  int discards = 0;
  int restores = 0;

  @override
  Future<RestorePick> pick() async {
    if (pickResult is RestorePickReady) state = RestorePhase.ready;
    return pickResult;
  }

  @override
  Future<void> discard() async {
    discards++;
    state = RestorePhase.idle;
  }

  @override
  Future<RestoreOutcome> restore() async {
    restores++;
    state = RestorePhase.restoring;
    await gate?.future;
    state = outcome == RestoreOutcome.needsRestart
        ? RestorePhase.needsRestart
        : RestorePhase.idle;
    return outcome;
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

/// Scrolls the Backup screen until the row with [key] is built and
/// visible; at a large text scale it sits below the lazy list's extent.
Future<void> scrollTo(WidgetTester tester, Key key) async {
  await tester.scrollUntilVisible(
    find.byKey(key),
    100,
    scrollable: find
        .descendant(
          of: find.byType(BackupScreen),
          matching: find.byType(Scrollable),
        )
        .first,
  );
  await tester.ensureVisible(find.byKey(key));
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

    testWidgets('under the notice: "No backup yet", then the local date of '
        'the backup after an export', (tester) async {
      await pumpBackup(tester);
      final line = find.byKey(BackupScreen.lastBackupKey);
      expect(l10n.backupLastNever, 'No backup yet');
      expect(tester.widget<Text>(line).data, l10n.backupLastNever);
      expect(
        tester.getTopLeft(line).dy,
        greaterThanOrEqualTo(
          tester.getBottomLeft(find.byKey(BackupScreen.noticeKey)).dy,
        ),
      );
      expect(
        tester.getBottomLeft(line).dy,
        lessThanOrEqualTo(
          tester.getTopLeft(find.byKey(BackupScreen.exportRowKey)).dy,
        ),
      );

      await exportTo(tester, ExportChoiceSheet.saveKey);
      expect(l10n.backupLastAt('Oct 25, 2026'), 'Last backup: Oct 25, 2026');
      expect(tester.widget<Text>(line).data, l10n.backupLastAt('Oct 25, 2026'));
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
        await scrollTo(tester, BackupScreen.exportRowKey);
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

  group('restore', () {
    late AppDatabase db;
    late _FakeRestore restore;
    late List<String> selected;
    final navigator = GlobalKey<NavigatorState>();
    const homeKey = ValueKey('home');

    setUp(() {
      db = openTestDatabase();
      restore = _FakeRestore();
      selected = [];
    });

    tearDown(() => db.close());

    /// A Home page with the Backup screen pushed over it, under a
    /// [ShellNavigation] that records tab switches.
    Future<void> pumpRestore(WidgetTester tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            backupServiceProvider.overrideWithValue(_FakeService(db)),
            backupRestoreProvider.overrideWith(() => restore),
          ],
          child: ShellNavigation(
            onSelectTab: selected.add,
            child: MaterialApp(
              navigatorKey: navigator,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              theme: AppTheme.light,
              home: const Scaffold(key: homeKey, body: SizedBox.expand()),
            ),
          ),
        ),
      );
      unawaited(
        navigator.currentState!.push(
          MaterialPageRoute<void>(builder: (_) => const BackupScreen()),
        ),
      );
      await tester.pumpAndSettle();
    }

    /// Taps Restore and lets the confirmation open.
    Future<void> tapRestore(WidgetTester tester) async {
      await tester.tap(find.byKey(BackupScreen.restoreRowKey));
      await tester.pumpAndSettle();
    }

    /// Pumps frames without settling (the spinner never settles).
    Future<void> frames(WidgetTester tester) async {
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    testWidgets('the Restore row sits under Export, labelled', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpRestore(tester);
      expect(l10n.backupRestore, 'Restore a backup');
      expect(
        tester.getTopLeft(find.byKey(BackupScreen.restoreRowKey)).dy,
        greaterThanOrEqualTo(
          tester.getBottomLeft(find.byKey(BackupScreen.exportRowKey)).dy,
        ),
      );
      expect(
        tester.getSemantics(find.byKey(BackupScreen.restoreRowKey)),
        matchesSemantics(
          label: l10n.backupRestore,
          isButton: true,
          hasTapAction: true,
        ),
      );
      handle.dispose();
    });

    testWidgets('a newer backup shows the update message; nothing else '
        'happens', (tester) async {
      restore.pickResult = const RestorePickRefused(RestoreRefusal.newer);
      await pumpRestore(tester);
      await tapRestore(tester);
      expect(
        l10n.backupRestoreNewer,
        'This backup is from a newer BudgetMane. Update the app first.',
      );
      expect(find.text(l10n.backupRestoreNewer), findsOneWidget);
      expect(find.byKey(RestoreConfirmDialog.dialogKey), findsNothing);
      expect(restore.restores, 0);
    });

    testWidgets('a file that is not a backup shows the invalid message', (
      tester,
    ) async {
      restore.pickResult = const RestorePickRefused(RestoreRefusal.invalid);
      await pumpRestore(tester);
      await tapRestore(tester);
      expect(find.text(l10n.backupRestoreInvalid), findsOneWidget);
      expect(find.byKey(RestoreConfirmDialog.dialogKey), findsNothing);
    });

    testWidgets('a cancelled pick shows nothing', (tester) async {
      restore.pickResult = const RestorePickCancelled();
      await pumpRestore(tester);
      await tapRestore(tester);
      expect(find.byType(SnackBar), findsNothing);
      expect(find.byKey(RestoreConfirmDialog.dialogKey), findsNothing);
    });

    testWidgets('the confirmation copy; Cancel changes nothing', (
      tester,
    ) async {
      await pumpRestore(tester);
      await tapRestore(tester);
      expect(find.byKey(RestoreConfirmDialog.dialogKey), findsOneWidget);
      expect(find.text(l10n.backupRestoreConfirmTitle), findsOneWidget);
      expect(
        l10n.backupRestoreConfirmBody,
        'Restoring replaces everything on this phone.',
      );
      expect(find.text(l10n.backupRestoreConfirmBody), findsOneWidget);
      expect(find.text(l10n.backupRestoreConfirmSms), findsOneWidget);
      expect(find.text(l10n.backupRestoreConfirm), findsOneWidget);
      expect(find.text(l10n.backupRestoreCancel), findsOneWidget);

      // A tap outside does not dismiss it.
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect(find.byKey(RestoreConfirmDialog.dialogKey), findsOneWidget);

      await tester.tap(find.byKey(RestoreConfirmDialog.cancelKey));
      await tester.pumpAndSettle();
      expect(find.byKey(RestoreConfirmDialog.dialogKey), findsNothing);
      expect(restore.discards, 1);
      expect(restore.restores, 0);
      expect(find.byType(SnackBar), findsNothing);
      expect(find.byType(BackupScreen), findsOneWidget);
    });

    testWidgets('back on the confirmation cancels', (tester) async {
      await pumpRestore(tester);
      await tapRestore(tester);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byKey(RestoreConfirmDialog.dialogKey), findsNothing);
      expect(restore.discards, 1);
      expect(restore.restores, 0);
      expect(find.byType(BackupScreen), findsOneWidget);
    });

    testWidgets('confirm shows Restoring…, consumes back, then selects Home '
        'with "Backup restored"', (tester) async {
      final handle = tester.ensureSemantics();
      final gate = restore.gate = Completer<void>();
      await pumpRestore(tester);
      await tapRestore(tester);
      await tester.tap(find.byKey(RestoreConfirmDialog.confirmKey));
      await frames(tester);

      expect(find.byType(RestoringScreen), findsOneWidget);
      expect(find.text(l10n.backupRestoring), findsOneWidget);
      expect(
        tester.getSemantics(find.byKey(RestoringScreen.restoringKey)),
        matchesSemantics(label: l10n.backupRestoring, isLiveRegion: true),
      );
      await tester.binding.handlePopRoute();
      await frames(tester);
      expect(find.byType(RestoringScreen), findsOneWidget);

      gate.complete();
      await tester.pumpAndSettle();
      expect(find.byType(RestoringScreen), findsNothing);
      expect(find.byType(BackupScreen), findsNothing);
      expect(find.byKey(homeKey), findsOneWidget);
      expect(selected, [TabId.home]);
      expect(find.text(l10n.backupRestored), findsOneWidget);
      handle.dispose();
    });

    testWidgets('restored with errors lands on Home with the warning', (
      tester,
    ) async {
      restore.outcome = RestoreOutcome.restoredWithErrors;
      await pumpRestore(tester);
      await tapRestore(tester);
      await tester.tap(find.byKey(RestoreConfirmDialog.confirmKey));
      await tester.pumpAndSettle();
      expect(selected, [TabId.home]);
      expect(find.text(l10n.backupRestoreFinishFailed), findsOneWidget);
    });

    testWidgets('a rollback returns to Backup with the failure message', (
      tester,
    ) async {
      restore.outcome = RestoreOutcome.rolledBack;
      await pumpRestore(tester);
      await tapRestore(tester);
      await tester.tap(find.byKey(RestoreConfirmDialog.confirmKey));
      await tester.pumpAndSettle();
      expect(find.byType(RestoringScreen), findsNothing);
      expect(find.byType(BackupScreen), findsOneWidget);
      expect(selected, isEmpty);
      expect(find.text(l10n.backupRestoreFailed), findsOneWidget);
    });

    testWidgets('needsRestart keeps the restart screen, back consumed', (
      tester,
    ) async {
      restore.outcome = RestoreOutcome.needsRestart;
      await pumpRestore(tester);
      await tapRestore(tester);
      await tester.tap(find.byKey(RestoreConfirmDialog.confirmKey));
      await tester.pumpAndSettle();
      expect(find.byType(RestoringScreen), findsOneWidget);
      expect(find.text(l10n.backupRestoreRestart), findsOneWidget);
      expect(find.text(l10n.backupRestoring), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(RestoringScreen), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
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

      testWidgets('the confirmation and the restoring screen do not '
          'overflow', (tester) async {
        final handle = tester.ensureSemantics();
        tester.view.devicePixelRatio = 3;
        tester.view.physicalSize = const Size(360 * 3, 740 * 3);
        addTearDown(tester.view.reset);
        restore.outcome = RestoreOutcome.needsRestart;
        final gate = restore.gate = Completer<void>();
        await pumpRestore(tester);
        await scrollTo(tester, BackupScreen.restoreRowKey);
        await tester.pumpAndSettle();
        await tapRestore(tester);
        expect(tester.takeException(), isNull);
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await tester.ensureVisible(find.byKey(RestoreConfirmDialog.confirmKey));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(RestoreConfirmDialog.confirmKey));
        await frames(tester);
        expect(find.text(l10n.backupRestoring), findsOneWidget);
        expect(tester.takeException(), isNull);
        gate.complete();
        await tester.pumpAndSettle();
        expect(find.text(l10n.backupRestoreRestart), findsOneWidget);
        expect(tester.takeException(), isNull);
        handle.dispose();
      });
    });
  });
}
