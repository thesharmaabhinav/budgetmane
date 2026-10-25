import 'package:flutter/services.dart';

import '../../domain/settings/model/app_version.dart';
import '../errors/sms_channel_error.dart';

/// The MethodChannel `MainActivity` answers in every flavor.
const String kPlatformChannel = 'budgetmane/platform';

/// The Dart side of `budgetmane/platform` (AD-9 Flavor flag).
class PlatformChannelClient {
  PlatformChannelClient({this._messenger});

  final BinaryMessenger? _messenger;

  MethodChannel get _channel => MethodChannel(
    kPlatformChannel,
    const StandardMethodCodec(),
    _messenger ?? ServicesBinding.instance.defaultBinaryMessenger,
  );

  /// Whether this build's flavor has SMS capture: `BuildConfig.HAS_NOTIFY`,
  /// generated from Gradle's `notifyFlavors`. Throws [SmsChannelError] when
  /// the call fails, including on a host without the channel.
  Future<bool> hasNotify() async {
    final Object? reply;
    try {
      reply = await _channel.invokeMethod<Object?>('hasNotify');
    } on MissingPluginException catch (e) {
      throw SmsChannelError(
        'hasNotify',
        SmsChannelError.missingPlugin,
        null,
        e,
      );
    } on PlatformException catch (e) {
      throw SmsChannelError('hasNotify', e.code, e.message, e);
    }
    if (reply is! bool) {
      throw SmsChannelError('hasNotify', SmsChannelError.badReply, '$reply');
    }
    return reply;
  }

  /// The app version: `BuildConfig.VERSION_NAME` and `BuildConfig.BUILD_NUMBER`
  /// (the pubspec build number, not the per-ABI versionCode). Throws
  /// [SmsChannelError] when the call fails or the reply is not a map with a
  /// `String` name and an `int` buildNumber.
  Future<AppVersion> appVersion() async {
    final Object? reply;
    try {
      reply = await _channel.invokeMethod<Object?>('appVersion');
    } on MissingPluginException catch (e) {
      throw SmsChannelError(
        'appVersion',
        SmsChannelError.missingPlugin,
        null,
        e,
      );
    } on PlatformException catch (e) {
      throw SmsChannelError('appVersion', e.code, e.message, e);
    }
    if (reply case {
      'name': final String name,
      'buildNumber': final int buildNumber,
    }) {
      return AppVersion(name, buildNumber);
    }
    throw SmsChannelError('appVersion', SmsChannelError.badReply, '$reply');
  }
}
