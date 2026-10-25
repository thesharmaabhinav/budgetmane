import 'package:budgetmane/data/errors/sms_channel_error.dart';
import 'package:budgetmane/data/platform/platform_channel_client.dart';
import 'package:budgetmane/domain/settings/model/app_version.dart';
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

  test('appVersion returns the version name and build number', () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'appVersion');
      return {'name': '0.1.0', 'buildNumber': 1};
    });
    expect(await client.appVersion(), const AppVersion('0.1.0', 1));
  });

  test('appVersion failures become SmsChannelError', () async {
    Matcher code(String c) =>
        throwsA(isA<SmsChannelError>().having((e) => e.code, 'code', c));

    await expectLater(client.appVersion(), code(SmsChannelError.missingPlugin));
    messenger.setMockMethodCallHandler(
      channel,
      (_) async => throw PlatformException(code: 'boom'),
    );
    await expectLater(client.appVersion(), code('boom'));
    for (final reply in <Object?>[
      null,
      '0.1.0',
      {'name': '0.1.0'},
      {'name': 1, 'buildNumber': 1},
      {'name': '0.1.0', 'buildNumber': '1'},
    ]) {
      messenger.setMockMethodCallHandler(channel, (_) async => reply);
      await expectLater(
        client.appVersion(),
        code(SmsChannelError.badReply),
        reason: '$reply',
      );
    }
  });
}
