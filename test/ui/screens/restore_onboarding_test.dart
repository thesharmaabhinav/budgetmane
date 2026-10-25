import 'dart:async';

import 'package:budgetmane/data/db/app_database.dart';
import 'package:budgetmane/data/repositories/settings_repository.dart';
import 'package:budgetmane/domain/money/model/money.dart';
import 'package:budgetmane/domain/settings/model/app_settings.dart';
import 'package:budgetmane/l10n/app_localizations.dart';
import 'package:budgetmane/main.dart';
import 'package:budgetmane/state/budget/budget_repository_provider.dart';
import 'package:budgetmane/state/categories/categories_provider.dart';
import 'package:budgetmane/state/clock_provider.dart';
import 'package:budgetmane/state/commands/restore_command.dart';
import 'package:budgetmane/state/database_provider.dart';
import 'package:budgetmane/state/registries/onboarding_step_registry.dart';
import 'package:budgetmane/state/settings/settings_provider.dart';
import 'package:budgetmane/state/sms/sms_capture_available_provider.dart';
import 'package:budgetmane/ui/screens/backup/register_restore_onboarding.dart';
import 'package:budgetmane/ui/screens/backup/restore_confirm_dialog.dart';
import 'package:budgetmane/ui/screens/backup/restore_onboarding_step.dart';
import 'package:budgetmane/ui/screens/backup/restoring_screen.dart';
import 'package:budgetmane/ui/screens/home/health_card.dart';
import 'package:budgetmane/ui/screens/home/home_screen.dart';
import 'package:budgetmane/ui/screens/inbox/inbox_screen.dart';
import 'package:budgetmane/ui/screens/onboarding/onboarding_screen.dart';
import 'package:budgetmane/ui/screens/onboarding/onboarding_steps.dart';
import 'package:budgetmane/ui/shell/app_shell.dart';
import 'package:budgetmane/ui/shell/nav_pill.dart';
import 'package:budgetmane/ui/shell/registrations.dart';
import 'package:budgetmane/ui/widgets/sms_capture_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_sms_channels.dart';
import '../../support/fixed_clock.dart';
import '../../support/still_clock_tick.dart';
import '../../support/test_database.dart';
import '../shell/shell_harness.dart' show english;

/// A restore flow that answers [pickResult] and, after [gate], [outcome].
///
/// When [adopts] is true, a `restored` or `restoredWithErrors` restore
/// mirrors Story 6.4's steps 6–7: it stores onboarded settings with SMS
/// capture off (no notification access) plus one budget, and adopts them.
class _FakeRestore extends BackupRestoreNotifier {
  RestorePick pickResult = const RestorePickReady();
  RestoreOutcome outcome = RestoreOutcome.restored;
  bool adopts = true;
  Completer<void>? gate;
  int picks = 0;
  int discards = 0;
  int restores = 0;
  String? budgetId;

  static final restored = AppSettings(onboardingDone: true, readSms: false);

