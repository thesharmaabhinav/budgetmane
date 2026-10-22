import 'package:budgetmane/data/db/app_database.dart';
import 'package:budgetmane/data/repositories/settings_repository.dart';
import 'package:budgetmane/domain/parsing/model/sms_capture_state.dart';
import 'package:budgetmane/state/database_provider.dart';
import 'package:budgetmane/state/settings/settings_provider.dart';
import 'package:budgetmane/state/sms/sms_capture_available_provider.dart';
import 'package:budgetmane/state/sms/sms_import_notifier.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_sms_channels.dart';
import '../../support/lifecycle.dart';
import '../../support/test_database.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();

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

  ProviderContainer container() => ProviderContainer.test(
    overrides: [
      databaseProvider.overrideWithValue(db),
      ...fakeSmsChannelOverrides(platform, sms),
    ],
  );

  int recoveries() => sms.calls.where((m) => m == 'recoverListener').length;

  test('start runs recoverListener once, then re-derives', () async {
    final c = container();
    c.read(smsImportNotifierProvider);
    await pumpEventQueue();
    expect(recoveries(), 1);
    expect(sms.calls.last, 'status');
    expect(
      c.read(smsCaptureAvailableProvider).value,
      const SmsCaptureAvailable(),
    );
  });

  test('every resume runs recoverListener again', () async {
    final c = container();
    c.read(smsImportNotifierProvider);
    await pumpEventQueue();
    pauseAndResume(binding, () {});
    await pumpEventQueue();
    pauseAndResume(binding, () {});
    await pumpEventQueue();
    expect(recoveries(), 3);
  });

  test('a flavor without notify never calls the SMS channel', () async {
    platform.hasNotifyFlag = false;
    final c = container();
    c.read(smsImportNotifierProvider);
    await pumpEventQueue();
    pauseAndResume(binding, () {});
    await pumpEventQueue();
    expect(sms.calls, isEmpty);
  });

  test('a failing flavor flag makes no SMS call and never throws', () async {
    platform.error = channelError('hasNotify');
    final c = container();
    c.read(smsImportNotifierProvider);
    await pumpEventQueue();
    expect(sms.calls, isEmpty);
  });

  test('a recover error re-derives the capture state', () async {
    sms.errors['recoverListener'] = channelError('recoverListener');
    sms.currentStatus = captureStatus(listenerEnabled: false);
    final c = container();
    await c.read(smsImportNotifierProvider.notifier).recoverListener();
    expect(sms.calls, containsAllInOrder(['recoverListener', 'status']));
    expect(
      c.read(smsCaptureAvailableProvider).value,
      const SmsCaptureOff(apiLevel: 34),
    );
  });

  test('openSmsCaptureSettings sets notificationAccessAsked and opens '
      'the access settings', () async {
    final c = container();
    await c.read(settingsProvider.notifier).load();
    expect(c.read(settingsProvider).notificationAccessAsked, isFalse);

    final opened = await c
        .read(smsImportNotifierProvider.notifier)
        .openSmsCaptureSettings();
    expect(opened, isTrue);
    expect(sms.calls, contains('openAccessSettings'));
    expect(c.read(settingsProvider).notificationAccessAsked, isTrue);
    expect(
      (await SettingsRepository(db).load()).notificationAccessAsked,
      isTrue,
    );
  });

  test('openSmsCaptureSettings returns false and re-derives on a channel '
      'error', () async {
    sms.errors['openAccessSettings'] = channelError('openAccessSettings');
    final c = container();
    final opened = await c
        .read(smsImportNotifierProvider.notifier)
        .openSmsCaptureSettings();
    expect(opened, isFalse);
    expect(sms.calls, containsAllInOrder(['openAccessSettings', 'status']));
    expect(c.read(settingsProvider).notificationAccessAsked, isTrue);
  });

  test('openAppDetails opens app info', () async {
    final c = container();
    expect(
      await c.read(smsImportNotifierProvider.notifier).openAppDetails(),
      isTrue,
    );
    expect(sms.calls, contains('openAppDetails'));

    sms.errors['openAppDetails'] = channelError('openAppDetails');
    expect(
      await c.read(smsImportNotifierProvider.notifier).openAppDetails(),
      isFalse,
    );
  });
}
