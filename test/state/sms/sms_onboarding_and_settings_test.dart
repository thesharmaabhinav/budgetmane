import 'package:budgetmane/data/db/app_database.dart';
import 'package:budgetmane/data/errors/data_error.dart';
import 'package:budgetmane/data/repositories/sender_repository.dart';
import 'package:budgetmane/data/repositories/settings_repository.dart';
import 'package:budgetmane/domain/parsing/model/bank.dart';
import 'package:budgetmane/domain/parsing/model/banks.dart';
import 'package:budgetmane/domain/settings/model/app_settings.dart';
import 'package:budgetmane/state/categories/categories_provider.dart';
import 'package:budgetmane/state/clock_provider.dart';
import 'package:budgetmane/state/commands/onboarding_command.dart';
import 'package:budgetmane/state/database_provider.dart';
import 'package:budgetmane/state/onboarding/onboarding_draft_provider.dart';
import 'package:budgetmane/state/settings/settings_provider.dart';
import 'package:budgetmane/state/sms/restricted_guidance_provider.dart';
import 'package:budgetmane/state/sms/sender_repository_provider.dart';
import 'package:budgetmane/state/sms/sms_capture_available_provider.dart';
import 'package:budgetmane/state/sms/sms_capture_settings_command.dart';
import 'package:budgetmane/state/sms/sms_import_notifier.dart';
import 'package:budgetmane/state/sms/sms_sender_mirror_provider.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../../data/repositories/settings_repository_test.dart'
    show failSettingsWrites;
import '../../support/fake_sms_channels.dart';
import '../../support/fixed_clock.dart';
import '../../support/lifecycle.dart';
import '../../support/test_database.dart';

/// A UPI debit to Swiggy in HDFC's format: a confident match.
const _swiggy =
    'Rs.250.00 debited from A/c XX4521 on 12-10-26 to VPA swiggy@icici. '
    'UPI Ref 628512341111.';

/// A generic spend: a low-confidence match.
const _generic = 'Rs. 92.50 was spent on your card';

const _hdfc = 'VM-HDFCBK-T';

/// A [SenderRepository] whose `applyRegistry` fails while [fail] is set.
class _FailingRegistryRepository extends SenderRepository {
  _FailingRegistryRepository(super.db, super.clock);

  bool fail = true;

