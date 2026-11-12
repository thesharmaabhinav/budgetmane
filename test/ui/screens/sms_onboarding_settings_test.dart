import 'dart:async';

import 'package:budgetmane/data/db/app_database.dart';
import 'package:budgetmane/data/repositories/settings_repository.dart';
import 'package:budgetmane/domain/parsing/model/banks.dart';
import 'package:budgetmane/domain/settings/model/app_settings.dart';
import 'package:budgetmane/l10n/app_localizations.dart';
import 'package:budgetmane/main.dart';
import 'package:budgetmane/state/categories/categories_provider.dart';
import 'package:budgetmane/state/clock_provider.dart';
import 'package:budgetmane/state/database_provider.dart';
import 'package:budgetmane/state/onboarding/onboarding_draft_provider.dart';
import 'package:budgetmane/state/settings/settings_provider.dart';
import 'package:budgetmane/state/sms/sender_repository_provider.dart';
import 'package:budgetmane/state/sms/sms_capture_available_provider.dart';
import 'package:budgetmane/state/sms/sms_import_notifier.dart';
import 'package:budgetmane/state/sms/sms_sender_mirror_provider.dart';
import 'package:budgetmane/ui/screens/backup/register_restore_onboarding.dart';
import 'package:budgetmane/ui/screens/home/recent_slot.dart';
import 'package:budgetmane/ui/screens/inbox/inbox_screen.dart';
import 'package:budgetmane/ui/screens/onboarding/onboarding_screen.dart';
import 'package:budgetmane/ui/screens/onboarding/register_sms_onboarding.dart';
import 'package:budgetmane/ui/screens/onboarding/sms_step.dart';
import 'package:budgetmane/ui/screens/paste_sms_sheet/paste_sms_sheet.dart';
import 'package:budgetmane/ui/screens/settings/settings_screen.dart';
import 'package:budgetmane/ui/shell/app_shell.dart';
import 'package:budgetmane/ui/shell/nav_pill.dart';
import 'package:budgetmane/ui/shell/registrations.dart';
import 'package:budgetmane/ui/widgets/restricted_settings_guidance.dart';
import 'package:budgetmane/ui/widgets/sms_capture_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../data/repositories/settings_repository_test.dart'
    show failSettingsWrites;
import '../../support/fake_sms_channels.dart';
import '../../support/fixed_clock.dart';
import '../../support/lifecycle.dart';
import '../../support/still_clock_tick.dart';
import '../../support/test_database.dart';
import '../../support/you_scroll.dart';
import '../shell/shell_harness.dart' show english;

/// A UPI debit to Swiggy in HDFC's format: a confident match.
const _swiggy =
    'Rs.250.00 debited from A/c XX4521 on 12-10-26 to VPA swiggy@icici. '
    'UPI Ref 628512341111.';

/// A generic spend: a low-confidence match.
const _generic = 'Rs. 92.50 was spent on your card';

