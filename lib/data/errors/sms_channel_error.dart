/// A failed call on a native channel (`budgetmane/sms`, `budgetmane/sms_events`
/// or `budgetmane/platform`), rethrown by the channel clients in place of a
/// `PlatformException`, a `MissingPluginException` or a malformed reply.
///
/// Callers never crash on it: `smsCaptureAvailableProvider` re-derives the
/// capture state after one (AD-9). The UI never shows [toString].
final class SmsChannelError implements Exception {
  const SmsChannelError(this.method, this.code, [this.message, this.cause]);

  /// The channel method that failed, for example `status`.
  final String method;

  /// The platform error code, [missingPlugin] when the channel is not
  /// registered (a flavor without `src/notify/`, or the host), or
  /// [badReply] when the reply could not be decoded.
  final String code;

  /// The platform's message, when it sent one.
  final String? message;

  /// The underlying exception.
  final Object? cause;

  /// [code] when no handler is registered for the channel.
  static const String missingPlugin = 'missingPlugin';

  /// [code] when the reply had an unexpected shape.
  static const String badReply = 'badReply';

  @override
  String toString() => 'SmsChannelError($method, $code, $message)';
}