  @override
  Future<RestorePick> pick() async {
    picks++;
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
    if (adopts &&
        (outcome == RestoreOutcome.restored ||
            outcome == RestoreOutcome.restoredWithErrors)) {
      final db = ref.read(databaseProvider);
      final category = (await db.select(db.categories).get()).first;
      budgetId =
          (await ref
                  .read(budgetRepositoryProvider)
                  .create(
                    categoryId: category.id,
                    limit: Money(500000, 'INR'),
                    carryPenalty: false,
                  ))
              .id;
      await ref.read(settingsRepositoryProvider).save(restored);
      ref.read(settingsProvider.notifier).adopt(restored);
    }
    state = outcome == RestoreOutcome.needsRestart
        ? RestorePhase.needsRestart
        : RestorePhase.idle;
    return outcome;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // 2026-10-25 14:03 IST.
  final now = localMs(ist, 2026, 10, 25, 14, 3);

  late AppLocalizations l10n;
  late AppDatabase db;
  late _FakeRestore restore;
  late List<MethodCall> platformCalls;
  ProviderContainer? container;

  setUpAll(() async {
    l10n = await english();
  });

  setUp(() {
    db = openTestDatabase();
    restore = _FakeRestore();
    platformCalls = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          platformCalls.add(call);
          return null;
        });
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
    container?.dispose();
    container = null;
    await db.close();
  });

  ProviderContainer c() => container!;

  /// A fresh install as `bootstrap` builds it: categories seeded, empty
  /// settings loaded (not onboarded), SMS capture off.
  Future<void> boot(WidgetTester tester) async {
    await tester.runAsync(() async {
      final created = container = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(db),
          stillClockTickOverride(),
          clockProvider.overrideWithValue(
            FixedClock(now, offsetAt: fixedZone(ist)),
          ),
          ...fakeSmsChannelOverrides(
            FakePlatformChannel(),
            FakeSmsChannel(status: captureStatus(listenerEnabled: false)),
          ),
          backupRestoreProvider.overrideWith(() => restore),
        ],
      );
      await created.read(categoryRepositoryProvider).seedIfEmpty();
      await created.read(settingsProvider.notifier).load();
      try {
        await created.read(smsCaptureAvailableProvider.future);
      } on Object {
        // Shown as an AsyncError.
      }
      await pumpEventQueue();
    });
  }

  Future<void> pumpApp(WidgetTester tester) async {
    await boot(tester);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: c(),
        child: BudgetManeApp(registrations: buildRegistrations()),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tapKey(WidgetTester tester, Key key) async {
    await tester.ensureVisible(find.byKey(key));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(key));
    await tester.pumpAndSettle();
  }

  Future<void> tapRestore(WidgetTester tester) =>
      tapKey(tester, RestoreOnboardingStep.restoreRowKey);

  /// Pumps frames without settling (the spinner never settles).
  Future<void> frames(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<AppSettings> stored(WidgetTester tester) async =>
      (await tester.runAsync(() => SettingsRepository(db).load()))!;

  Finder progress(int current, int total) =>
      find.text(l10n.onboardingProgress(current, total));

  /// Still on onboarding's first step, not onboarded in the provider or the
  /// database.
  Future<void> expectFirstStep(WidgetTester tester) async {
    expect(find.byType(OnboardingScreen), findsOneWidget);
    expect(find.byType(AppShell), findsNothing);
    expect(find.byType(RestoringScreen), findsNothing);
    expect(find.byKey(RestoreConfirmDialog.dialogKey), findsNothing);
    expect(find.byType(RestoreOnboardingStep), findsOneWidget);
    expect(progress(1, 4), findsOneWidget);
    expect(c().read(settingsProvider).onboardingDone, isFalse);
    expect((await stored(tester)).onboardingDone, isFalse);
  }

  /// Next still starts setup: the period day step follows.
  Future<void> expectNextStartsSetup(WidgetTester tester) async {
    await tapKey(tester, OnboardingScreen.nextKey);
    expect(progress(2, 4), findsOneWidget);
    expect(find.byType(PeriodDayStep), findsOneWidget);
  }

  group('registration', () {
    test('the restore step is first in both flavors, at '
        'OnboardingOrder.restore, with no write', () {
      for (final smsCapture in [false, true]) {
        final steps = buildRegistrations(smsCapture: smsCapture)
            .onboarding
            .steps;
        expect(steps.first.id, kRestoreOnboardingStepId);
        expect(steps.first.order, OnboardingOrder.restore);
        expect(steps.first.write, isNull);
        expect(
          steps.where((s) => s.id == kRestoreOnboardingStepId),
          hasLength(1),
        );
      }
    });

    test('OnboardingOrder.restore is taken', () {
      final r = buildRegistrations();
      expect(
        () => r.onboarding.register(
          OnboardingStep(
            id: 'probe',
            order: OnboardingOrder.restore,
            widget: (_) => const SizedBox(),
          ),
        ),
        throwsArgumentError,
      );
    });
  });

  testWidgets('the first screen: a header title, the body, the Restore row; '
      'Next leads to the period step', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpApp(tester);
    expect(l10n.backupOnboardingTitle, 'Welcome to BudgetMane');
    expect(progress(1, 4), findsOneWidget);
    expect(
      tester.getSemantics(find.text(l10n.backupOnboardingTitle)),
      isSemantics(label: l10n.backupOnboardingTitle, isHeader: true),
    );
    expect(find.text(l10n.backupOnboardingBody), findsOneWidget);
    expect(
      tester.getSemantics(find.byKey(RestoreOnboardingStep.restoreRowKey)),
      matchesSemantics(
        label: l10n.backupRestore,
        isButton: true,
        hasTapAction: true,
      ),
    );
    expect(find.byKey(OnboardingScreen.backKey), findsNothing);
    await expectNextStartsSetup(tester);
    expect(restore.picks, 0);
    handle.dispose();
  });

  testWidgets('back on the first step exits the app', (tester) async {
    await pumpApp(tester);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(
      platformCalls.any((call) => call.method == 'SystemNavigator.pop'),
      isTrue,
    );
  });

  group('the restore row', () {
    testWidgets('a cancelled pick stays on step 1 with no snackbar', (
      tester,
    ) async {
      restore.pickResult = const RestorePickCancelled();
      await pumpApp(tester);
      await tapRestore(tester);
      expect(restore.picks, 1);
      expect(find.byType(SnackBar), findsNothing);
      await expectFirstStep(tester);
      await expectNextStartsSetup(tester);
    });

    testWidgets('Cancel on the confirmation stays on step 1', (tester) async {
      await pumpApp(tester);
      await tapRestore(tester);
      expect(find.byKey(RestoreConfirmDialog.dialogKey), findsOneWidget);
      await tapKey(tester, RestoreConfirmDialog.cancelKey);
      expect(restore.discards, 1);
      expect(restore.restores, 0);
      expect(find.byType(SnackBar), findsNothing);
      await expectFirstStep(tester);
    });

    testWidgets('back on the confirmation cancels; it does not exit', (
      tester,
    ) async {
      await pumpApp(tester);
      await tapRestore(tester);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(restore.discards, 1);
      expect(restore.restores, 0);
      expect(
        platformCalls.any((call) => call.method == 'SystemNavigator.pop'),
        isFalse,
      );
      await expectFirstStep(tester);
    });

    testWidgets('a newer backup: the update message on step 1; a retry '
        'reaches the confirmation', (tester) async {
      restore.pickResult = const RestorePickRefused(RestoreRefusal.newer);
      await pumpApp(tester);
      await tapRestore(tester);
      expect(find.text(l10n.backupRestoreNewer), findsOneWidget);
      await expectFirstStep(tester);

      restore.pickResult = const RestorePickReady();
      await tapRestore(tester);
      expect(find.byKey(RestoreConfirmDialog.dialogKey), findsOneWidget);
      await tapKey(tester, RestoreConfirmDialog.cancelKey);
      await expectFirstStep(tester);
      await expectNextStartsSetup(tester);
    });

    testWidgets('a file that is not a backup: the invalid message on '
        'step 1', (tester) async {
      restore.pickResult = const RestorePickRefused(RestoreRefusal.invalid);
      await pumpApp(tester);
      await tapRestore(tester);
      expect(find.text(l10n.backupRestoreInvalid), findsOneWidget);
      expect(restore.restores, 0);
      await expectFirstStep(tester);
    });

    testWidgets('a rollback: the Restoring screen closes, the failure '
        'message on step 1; the row works again', (tester) async {
      restore.outcome = RestoreOutcome.rolledBack;
      await pumpApp(tester);
      await tapRestore(tester);
      await tapKey(tester, RestoreConfirmDialog.confirmKey);
      expect(find.text(l10n.backupRestoreFailed), findsOneWidget);
      await expectFirstStep(tester);

      await tapRestore(tester);
      expect(find.byKey(RestoreConfirmDialog.dialogKey), findsOneWidget);
      await tapKey(tester, RestoreConfirmDialog.cancelKey);
      await expectNextStartsSetup(tester);
    });

    testWidgets('needsRestart keeps the restart screen, back consumed', (
      tester,
    ) async {
      restore.outcome = RestoreOutcome.needsRestart;
      await pumpApp(tester);
      await tapRestore(tester);
      await tapKey(tester, RestoreConfirmDialog.confirmKey);
      expect(find.byType(RestoringScreen), findsOneWidget);
      expect(find.text(l10n.backupRestoreRestart), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(RestoringScreen), findsOneWidget);
      expect(
        platformCalls.any((call) => call.method == 'SystemNavigator.pop'),
        isFalse,
      );
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('restored: Restoring… consumes back, then the shell on Home '
        'with the restored budget and "Backup restored"', (tester) async {
      final gate = restore.gate = Completer<void>();
      await pumpApp(tester);
      await tapRestore(tester);
      await tester.tap(find.byKey(RestoreConfirmDialog.confirmKey));
      await frames(tester);

      expect(find.byType(RestoringScreen), findsOneWidget);
      expect(find.text(l10n.backupRestoring), findsOneWidget);
      await tester.binding.handlePopRoute();
      await frames(tester);
      expect(find.byType(RestoringScreen), findsOneWidget);
      expect(
        platformCalls.any((call) => call.method == 'SystemNavigator.pop'),
        isFalse,
      );

      gate.complete();
      await tester.pumpAndSettle();
      expect(find.byType(RestoringScreen), findsNothing);
      expect(find.byType(OnboardingScreen), findsNothing);
      expect(find.byType(AppShell), findsOneWidget);
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(find.byKey(HealthCard.barKey(restore.budgetId!)), findsOneWidget);
      expect(find.text(l10n.backupRestored), findsOneWidget);
      expect(c().read(settingsProvider).onboardingDone, isTrue);
      expect((await stored(tester)).onboardingDone, isTrue);
    });

    testWidgets('capture lost: after a restore the Inbox shows the SMS '
        'capture card with Turn on and Paste SMS', (tester) async {
      tester.view.devicePixelRatio = 2;
      tester.view.physicalSize = const Size(400 * 2, 1600 * 2);
      addTearDown(tester.view.reset);
      await pumpApp(tester);
      await tapRestore(tester);
      await tapKey(tester, RestoreConfirmDialog.confirmKey);
      expect(find.byType(AppShell), findsOneWidget);
      expect(c().read(settingsProvider).readSms, isFalse);
      expect((await stored(tester)).readSms, isFalse);

      await tester.tap(
        find.descendant(
          of: find.byType(NavPill),
          matching: find.text(l10n.smsTab),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(InboxScreen), findsOneWidget);
      expect(find.byType(SmsCaptureCard), findsOneWidget);
      expect(find.byKey(SmsCaptureCard.turnOnKey), findsOneWidget);
      expect(find.byKey(SmsCaptureCard.pasteKey), findsOneWidget);
    });

    testWidgets('restored with errors, settings adopted: the shell with the '
        'warning', (tester) async {
      restore.outcome = RestoreOutcome.restoredWithErrors;
      await pumpApp(tester);
      await tapRestore(tester);
      await tapKey(tester, RestoreConfirmDialog.confirmKey);
      expect(find.byType(RestoringScreen), findsNothing);
      expect(find.byType(AppShell), findsOneWidget);
      expect(find.text(l10n.backupRestoreFinishFailed), findsOneWidget);
    });

    testWidgets('restored with errors, settings not adopted: onboarding '
        'with the warning', (tester) async {
      restore
        ..outcome = RestoreOutcome.restoredWithErrors
        ..adopts = false;
      await pumpApp(tester);
      await tapRestore(tester);
      await tapKey(tester, RestoreConfirmDialog.confirmKey);
      expect(find.text(l10n.backupRestoreFinishFailed), findsOneWidget);
      await expectFirstStep(tester);
    });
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

    testWidgets('the step does not overflow on a small phone', (tester) async {
      final handle = tester.ensureSemantics();
      tester.view.devicePixelRatio = 3;
      tester.view.physicalSize = const Size(360 * 3, 740 * 3);
      addTearDown(tester.view.reset);
      restore.pickResult = const RestorePickRefused(RestoreRefusal.newer);
      await pumpApp(tester);
      expect(tester.takeException(), isNull);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await tapRestore(tester);
      expect(find.text(l10n.backupRestoreNewer), findsOneWidget);
      expect(tester.takeException(), isNull);
      handle.dispose();
    });
  });
}