const _hdfc = 'VM-HDFCBK-T';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();

  // 2026-10-18 14:35 IST.
  final now = localMs(ist, 2026, 10, 18, 14, 35);
  final received = now - const Duration(minutes: 5).inMilliseconds;
  final registryKeys = {for (final bank in banks) ...bank.senderKeys};

  late AppLocalizations l10n;
  late AppDatabase db;
  late FakePlatformChannel platform;
  late FakeSmsChannel sms;
  ProviderContainer? container;

  setUpAll(() async {
    l10n = await english();
    WidgetController.hitTestWarningShouldBeFatal = true;
  });

  setUp(() {
    db = openTestDatabase();
    platform = FakePlatformChannel();
    sms = FakeSmsChannel();
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    // The Paste SMS sheet reads the clipboard.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (_) async => null);
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
    container?.dispose();
    container = null;
    await db.close();
  });

  ProviderContainer c() => container!;

  /// Builds a container like `bootstrap`'s (outside the fake async zone):
  /// categories seeded, the stored settings loaded, the mirror and importer
  /// listened and the first push done. [applied] runs the app-start
  /// `applyRegistry`.
  Future<void> boot(
    WidgetTester tester, {
    AppSettings? stored,
    bool applied = true,
  }) async {
    await tester.runAsync(() async {
      final created = container = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(db),
          stillClockTickOverride(),
          clockProvider.overrideWithValue(
            FixedClock(now, offsetAt: fixedZone(ist)),
          ),
          ...fakeSmsChannelOverrides(platform, sms),
        ],
      );
      await created.read(categoryRepositoryProvider).seedIfEmpty();
      if (applied) await created.read(senderRepositoryProvider).applyRegistry();
      if (stored != null) await SettingsRepository(db).save(stored);
      await created.read(settingsProvider.notifier).load();
      created
        ..listen(smsSenderMirrorProvider, (_, _) {})
        ..listen(smsImportNotifierProvider, (_, _) {});
      await created.read(smsSenderMirrorProvider.notifier).firstPush;
      try {
        await created.read(smsCaptureAvailableProvider.future);
      } on Object {
        // Shown as an AsyncError.
      }
      await pumpEventQueue();
    });
  }

  void useTallView(WidgetTester tester) {
    tester.view.devicePixelRatio = 2;
    tester.view.physicalSize = const Size(400 * 2, 1600 * 2);
    addTearDown(tester.view.reset);
  }

  Future<void> pumpApp(WidgetTester tester, {bool smsCapture = true}) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: c(),
        child: BudgetManeApp(
          registrations: buildRegistrations(smsCapture: smsCapture),
        ),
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

  Future<void> resume(WidgetTester tester) async {
    pauseAndResume(binding, () {});
    // The lifecycle listeners were created in the real zone (`boot`), so
    // their work runs there; let it, and the drain it starts, finish.
    for (var i = 0; i < 3; i++) {
      await tester.runAsync(pumpEventQueue);
      await tester.pumpAndSettle();
    }
  }

  Finder progress(int current, int total) =>
      find.text(l10n.onboardingProgress(current, total));

  /// Pages from step 1 (restore) to the SMS step (step 4 of 5).
  Future<void> toSmsStep(WidgetTester tester) async {
    await tapKey(tester, OnboardingScreen.nextKey);
    await tapKey(tester, OnboardingScreen.nextKey);
    await tapKey(tester, OnboardingScreen.nextKey);
    expect(progress(4, 5), findsOneWidget);
    expect(find.byType(SmsStep), findsOneWidget);
  }

  Future<void> checkGuidelines(WidgetTester tester) async {
    expect(tester.takeException(), isNull);
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  }

  bool switchValue(WidgetTester tester, Key key) =>
      tester.widget<Switch>(find.byKey(key)).value;

  group('registrations', () {
    test('smsCapture puts the sms step between currency and theme', () {
      expect(
        [
          for (final s in buildRegistrations(smsCapture: true).onboarding.steps)
            s.id,
        ],
        [
          kRestoreOnboardingStepId,
          'periodStartDay',
          'defaultCurrency',
          kSmsOnboardingStepId,
          'theme',
        ],
      );
      expect(
        buildRegistrations(smsCapture: true).onboarding.steps
            .firstWhere((s) => s.id == kSmsOnboardingStepId)
            .write,
        isNull,
      );
    });

    test('a paste-only build registers no sms step', () {
      expect([
        for (final s in buildRegistrations().onboarding.steps) s.id,
      ], isNot(contains(kSmsOnboardingStepId)));
    });

    test('no build registers the debug SMS trigger', () {
      for (final smsCapture in [false, true]) {
        final ids = [
          for (final s in buildRegistrations(
            smsCapture: smsCapture,
          ).youSections.entries)
            s.id,
        ];
        expect(ids, isNot(contains('smsDebug')));
      }
    });
  });

  group('SMS onboarding step', () {
    testWidgets('explains capture, offers Turn on, auto-add (on) and paste', (
      tester,
    ) async {
      sms.currentStatus = captureStatus(listenerEnabled: false);
      await boot(tester);
      await pumpApp(tester);
      await toSmsStep(tester);
      expect(find.text(l10n.smsOnboardingTitle), findsOneWidget);
      expect(find.text(l10n.smsOnboardingBody), findsOneWidget);
      expect(find.byKey(SmsStep.turnOnKey), findsOneWidget);
      expect(find.text(l10n.smsCaptureTurnOn), findsOneWidget);
      expect(find.text(l10n.smsOnboardingPaste), findsOneWidget);
      expect(switchValue(tester, SmsStep.autoAddKey), isTrue);
      expect(find.byType(RestrictedSettingsGuidance), findsNothing);
      // Next is never blocked.
      await tapKey(tester, OnboardingScreen.nextKey);
      expect(progress(5, 5), findsOneWidget);
    });

    testWidgets('Turn on sets the draft, opens the access settings and the '
        'mirror pushes the registry keys; back with access it reads "on"', (
      tester,
    ) async {
      sms.currentStatus = captureStatus(listenerEnabled: false);
      await boot(tester, applied: false);
      await pumpApp(tester);
      await toSmsStep(tester);
      expect(sms.pushes.last, isEmpty);

      await tapKey(tester, SmsStep.turnOnKey);
      expect(c().read(onboardingDraftProvider).readSms, isTrue);
      expect(sms.calls, contains('openAccessSettings'));
      expect(c().read(settingsProvider).onboardingDone, isFalse);
      expect(sms.pushes.last, registryKeys);

      sms.currentStatus = captureStatus();
      await resume(tester);
      expect(find.byKey(SmsStep.onKey), findsOneWidget);
      expect(find.text(l10n.smsCaptureIsOn), findsOneWidget);
      expect(find.byKey(SmsStep.turnOnKey), findsNothing);
      await tapKey(tester, OnboardingScreen.nextKey);
      expect(find.text(l10n.onboardingThemeTitle), findsOneWidget);
    });

    testWidgets('restricted (off, API 33, asked): the steps and Open app '
        'settings', (tester) async {
      sms.currentStatus = captureStatus(listenerEnabled: false, apiLevel: 33);
      await boot(tester);
      await pumpApp(tester);
      await toSmsStep(tester);
      expect(find.byType(RestrictedSettingsGuidance), findsNothing);
      await tapKey(tester, SmsStep.turnOnKey);
      await resume(tester);

      expect(find.text(l10n.smsRestrictedTitle), findsOneWidget);
      expect(find.text(l10n.smsRestrictedStep1), findsOneWidget);
      expect(find.text(l10n.smsRestrictedStep2), findsOneWidget);
      expect(find.text(l10n.smsRestrictedStep3), findsOneWidget);
      await tapKey(tester, RestrictedSettingsGuidance.openKey);
      expect(sms.calls, contains('openAppDetails'));
      await tapKey(tester, OnboardingScreen.nextKey);
      expect(progress(5, 5), findsOneWidget);
    });

    testWidgets('not restricted below API 33', (tester) async {
      sms.currentStatus = captureStatus(listenerEnabled: false, apiLevel: 31);
      await boot(tester);
      await pumpApp(tester);
      await toSmsStep(tester);
      await tapKey(tester, SmsStep.turnOnKey);
      await resume(tester);
      expect(c().read(settingsProvider).notificationAccessAsked, isTrue);
      expect(find.byType(RestrictedSettingsGuidance), findsNothing);
    });

    for (final (name, status, text) in [
      (
        'lowRamLegacy',
        captureStatus(lowRam: true, apiLevel: 29),
        (AppLocalizations l) => l.smsCaptureLowRam,
      ),
      (
        'noDefaultSmsApp',
        captureStatus(hasDefaultSmsApp: false),
        (AppLocalizations l) => l.smsCaptureNoSmsApp,
      ),
    ]) {
      testWidgets('unavailable ($name): one sentence, no Turn on', (
        tester,
      ) async {
        sms.currentStatus = status;
        await boot(tester);
        await pumpApp(tester);
        await toSmsStep(tester);
        expect(find.byKey(SmsStep.reasonKey), findsOneWidget);
        expect(find.text(text(l10n)), findsOneWidget);
        expect(find.byKey(SmsStep.turnOnKey), findsNothing);
        expect(find.text(l10n.smsOnboardingPaste), findsOneWidget);
        await tapKey(tester, OnboardingScreen.nextKey);
        expect(progress(5, 5), findsOneWidget);
      });
    }

    testWidgets('already available: Turn on only sets the draft', (
      tester,
    ) async {
      await boot(tester);
      await pumpApp(tester);
      await toSmsStep(tester);
      expect(find.byKey(SmsStep.onKey), findsNothing);
      await tapKey(tester, SmsStep.turnOnKey);
      expect(c().read(onboardingDraftProvider).readSms, isTrue);
      expect(sms.calls, isNot(contains('openAccessSettings')));
      expect(find.byKey(SmsStep.onKey), findsOneWidget);
    });

    testWidgets('a failed capture state offers no Turn on; Next still works', (
      tester,
    ) async {
      sms.errors['status'] = channelError('status');
      await boot(tester);
      await pumpApp(tester);
      await toSmsStep(tester);
      expect(find.byKey(SmsStep.turnOnKey), findsNothing);
      expect(find.text(l10n.smsOnboardingPaste), findsOneWidget);
      await tapKey(tester, OnboardingScreen.nextKey);
      expect(progress(5, 5), findsOneWidget);
    });

    testWidgets(
      'a failed save while opening Settings shows settingsSaveFailed',
      (tester) async {
        sms.currentStatus = captureStatus(listenerEnabled: false);
        await boot(tester);
        await pumpApp(tester);
        await toSmsStep(tester);
        await tester.runAsync(() => failSettingsWrites(db));
        await tapKey(tester, SmsStep.turnOnKey);
        await tester.runAsync(pumpEventQueue);
        await tester.pump();
        expect(find.text(l10n.settingsSaveFailed), findsOneWidget);
        expect(sms.calls, isNot(contains('openAccessSettings')));
      },
    );

    testWidgets('a pull merged into an empty post-onboarding drain still shows '
        'the ready message, not "Nothing new"', (tester) async {
      useTallView(tester);
      await boot(tester);
      await pumpApp(tester);
      await toSmsStep(tester);
      await tapKey(tester, SmsStep.turnOnKey);
      await tapKey(tester, OnboardingScreen.nextKey);
      final gate = sms.fetchGate = Completer<void>();
      await tapKey(tester, OnboardingScreen.finishKey);
      await tester.runAsync(pumpEventQueue);
      await tester.pump();
      // The post-onboarding drain is waiting on its first page.
      expect(sms.fetches, isNotEmpty);
      expect(c().read(smsImportNotifierProvider).draining, isTrue);
      unawaited(
        c().read(smsImportNotifierProvider.notifier).drain(userInitiated: true),
      );
      gate.complete();
      for (var i = 0; i < 3; i++) {
        await tester.runAsync(pumpEventQueue);
        await tester.pumpAndSettle();
      }
      // The merged pull's rerun reports last, but reports nothing new.
      expect(find.text(l10n.smsImportReady), findsOneWidget);
      expect(find.text(l10n.smsImportNothingNew), findsNothing);
    });

    testWidgets('the auto-add switch goes to the draft and Finish stores it', (
      tester,
    ) async {
      await boot(tester);
      await pumpApp(tester);
      await toSmsStep(tester);
      await tapKey(tester, SmsStep.autoAddKey);
      expect(switchValue(tester, SmsStep.autoAddKey), isFalse);
      expect(c().read(onboardingDraftProvider).autoAdd, isFalse);
      expect(c().read(settingsProvider).autoAdd, isTrue);
      await tapKey(tester, OnboardingScreen.nextKey);
      await tapKey(tester, OnboardingScreen.finishKey);
      expect(find.byType(AppShell), findsOneWidget);
      final stored = (await tester.runAsync(
        () => SettingsRepository(db).load(),
      ))!;
      expect(stored.autoAdd, isFalse);
      expect(stored.readSms, isFalse);
    });

    testWidgets('end to end: Turn on, grant, Finish, then "3 added · 1 to '
        'review" on Home', (tester) async {
      useTallView(tester);
      sms.currentStatus = captureStatus(listenerEnabled: false);
      await boot(tester, applied: false);
      await pumpApp(tester);
      await toSmsStep(tester);
      await tapKey(tester, SmsStep.turnOnKey);
      // Buffered during onboarding, as the mirror holds the registry keys.
      for (var i = 0; i < 3; i++) {
        sms.addPending(_hdfc, _swiggy, received + i);
      }
      sms
        ..addPending(_hdfc, _generic, received + 10)
        ..currentStatus = captureStatus();
      await resume(tester);
      expect(sms.calls, isNot(contains('fetchPending')));
      await tapKey(tester, OnboardingScreen.nextKey);
      await tapKey(tester, OnboardingScreen.finishKey);
      await tester.pumpAndSettle();

      expect(find.byType(AppShell), findsOneWidget);
      expect(find.text(l10n.smsImportAddedAndReview(3, 1)), findsOneWidget);
      expect(l10n.smsImportAddedAndReview(3, 1), '3 added · 1 to review');
      expect(find.text(l10n.smsImportReady), findsNothing);
      final stored = (await tester.runAsync(
        () => SettingsRepository(db).load(),
      ))!;
      expect(stored.readSms, isTrue);
      expect(stored.notificationAccessAsked, isTrue);
      expect(sms.pushes.last, registryKeys);
    });

    testWidgets('an empty store opens Home with "New bank SMS will land here '
        'as they arrive."', (tester) async {
      useTallView(tester);
      await boot(tester);
      await pumpApp(tester);
      await toSmsStep(tester);
      await tapKey(tester, SmsStep.turnOnKey);
      await resume(tester);
      await tapKey(tester, OnboardingScreen.nextKey);
      await tapKey(tester, OnboardingScreen.finishKey);
      await tester.pumpAndSettle();
      expect(find.byType(AppShell), findsOneWidget);
      expect(find.text(l10n.smsImportReady), findsOneWidget);
      expect(find.text(l10n.smsImportNothingNew), findsNothing);
    });

    testWidgets('capture still off at Finish: no drain and no message', (
      tester,
    ) async {
      useTallView(tester);
      sms.currentStatus = captureStatus(listenerEnabled: false);
      await boot(tester);
      await pumpApp(tester);
      await toSmsStep(tester);
      await tapKey(tester, SmsStep.turnOnKey);
      await tapKey(tester, OnboardingScreen.nextKey);
      await tapKey(tester, OnboardingScreen.finishKey);
      expect(find.byType(AppShell), findsOneWidget);
      expect(sms.calls, isNot(contains('fetchPending')));
      expect(find.byType(SnackBar), findsNothing);
    });

    group('at a text scale of 2.0', () {
      setUp(() {
        binding.platformDispatcher.textScaleFactorTestValue = 2.0;
      });
      tearDown(binding.platformDispatcher.clearTextScaleFactorTestValue);

      testWidgets('the step (off, restricted, then on) passes on a small '
          'phone', (tester) async {
        final handle = tester.ensureSemantics();
        tester.view.devicePixelRatio = 3;
        tester.view.physicalSize = const Size(360 * 3, 740 * 3);
        addTearDown(tester.view.reset);
        sms.currentStatus = captureStatus(listenerEnabled: false, apiLevel: 34);
        await boot(tester);
        await pumpApp(tester);
        await toSmsStep(tester);
        await checkGuidelines(tester);
        await tapKey(tester, SmsStep.turnOnKey);
        await resume(tester);
        expect(find.byType(RestrictedSettingsGuidance), findsOneWidget);
        await checkGuidelines(tester);
        sms.currentStatus = captureStatus();
        await resume(tester);
        expect(find.byKey(SmsStep.onKey), findsOneWidget);
        await checkGuidelines(tester);
        expect(
          tester.getSemantics(find.byKey(SmsStep.autoAddKey)),
          isSemantics(
            label: '${l10n.smsAutoAdd}\n${l10n.smsAutoAddHint}',
            hasToggledState: true,
            isToggled: true,
            hasEnabledState: true,
            isEnabled: true,
            hasTapAction: true,
            hasFocusAction: true,
            isFocusable: true,
          ),
        );
        handle.dispose();
      });
    });
  });

  group('onboarded', () {
    AppSettings onboarded({bool readSms = false, bool asked = false}) =>
        AppSettings(
          onboardingDone: true,
          readSms: readSms,
          notificationAccessAsked: asked,
        );

    Finder inPill(Finder f) =>
        find.descendant(of: find.byType(NavPill), matching: f);

    Future<void> openInbox(WidgetTester tester) async {
      await tester.tap(inPill(find.text(l10n.smsTab)));
      await tester.pumpAndSettle();
      expect(find.byType(InboxScreen), findsOneWidget);
    }

    Future<void> openSettings(WidgetTester tester) async {
      await tester.tap(inPill(find.text(l10n.appTabYou)));
      await tester.pumpAndSettle();
      // Progress and Awards sit above it; at large text it starts below the fold.
      await scrollYouTo(tester, find.text(l10n.appYouSettings));
      await Scrollable.ensureVisible(
        tester.element(find.text(l10n.appYouSettings)),
        alignment: 0.5,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(l10n.appYouSettings));
      await tester.pumpAndSettle();
      expect(find.byType(SettingsScreen), findsOneWidget);
    }

    Finder card() => find.byKey(SmsCaptureCard.cardKey);

    testWidgets('paste-only build: the Inbox card says so and offers Paste '
        'SMS; Settings has no capture switch', (tester) async {
      useTallView(tester);
      platform.hasNotifyFlag = false;
      await boot(tester, stored: onboarded());
      await pumpApp(tester, smsCapture: false);
      await openInbox(tester);
      expect(card(), findsOneWidget);
      expect(find.text(l10n.smsCapturePasteOnly), findsOneWidget);
      expect(find.byKey(SmsCaptureCard.turnOnKey), findsNothing);
      await tapKey(tester, SmsCaptureCard.pasteKey);
      expect(find.byType(PasteSmsSheet), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      await openSettings(tester);
      expect(find.byKey(SettingsScreen.autoAddRowKey), findsOneWidget);
      expect(find.byKey(SettingsScreen.captureRowKey), findsNothing);
      expect(card(), findsOneWidget);
    });

    testWidgets('capture off: the Inbox card offers Turn on and Paste SMS', (
      tester,
    ) async {
      useTallView(tester);
      sms.currentStatus = captureStatus(listenerEnabled: false, apiLevel: 31);
      await boot(tester, stored: onboarded(asked: true));
      await pumpApp(tester);
      await openInbox(tester);
      expect(find.text(l10n.smsCaptureIsOff), findsOneWidget);
      expect(find.byKey(SmsCaptureCard.pasteKey), findsOneWidget);
      expect(find.byType(RestrictedSettingsGuidance), findsNothing);
      // The card sits above the review list's empty state.
      expect(
        tester.getTopLeft(card()).dy,
        lessThan(tester.getTopLeft(find.byKey(InboxScreen.emptyKey)).dy),
      );
      await tapKey(tester, SmsCaptureCard.turnOnKey);
      expect(c().read(settingsProvider).readSms, isTrue);
      expect(sms.calls, contains('openAccessSettings'));
    });

    testWidgets(
      'restricted: guidance on the Inbox card and the Settings card',
      (tester) async {
        useTallView(tester);
        sms.currentStatus = captureStatus(listenerEnabled: false, apiLevel: 33);
        await boot(tester, stored: onboarded(readSms: true, asked: true));
        await pumpApp(tester);
        await openInbox(tester);
        expect(find.byType(RestrictedSettingsGuidance), findsOneWidget);
        await tapKey(tester, RestrictedSettingsGuidance.openKey);
        expect(sms.calls.where((m) => m == 'openAppDetails'), hasLength(1));

        await openSettings(tester);
        expect(card(), findsOneWidget);
        expect(find.byType(RestrictedSettingsGuidance), findsOneWidget);
        await tapKey(tester, RestrictedSettingsGuidance.openKey);
        expect(sms.calls.where((m) => m == 'openAppDetails'), hasLength(2));
      },
    );

    for (final (name, status, text) in [
      (
        'lowRamLegacy',
        captureStatus(lowRam: true, apiLevel: 29),
        (AppLocalizations l) => l.smsCaptureLowRam,
      ),
      (
        'noDefaultSmsApp',
        captureStatus(hasDefaultSmsApp: false),
        (AppLocalizations l) => l.smsCaptureNoSmsApp,
      ),
    ]) {
      testWidgets('unavailable ($name): the card explains it with Paste SMS', (
        tester,
      ) async {
        useTallView(tester);
        sms.currentStatus = status;
        await boot(tester, stored: onboarded());
        await pumpApp(tester);
        await openInbox(tester);
        expect(find.text(text(l10n)), findsOneWidget);
        expect(find.byKey(SmsCaptureCard.pasteKey), findsOneWidget);
        expect(find.byKey(SmsCaptureCard.turnOnKey), findsNothing);
        await openSettings(tester);
        expect(find.text(text(l10n)), findsOneWidget);
        expect(find.byKey(SettingsScreen.captureRowKey), findsNothing);
        expect(find.byKey(SettingsScreen.autoAddRowKey), findsOneWidget);
      });
    }

    testWidgets('capture available: no card on Inbox or Settings', (
      tester,
    ) async {
      useTallView(tester);
      await boot(tester, stored: onboarded(readSms: true));
      await pumpApp(tester);
      await openInbox(tester);
      expect(card(), findsNothing);
      await openSettings(tester);
      expect(card(), findsNothing);
      expect(switchValue(tester, SettingsScreen.captureSwitchKey), isTrue);
    });

    testWidgets('Settings auto-add off persists', (tester) async {
      useTallView(tester);
      await boot(tester, stored: onboarded(readSms: true));
      await pumpApp(tester);
      await openSettings(tester);
      expect(switchValue(tester, SettingsScreen.autoAddSwitchKey), isTrue);
      await tapKey(tester, SettingsScreen.autoAddSwitchKey);
      expect(switchValue(tester, SettingsScreen.autoAddSwitchKey), isFalse);
      final stored = (await tester.runAsync(
        () => SettingsRepository(db).load(),
      ))!;
      expect(stored.autoAdd, isFalse);
    });

    testWidgets('Settings capture on with access off opens the access '
        'settings, and the resume with access drains', (tester) async {
      useTallView(tester);
      sms.currentStatus = captureStatus(listenerEnabled: false);
      await boot(tester, stored: onboarded());
      await pumpApp(tester);
      await openSettings(tester);
      expect(switchValue(tester, SettingsScreen.captureSwitchKey), isFalse);
      expect(card(), findsOneWidget);
      await tapKey(tester, SettingsScreen.captureSwitchKey);
      expect(switchValue(tester, SettingsScreen.captureSwitchKey), isTrue);
      expect(sms.calls, contains('openAccessSettings'));

      sms
        ..addPending(_hdfc, _swiggy, received)
        ..currentStatus = captureStatus();
      await resume(tester);
      expect(sms.calls, contains('fetchPending'));
      expect(sms.pending, isEmpty);
      expect(card(), findsNothing);
    });

    testWidgets('Settings capture off clears pending once, pushes {} and '
        'shows the revoke hint', (tester) async {
      useTallView(tester);
      await boot(tester, stored: onboarded(readSms: true));
      await pumpApp(tester);
      await openSettings(tester);
      expect(find.text(l10n.smsSettingsRevokeHint), findsOneWidget);
      sms.addPending(_hdfc, _swiggy, received);
      await tapKey(tester, SettingsScreen.captureSwitchKey);
      expect(switchValue(tester, SettingsScreen.captureSwitchKey), isFalse);
      expect(c().read(settingsProvider).readSms, isFalse);
      expect(sms.calls.where((m) => m == 'clearPending'), hasLength(1));
      expect(sms.pushes.last, isEmpty);
      expect(find.text(l10n.smsSettingsRevokeHint), findsOneWidget);

      // Back on: the cleared message never imports.
      await tapKey(tester, SettingsScreen.captureSwitchKey);
      await resume(tester);
      expect(
        await tester.runAsync(() => db.select(db.transactions).get()),
        isEmpty,
      );
    });

    testWidgets('Home empty with capture off adds Turn on next to Add', (
      tester,
    ) async {
      useTallView(tester);
      sms.currentStatus = captureStatus(listenerEnabled: false);
      await boot(tester, stored: onboarded());
      await pumpApp(tester);
      expect(find.byKey(RecentSlot.addKey), findsOneWidget);
      expect(find.byKey(RecentSlot.turnOnKey), findsOneWidget);
      expect(
        tester.getCenter(find.byKey(RecentSlot.turnOnKey)).dx,
        greaterThan(tester.getCenter(find.byKey(RecentSlot.addKey)).dx),
      );
      await tapKey(tester, RecentSlot.turnOnKey);
      expect(c().read(settingsProvider).readSms, isTrue);
      expect(sms.calls, contains('openAccessSettings'));
    });

    testWidgets('a failed save on Home or the card Turn on shows '
        'settingsSaveFailed', (tester) async {
      useTallView(tester);
      sms.currentStatus = captureStatus(listenerEnabled: false);
      await boot(tester, stored: onboarded());
      await pumpApp(tester);
      await tester.runAsync(() => failSettingsWrites(db));

      await tapKey(tester, RecentSlot.turnOnKey);
      await tester.runAsync(pumpEventQueue);
      await tester.pump();
      expect(find.text(l10n.settingsSaveFailed), findsOneWidget);
      expect(c().read(settingsProvider).readSms, isFalse);
      ScaffoldMessenger.of(tester.element(find.byType(AppShell)))
          .removeCurrentSnackBar();
      await tester.pumpAndSettle();
      expect(find.text(l10n.settingsSaveFailed), findsNothing);

      await openInbox(tester);
      await tapKey(tester, SmsCaptureCard.turnOnKey);
      await tester.runAsync(pumpEventQueue);
      await tester.pump();
      expect(find.text(l10n.settingsSaveFailed), findsOneWidget);
      expect(sms.calls, isNot(contains('openAccessSettings')));
    });

    testWidgets('Home empty with capture available shows only Add', (
      tester,
    ) async {
      useTallView(tester);
      await boot(tester, stored: onboarded(readSms: true));
      await pumpApp(tester);
      expect(find.byKey(RecentSlot.addKey), findsOneWidget);
      expect(find.byKey(RecentSlot.turnOnKey), findsNothing);
    });

    group('at a text scale of 2.0', () {
      setUp(() {
        binding.platformDispatcher.textScaleFactorTestValue = 2.0;
      });
      tearDown(binding.platformDispatcher.clearTextScaleFactorTestValue);

      void usePhone(WidgetTester tester) {
        tester.view.devicePixelRatio = 3;
        tester.view.physicalSize = const Size(360 * 3, 740 * 3);
        addTearDown(tester.view.reset);
      }

      testWidgets('the Settings SMS rows and the restricted card pass', (
        tester,
      ) async {
        final handle = tester.ensureSemantics();
        usePhone(tester);
        sms.currentStatus = captureStatus(listenerEnabled: false, apiLevel: 33);
        await boot(tester, stored: onboarded(readSms: true, asked: true));
        await pumpApp(tester);
        await openSettings(tester);
        Future<void> scrollTo(Key key) => tester.scrollUntilVisible(
          find.byKey(key),
          200,
          scrollable: find
              .descendant(
                of: find.byType(SettingsScreen),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        await scrollTo(SettingsScreen.captureRowKey);
        await tester.pumpAndSettle();
        await checkGuidelines(tester);
        expect(
          tester.getSize(find.byKey(SettingsScreen.captureRowKey)).height,
          greaterThanOrEqualTo(48),
        );
        expect(
          tester.getSemantics(find.byKey(SettingsScreen.captureSwitchKey)),
          isSemantics(
            label: '${l10n.smsSettingsCapture}\n${l10n.smsSettingsRevokeHint}',
            hasToggledState: true,
            isToggled: true,
            hasEnabledState: true,
            isEnabled: true,
            hasTapAction: true,
            hasFocusAction: true,
            isFocusable: true,
          ),
        );
        await scrollTo(RestrictedSettingsGuidance.openKey);
        await tester.pumpAndSettle();
        await checkGuidelines(tester);
        handle.dispose();
      });

      testWidgets('the Inbox card passes', (tester) async {
        final handle = tester.ensureSemantics();
        usePhone(tester);
        sms.currentStatus = captureStatus(listenerEnabled: false, apiLevel: 33);
        await boot(tester, stored: onboarded(asked: true));
        await pumpApp(tester);
        await openInbox(tester);
        expect(card(), findsOneWidget);
        await checkGuidelines(tester);
        handle.dispose();
      });
    });
  });
}