  @override
  Future<int> applyRegistry([List<Bank> registry = banks]) async {
    if (fail) throw DataError(StateError('registry refused'));
    return super.applyRegistry(registry);
  }
}

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();

  // 2026-10-18 14:35 IST.
  final now = localMs(ist, 2026, 10, 18, 14, 35);
  final received = now - const Duration(minutes: 5).inMilliseconds;
  final clock = FixedClock(now, offsetAt: fixedZone(ist));
  final registryKeys = {for (final bank in banks) ...bank.senderKeys};

  late AppDatabase db;
  late FakePlatformChannel platform;
  late FakeSmsChannel sms;

  setUp(() {
    db = openTestDatabase();
    platform = FakePlatformChannel();
    sms = FakeSmsChannel();
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  });
  tearDown(() => db.close());

  /// A container like `bootstrap`'s over a fresh install: categories
  /// seeded, the stored settings loaded, the mirror and importer listened.
  /// [applied] runs the app-start `applyRegistry` first.
  Future<ProviderContainer> start({
    bool applied = false,
    AppSettings? stored,
    List<Override> extra = const [],
  }) async {
    final c = ProviderContainer.test(
      overrides: [
        databaseProvider.overrideWithValue(db),
        clockProvider.overrideWithValue(clock),
        ...extra,
        ...fakeSmsChannelOverrides(platform, sms),
      ],
    );
    await c.read(categoryRepositoryProvider).seedIfEmpty();
    if (applied) await SenderRepository(db, clock).applyRegistry();
    if (stored != null) await SettingsRepository(db).save(stored);
    await c.read(settingsProvider.notifier).load();
    c
      ..listen(smsSenderMirrorProvider, (_, _) {})
      ..listen(smsImportNotifierProvider, (_, _) {});
    await c.read(smsSenderMirrorProvider.notifier).firstPush;
    await pumpEventQueue();
    return c;
  }

  Future<List<String>> senderKeys() async => [
    for (final r in await db.select(db.senderRules).get()) r.senderKey,
  ];

  group('mirror during onboarding', () {
    test('pushes {} until "Turn on" sets the draft, then the registry keys, '
        'then the active rules after the commit', () async {
      final c = await start();
      expect(sms.pushes, [<String>{}]);
      // Nothing in sender_rules yet: the registry keys come from the domain.
      expect(await senderKeys(), isEmpty);

      c.read(onboardingDraftProvider.notifier).setReadSms(true);
      await pumpEventQueue();
      expect(sms.pushes.last, registryKeys);

      await c.read(onboardingCommandProvider).complete(const []);
      await pumpEventQueue();
      // After the commit: the active rules, which the command applied.
      expect(await senderKeys(), unorderedEquals(registryKeys));
      expect(sms.pushes.last, registryKeys);
      expect(c.read(settingsProvider).readSms, isTrue);
    });

    test('after the commit a removed rule leaves the pushed set', () async {
      final c = await start();
      c.read(onboardingDraftProvider.notifier).setReadSms(true);
      await c.read(onboardingCommandProvider).complete(const []);
      await pumpEventQueue();
      await c.read(senderRepositoryProvider).remove('HDFCBK');
      await pumpEventQueue();
      expect(sms.pushes.last, registryKeys.difference({'HDFCBK'}));
    });

    test('an abandoned onboarding (a new process) pushes {}', () async {
      var c = await start();
      c.read(onboardingDraftProvider.notifier).setReadSms(true);
      await pumpEventQueue();
      expect(sms.pushes.last, registryKeys);
      c.dispose();

      sms.pushes.clear();
      c = await start();
      expect(c.read(onboardingDraftProvider).readSms, isFalse);
      expect(sms.pushes, [<String>{}]);
    });

    test('finishing without "Turn on" pushes {} throughout', () async {
      final c = await start();
      await c.read(onboardingCommandProvider).complete(const []);
      await pumpEventQueue();
      expect(sms.pushes, everyElement(isEmpty));
      expect(c.read(settingsProvider).readSms, isFalse);
    });
  });

  group('onboarding command', () {
    test('stores readSms, autoAdd, onboardingDone and the registry rules in '
        'one go, and never calls the SMS channel', () async {
      final c = await start();
      sms.calls.clear();
      c.read(onboardingDraftProvider.notifier)
        ..setReadSms(true)
        ..setAutoAdd(false);
      expect(c.read(onboardingDraftProvider).autoAdd, isFalse);
      await c.read(onboardingCommandProvider).complete(const []);

      final stored = await SettingsRepository(db).load();
      expect(stored.readSms, isTrue);
      expect(stored.autoAdd, isFalse);
      expect(stored.onboardingDone, isTrue);
      expect(await senderKeys(), unorderedEquals(registryKeys));
      // Only the drain the importer triggers (guarded out: access is on but
      // nothing is pending) may touch the channel; the command itself never
      // calls fetchPending, clearPending, status or settings.
      expect(sms.calls, isNot(contains('clearPending')));
      expect(sms.calls, isNot(contains('openAccessSettings')));
    });

    test(
      'keeps notificationAccessAsked that "Turn on" stored mid-onboarding',
      () async {
        sms.currentStatus = captureStatus(listenerEnabled: false);
        final c = await start();
        c.read(onboardingDraftProvider.notifier).setReadSms(true);
        await c
            .read(smsImportNotifierProvider.notifier)
            .openSmsCaptureSettings();
        expect(
          c.read(onboardingDraftProvider).notificationAccessAsked,
          isFalse,
        );
        expect(c.read(settingsProvider).notificationAccessAsked, isTrue);

        await c.read(onboardingCommandProvider).complete(const []);
        expect(
          (await SettingsRepository(db).load()).notificationAccessAsked,
          isTrue,
        );
        expect(c.read(settingsProvider).notificationAccessAsked, isTrue);
      },
    );

    test('a failing applyRegistry rolls everything back', () async {
      final failing = _FailingRegistryRepository(db, clock);
      final c = await start(
        extra: [senderRepositoryProvider.overrideWithValue(failing)],
      );
      c.read(onboardingDraftProvider.notifier).setReadSms(true);
      await expectLater(
        c.read(onboardingCommandProvider).complete([
          () => db
              .into(db.settings)
              .insert(SettingsCompanion.insert(key: 'probe', valueJson: '1')),
        ]),
        throwsA(isA<DataError>()),
      );
      expect(await db.select(db.settings).get(), isEmpty);
      expect(await senderKeys(), isEmpty);
      expect(c.read(settingsProvider).onboardingDone, isFalse);

      failing.fail = false;
      await c.read(onboardingCommandProvider).complete(const []);
      expect(c.read(settingsProvider).onboardingDone, isTrue);
      expect(await senderKeys(), unorderedEquals(registryKeys));
    });

    test('adopting already-onboarded settings applies nothing', () async {
      final failing = _FailingRegistryRepository(db, clock);
      final c = ProviderContainer.test(
        overrides: [
          databaseProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(clock),
          senderRepositoryProvider.overrideWithValue(failing),
          ...fakeSmsChannelOverrides(platform, sms),
        ],
      );
      await SettingsRepository(db).save(AppSettings(onboardingDone: true));
      await c.read(onboardingCommandProvider).complete(const []);
      expect(c.read(settingsProvider).onboardingDone, isTrue);
    });
  });

  group('post-onboarding drain', () {
    test('the commit triggers one drain that reports afterOnboarding with '
        'what it imported', () async {
      final c = await start(applied: true);
      sms
        ..addPending(_hdfc, _swiggy, received)
        ..addPending(_hdfc, _swiggy, received + 1)
        ..addPending(_hdfc, _swiggy, received + 2)
        ..addPending(_hdfc, _generic, received + 3);
      expect(sms.calls, isNot(contains('fetchPending')));

      c.read(onboardingDraftProvider.notifier).setReadSms(true);
      await c.read(onboardingCommandProvider).complete(const []);
      await pumpEventQueue();

      final report = c.read(smsImportNotifierProvider).report!;
      expect(report.afterOnboarding, isTrue);
      expect(report.userInitiated, isFalse);
      expect(report.result.added, 3);
      expect(report.result.toReview, 1);
      expect(sms.pending, isEmpty);
    });

    test('an empty store still reports afterOnboarding', () async {
      final c = await start(applied: true);
      c.read(onboardingDraftProvider.notifier).setReadSms(true);
      await c.read(onboardingCommandProvider).complete(const []);
      await pumpEventQueue();
      final report = c.read(smsImportNotifierProvider).report!;
      expect(report.afterOnboarding, isTrue);
      expect(report.result.added + report.result.toReview, 0);
      expect(sms.calls, contains('fetchPending'));
    });

    test(
      'a channel error with nothing imported is not afterOnboarding',
      () async {
        final c = await start(applied: true);
        sms.errors['fetchPending'] = channelError('fetchPending');
        c.read(onboardingDraftProvider.notifier).setReadSms(true);
        await c.read(onboardingCommandProvider).complete(const []);
        await pumpEventQueue();
        expect(sms.calls, contains('fetchPending'));
        final report = c.read(smsImportNotifierProvider).report!;
        expect(report.afterOnboarding, isFalse);
        expect(report.result.added + report.result.toReview, 0);
      },
    );

    test('capture off: no drain, no report', () async {
      sms.currentStatus = captureStatus(listenerEnabled: false);
      final c = await start(applied: true);
      c.read(onboardingDraftProvider.notifier).setReadSms(true);
      await c.read(onboardingCommandProvider).complete(const []);
      await pumpEventQueue();
      expect(c.read(smsImportNotifierProvider).report, isNull);
      expect(sms.calls, isNot(contains('fetchPending')));
    });

    test('a later drain is not afterOnboarding', () async {
      final c = await start(applied: true);
      c.read(onboardingDraftProvider.notifier).setReadSms(true);
      await c.read(onboardingCommandProvider).complete(const []);
      await pumpEventQueue();
      await c.read(smsImportNotifierProvider.notifier).drain();
      expect(
        c.read(smsImportNotifierProvider).report!.afterOnboarding,
        isFalse,
      );
    });
  });

  group('SmsCaptureSettingsCommand', () {
    Future<ProviderContainer> onboarded({bool readSms = false}) => start(
      applied: true,
      stored: AppSettings(onboardingDone: true, readSms: readSms),
    );

    test('turnOn with access off writes readSms and opens the access '
        'settings; the resume then drains', () async {
      sms.currentStatus = captureStatus(listenerEnabled: false);
      final c = await onboarded();
      await c.read(smsCaptureAvailableProvider.future);
      await c.read(smsCaptureSettingsCommandProvider.notifier).turnOn();
      expect(c.read(settingsProvider).readSms, isTrue);
      expect((await SettingsRepository(db).load()).readSms, isTrue);
      expect(sms.calls, contains('openAccessSettings'));
      expect(c.read(settingsProvider).notificationAccessAsked, isTrue);
      await pumpEventQueue();
      expect(sms.pushes.last, registryKeys);

      sms
        ..currentStatus = captureStatus()
        ..addPending(_hdfc, _swiggy, received);
      sms.calls.clear();
      pauseAndResume(binding, () {});
      await pumpEventQueue();
      expect(sms.calls, contains('fetchPending'));
      expect(sms.pending, isEmpty);
    });

    test('turnOn when available opens nothing', () async {
      final c = await onboarded();
      await c.read(smsCaptureAvailableProvider.future);
      await c.read(smsCaptureSettingsCommandProvider.notifier).turnOn();
      expect(c.read(settingsProvider).readSms, isTrue);
      expect(sms.calls, isNot(contains('openAccessSettings')));
    });

    test('turnOff writes readSms false, clears pending once and the mirror '
        'pushes {}', () async {
      final c = await onboarded(readSms: true);
      expect(sms.pushes.last, registryKeys);
      sms.addPending(_hdfc, _swiggy, received);
      await c.read(smsCaptureSettingsCommandProvider.notifier).turnOff();
      await pumpEventQueue();
      expect(c.read(settingsProvider).readSms, isFalse);
      expect((await SettingsRepository(db).load()).readSms, isFalse);
      expect(sms.calls.where((m) => m == 'clearPending'), hasLength(1));
      expect(
        sms.order.lastIndexOf('setSenderKeys'),
        greaterThan(sms.order.indexOf('clearPending')),
      );
      expect(sms.pushes.last, isEmpty);
      expect(sms.pending, isEmpty);
    });

    test('turning back on never imports the cleared messages', () async {
      sms.currentStatus = captureStatus(listenerEnabled: false);
      final c = await onboarded(readSms: true);
      sms.addPending(_hdfc, _swiggy, received);
      final command = c.read(smsCaptureSettingsCommandProvider.notifier);
      await command.turnOff();
      sms.currentStatus = captureStatus();
      await c.read(smsCaptureAvailableProvider.notifier).refresh();
      await command.turnOn();
      final result = await c.read(smsImportNotifierProvider.notifier).drain();
      expect(result!.added + result.toReview, 0);
      expect(await db.select(db.transactions).get(), isEmpty);
    });

    test('a failed write makes turnOff throw and never clears', () async {
      final c = await onboarded(readSms: true);
      sms.addPending(_hdfc, _swiggy, received);
      await failSettingsWrites(db);
      await expectLater(
        c.read(smsCaptureSettingsCommandProvider.notifier).turnOff(),
        throwsA(isA<DataError>()),
      );
      expect(sms.calls, isNot(contains('clearPending')));
      expect(sms.pending, hasLength(1));
      expect(c.read(settingsProvider).readSms, isTrue);
    });

    test(
      'turnOn opens nothing while capture is unavailable or failed',
      () async {
        sms.currentStatus = captureStatus(hasDefaultSmsApp: false);
        final c = await onboarded();
        await c.read(smsCaptureAvailableProvider.future);
        final command = c.read(smsCaptureSettingsCommandProvider.notifier);
        await command.turnOn();
        expect(c.read(settingsProvider).readSms, isTrue);

        sms.errors['status'] = channelError('status');
        await c.read(smsCaptureAvailableProvider.notifier).refresh();
        expect(c.read(smsCaptureAvailableProvider).hasError, isTrue);
        await command.turnOn();
        expect(sms.calls, isNot(contains('openAccessSettings')));
      },
    );

    test('a clearPending channel error is swallowed after the write', () async {
      final c = await onboarded(readSms: true);
      sms.errors['clearPending'] = channelError('clearPending');
      await c.read(smsCaptureSettingsCommandProvider.notifier).turnOff();
      expect(c.read(settingsProvider).readSms, isFalse);
    });

    test('nothing else calls clearPending', () async {
      sms.currentStatus = captureStatus(listenerEnabled: false);
      final c = await onboarded(readSms: true);
      await c.read(smsCaptureSettingsCommandProvider.notifier).turnOn();
      await c.read(settingsProvider.notifier).setAutoAdd(false);
      await c.read(smsImportNotifierProvider.notifier).drain();
      expect(sms.calls, isNot(contains('clearPending')));
    });

    test('SettingsNotifier persists autoAdd and readSms', () async {
      final c = await onboarded();
      await c.read(settingsProvider.notifier).setAutoAdd(false);
      await c.read(settingsProvider.notifier).setReadSms(true);
      final stored = await SettingsRepository(db).load();
      expect(stored.autoAdd, isFalse);
      expect(stored.readSms, isTrue);
    });
  });

  group('restricted guidance provider', () {
    test('needs off at API 33+ and access asked for', () async {
      sms.currentStatus = captureStatus(listenerEnabled: false, apiLevel: 33);
      final c = await start(
        stored: AppSettings(
          onboardingDone: true,
          notificationAccessAsked: true,
        ),
      );
      await c.read(smsCaptureAvailableProvider.future);
      expect(c.read(smsRestrictedGuidanceProvider), isTrue);

      sms.currentStatus = captureStatus(listenerEnabled: false, apiLevel: 31);
      await c.read(smsCaptureAvailableProvider.notifier).refresh();
      expect(c.read(smsRestrictedGuidanceProvider), isFalse);
    });

    test('not before access was asked for', () async {
      sms.currentStatus = captureStatus(listenerEnabled: false, apiLevel: 34);
      final c = await start();
      await c.read(smsCaptureAvailableProvider.future);
      expect(c.read(smsRestrictedGuidanceProvider), isFalse);
    });
  });
}
