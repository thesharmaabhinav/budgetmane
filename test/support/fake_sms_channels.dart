import 'package:budgetmane/data/errors/sms_channel_error.dart';
import 'package:budgetmane/data/platform/platform_channel_client.dart';
import 'package:budgetmane/data/sms/sms_channel_client.dart';
import 'package:budgetmane/domain/parsing/model/capture_status.dart';
import 'package:budgetmane/state/sms/sms_capture_available_provider.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

/// A `budgetmane/platform` client with a settable flag; [error] makes
/// `hasNotify` throw.
class FakePlatformChannel extends PlatformChannelClient {
  FakePlatformChannel({this.hasNotifyFlag = true});

  bool hasNotifyFlag;
  SmsChannelError? error;
  int calls = 0;

  @override
  Future<bool> hasNotify() async {
    calls++;
    if (error case final e?) throw e;
    return hasNotifyFlag;
  }
}

/// A `budgetmane/sms` client that records calls. `status()` returns
/// [currentStatus]; [errors] makes the named method throw.
class FakeSmsChannel extends SmsChannelClient {
  FakeSmsChannel({CaptureStatus? status})
    : currentStatus = status ?? captureStatus();

  CaptureStatus currentStatus;
  final Map<String, SmsChannelError> errors = {};
  final List<String> calls = [];
  bool openResult = true;

  Future<T> _record<T>(String method, T Function() reply) async {
    calls.add(method);
    if (errors[method] case final e?) throw e;
    return reply();
  }

  @override
  Future<CaptureStatus> status() => _record('status', () => currentStatus);

  @override
  Future<String> recoverListener() =>
      _record('recoverListener', () => 'connected');

  @override
  Future<bool> openAccessSettings() =>
      _record('openAccessSettings', () => openResult);

  @override
  Future<bool> openAppDetails() => _record('openAppDetails', () => openResult);
}

/// A [CaptureStatus] that classifies as available unless changed.
CaptureStatus captureStatus({
  bool listenerEnabled = true,
  bool listenerConnected = true,
  int apiLevel = 34,
  bool lowRam = false,
  bool hasDefaultSmsApp = true,
}) => CaptureStatus(
  listenerEnabled: listenerEnabled,
  listenerConnected: listenerConnected,
  apiLevel: apiLevel,
  lowRam: lowRam,
  hasDefaultSmsApp: hasDefaultSmsApp,
);

/// A channel error for [method].
SmsChannelError channelError(String method) =>
    SmsChannelError(method, 'sms_channel', 'revoked');

/// Overrides both channel clients with [platform] and [sms].
List<Override> fakeSmsChannelOverrides(
  FakePlatformChannel platform,
  FakeSmsChannel sms,
) => [
  platformChannelClientProvider.overrideWithValue(platform),
  smsChannelClientProvider.overrideWithValue(sms),
];
