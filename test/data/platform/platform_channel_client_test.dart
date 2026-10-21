import 'package:budgetmane/data/errors/sms_channel_error.dart';
import 'package:budgetmane/data/platform/platform_channel_client.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel(kPlatformChannel);
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  final client = PlatformChannelClient();

  test('hasNotify returns the build flag', () async {
    for (final flag in [true, false]) {
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'hasNotify');
        return flag;
      });
      expect(await client.hasNotify(), flag);
    }
  });

  test('failures become SmsChannelError', () async {
    await expectLater(
      client.hasNotify(),
      throwsA(
        isA<SmsChannelError>().having(
          (e) => e.code,
          'code',
          SmsChannelError.missingPlugin,
        ),
      ),
    );
    messenger.setMockMethodCallHandler(
      channel,
      (_) async => throw PlatformException(code: 'boom'),
    );
    await expectLater(
      client.hasNotify(),
      throwsA(isA<SmsChannelError>().having((e) => e.code, 'code', 'boom')),
    );
    messenger.setMockMethodCallHandler(channel, (_) async => 'yes');
    await expectLater(
      client.hasNotify(),
      throwsA(
        isA<SmsChannelError>().having(
          (e) => e.code,
          'code',
          SmsChannelError.badReply,
        ),
      ),
    );
  });
}
