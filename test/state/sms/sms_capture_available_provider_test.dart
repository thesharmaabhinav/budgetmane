import 'package:budgetmane/data/errors/sms_channel_error.dart';
import 'package:budgetmane/domain/parsing/model/sms_capture_state.dart';
import 'package:budgetmane/state/sms/sms_capture_available_provider.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_sms_channels.dart';
import '../../support/lifecycle.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();

  late FakePlatformChannel platform;
  late FakeSmsChannel sms;

  setUp(() {
    platform = FakePlatformChannel();
    sms = FakeSmsChannel();
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  });

  ProviderContainer container() =>
      ProviderContainer.test(overrides: fakeSmsChannelOverrides(platform, sms));

  test(
    'a flavor without notify is unavailable and never asks status',
    () async {
      platform.hasNotifyFlag = false;
      final c = container();
      expect(
        await c.read(smsCaptureAvailableProvider.future),
        const SmsCaptureUnavailable(SmsCaptureUnavailableReason.noNotifyFlavor),
      );
      expect(sms.calls, isEmpty);
    },
  );

  test('derives available, off and unavailable from status', () async {
    final c = container();
    expect(
      await c.read(smsCaptureAvailableProvider.future),
      const SmsCaptureAvailable(),
    );

    sms.currentStatus = captureStatus(listenerEnabled: false);
    await c.read(smsCaptureAvailableProvider.notifier).refresh();
    expect(
      c.read(smsCaptureAvailableProvider).value,
      const SmsCaptureOff(apiLevel: 34),
    );

    sms.currentStatus = captureStatus(lowRam: true, apiLevel: 29);
    await c.read(smsCaptureAvailableProvider.notifier).refresh();
    expect(
      c.read(smsCaptureAvailableProvider).value,
      const SmsCaptureUnavailable(SmsCaptureUnavailableReason.lowRamLegacy),
    );

    sms.currentStatus = captureStatus(hasDefaultSmsApp: false);
    await c.read(smsCaptureAvailableProvider.notifier).refresh();
    expect(
      c.read(smsCaptureAvailableProvider).value,
      const SmsCaptureUnavailable(SmsCaptureUnavailableReason.noDefaultSmsApp),
    );
  });

  test('re-derives on app resume (the return from Settings)', () async {
    sms.currentStatus = captureStatus(listenerEnabled: false);
    final c = container();
    final states = <AsyncValue<SmsCaptureState>>[];
    c.listen(smsCaptureAvailableProvider, (_, next) => states.add(next));
    expect(
      await c.read(smsCaptureAvailableProvider.future),
      const SmsCaptureOff(apiLevel: 34),
    );

    sms.currentStatus = captureStatus();
    pauseAndResume(binding, () {});
    await pumpEventQueue();
    expect(
      c.read(smsCaptureAvailableProvider).value,
      const SmsCaptureAvailable(),
    );
    expect(sms.calls.where((m) => m == 'status'), hasLength(2));
  });

  test('a channel error is an AsyncError, and a refresh re-derives', () async {
    sms.errors['status'] = channelError('status');
    final c = container();
    c.listen(smsCaptureAvailableProvider, (_, _) {});
    await expectLater(
      c.read(smsCaptureAvailableProvider.future),
      throwsA(isA<SmsChannelError>()),
    );
    expect(c.read(smsCaptureAvailableProvider).hasError, isTrue);

    sms.errors.clear();
    sms.currentStatus = captureStatus(listenerEnabled: false);
    await c.read(smsCaptureAvailableProvider.notifier).refresh();
    expect(
      c.read(smsCaptureAvailableProvider).value,
      const SmsCaptureOff(apiLevel: 34),
    );
  });

  test('a failed flavor flag is asked again on refresh', () async {
    platform.error = channelError('hasNotify');
    final c = container();
    c.listen(smsCaptureAvailableProvider, (_, _) {});
    await expectLater(
      c.read(smsCaptureAvailableProvider.future),
      throwsA(isA<SmsChannelError>()),
    );

    platform.error = null;
    await c.read(smsCaptureAvailableProvider.notifier).refresh();
    expect(
      c.read(smsCaptureAvailableProvider).value,
      const SmsCaptureAvailable(),
    );
    expect(platform.calls, 2);
  });

  test('a successful flavor flag is read once', () async {
    final c = container();
    await c.read(smsCaptureAvailableProvider.future);
    await c.read(smsCaptureAvailableProvider.notifier).refresh();
    await c.read(smsCaptureAvailableProvider.notifier).refresh();
    expect(platform.calls, 1);
  });
}
