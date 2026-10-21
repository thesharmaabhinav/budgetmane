import 'package:budgetmane/data/errors/sms_channel_error.dart';
import 'package:budgetmane/data/sms/sms_channel_client.dart';
import 'package:budgetmane/domain/parsing/model/capture_status.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel(kSmsChannel);
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final calls = <MethodCall>[];

  void answer(Object? Function(MethodCall call) handler) {
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return handler(call);
    });
  }

  setUp(calls.clear);
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  final client = SmsChannelClient();

  test('fetchPending decodes a page of raw messages', () async {
    answer(
      (_) => {
        'epoch': -42,
        'more': true,
        'dropped': 3,
        'messages': [
          {
            'id': 7,
            'address': 'VM-HDFCBK-T',
            'body': 'Rs 100 debited',
            'receivedAtMs': 1760000000000,
          },
        ],
      },
    );
    final page = await client.fetchPending(afterId: 6, limit: 2);
    expect(calls.single.method, 'fetchPending');
    expect(calls.single.arguments, {'afterId': 6, 'limit': 2});
    expect(page.epoch, -42);
    expect(page.more, isTrue);
    expect(page.dropped, 3);
    expect(page.messages, [
      const PendingSms(
        id: 7,
        address: 'VM-HDFCBK-T',
        body: 'Rs 100 debited',
        receivedAtMs: 1760000000000,
      ),
    ]);
  });

  test('the write methods send their arguments', () async {
    answer((_) => null);
    await client.ack(5, [1, 2]);
    await client.ackDropped(5, 3);
    await client.clearPending();
    await client.setSenderKeys({'HDFCBK', 'SBIINB'});
    expect(calls.map((c) => c.method), [
      'ack',
      'ackDropped',
      'clearPending',
      'setSenderKeys',
    ]);
    expect(calls[0].arguments, {
      'epoch': 5,
      'ids': [1, 2],
    });
    expect(calls[1].arguments, {'epoch': 5, 'n': 3});
    expect(calls[3].arguments, {
      'keys': ['HDFCBK', 'SBIINB'],
    });
  });

  test('status decodes the capture status', () async {
    answer(
      (_) => {
        'listenerEnabled': true,
        'listenerConnected': false,
        'apiLevel': 29,
        'lowRam': true,
        'hasDefaultSmsApp': true,
      },
    );
    expect(
      await client.status(),
      const CaptureStatus(
        listenerEnabled: true,
        listenerConnected: false,
        apiLevel: 29,
        lowRam: true,
        hasDefaultSmsApp: true,
      ),
    );
  });

  test('recoverListener and the settings routes return the reply', () async {
    answer(
      (call) => switch (call.method) {
        'recoverListener' => 'toggled',
        'openAccessSettings' => true,
        _ => false,
      },
    );
    expect(await client.recoverListener(), 'toggled');
    expect(await client.openAccessSettings(), isTrue);
    expect(await client.openAppDetails(), isFalse);
  });

  test('a PlatformException becomes a SmsChannelError', () async {
    answer((_) => throw PlatformException(code: 'sms_channel', message: 'x'));
    await expectLater(
      client.status(),
      throwsA(
        isA<SmsChannelError>()
            .having((e) => e.method, 'method', 'status')
            .having((e) => e.code, 'code', 'sms_channel')
            .having((e) => e.message, 'message', 'x'),
      ),
    );
  });

  test('a missing channel becomes a SmsChannelError', () async {
    await expectLater(
      client.recoverListener(),
      throwsA(
        isA<SmsChannelError>().having(
          (e) => e.code,
          'code',
          SmsChannelError.missingPlugin,
        ),
      ),
    );
  });

  test('a malformed reply becomes a SmsChannelError', () async {
    answer((_) => {'epoch': 'x'});
    await expectLater(
      client.fetchPending(afterId: 0),
      throwsA(
        isA<SmsChannelError>().having(
          (e) => e.code,
          'code',
          SmsChannelError.badReply,
        ),
      ),
    );
    answer((_) => null);
    await expectLater(client.status(), throwsA(isA<SmsChannelError>()));
  });

  group('ticks', () {
    const events = MethodChannel(kSmsEventsChannel);
    tearDown(() => messenger.setMockMethodCallHandler(events, null));

    test('emits one event per tick', () async {
      messenger.setMockMethodCallHandler(events, (_) async => null);
      final received = <void>[];
      final sub = client.ticks().listen(received.add);
      await pumpEventQueue();
      for (var i = 0; i < 2; i++) {
        await messenger.handlePlatformMessage(
          kSmsEventsChannel,
          const StandardMethodCodec().encodeSuccessEnvelope(null),
          (_) {},
        );
      }
      expect(received, hasLength(2));
      await sub.cancel();
    });

    test('a missing channel is a SmsChannelError on the stream', () async {
      final errors = <Object>[];
      final sub = client.ticks().listen((_) {}, onError: errors.add);
      await pumpEventQueue();
      expect(errors.single, isA<SmsChannelError>());
      await sub.cancel();
    });
  });
}
