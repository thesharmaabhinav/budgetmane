import 'dart:async';

import 'package:flutter/services.dart';

import '../../domain/parsing/model/capture_status.dart';
import '../errors/sms_channel_error.dart';

/// The MethodChannel the Kotlin `SmsChannel` answers in notify flavors.
const String kSmsChannel = 'budgetmane/sms';

/// The EventChannel that ticks when the listener stores a message.
const String kSmsEventsChannel = 'budgetmane/sms_events';

/// One raw captured message (AD-9): Kotlin never parses it.
final class PendingSms {
  const PendingSms({
    required this.id,
    required this.address,
    required this.body,
    required this.receivedAtMs,
  });

  /// Monotonic within the page's epoch.
  final int id;

  /// The sender as the SMS app showed it (raw, not normalised).
  final String address;

  final String body;

  /// UTC epoch milliseconds.
  final int receivedAtMs;

  @override
  bool operator ==(Object other) =>
      other is PendingSms &&
      other.id == id &&
      other.address == address &&
      other.body == body &&
      other.receivedAtMs == receivedAtMs;

  @override
  int get hashCode => Object.hash(id, address, body, receivedAtMs);

  @override
  String toString() => 'PendingSms($id, $address, $receivedAtMs)';
}

/// A page of [SmsChannelClient.fetchPending].
final class PendingSmsPage {
  const PendingSmsPage({
    required this.epoch,
    required this.messages,
    required this.more,
    required this.dropped,
  });

  /// The store's epoch; acks with another epoch are no-ops.
  final int epoch;

  /// Ordered by id.
  final List<PendingSms> messages;

  /// More messages follow the last id.
  final bool more;

  /// Messages dropped by the 2000 cap and not yet acknowledged.
  final int dropped;
}

/// The Dart side of `budgetmane/sms` and `budgetmane/sms_events` (AD-9 Kotlin
/// channel). Every failure is thrown as a [SmsChannelError].
class SmsChannelClient {
  SmsChannelClient({this._messenger});

  final BinaryMessenger? _messenger;

  BinaryMessenger get _resolved =>
      _messenger ?? ServicesBinding.instance.defaultBinaryMessenger;

  MethodChannel get _channel =>
      MethodChannel(kSmsChannel, const StandardMethodCodec(), _resolved);

  /// Raw messages with `id > afterId`, ordered by id, at most [limit] (the
  /// store caps a page at 500).
  Future<PendingSmsPage> fetchPending({
    required int afterId,
    int limit = 500,
  }) => _call('fetchPending', {'afterId': afterId, 'limit': limit}, (reply) {
    final map = reply as Map<Object?, Object?>;
    return PendingSmsPage(
      epoch: map['epoch']! as int,
      more: map['more']! as bool,
      dropped: map['dropped']! as int,
      messages: [
        for (final item in map['messages']! as List<Object?>)
          switch (item) {
            final Map<Object?, Object?> m => PendingSms(
              id: m['id']! as int,
              address: m['address']! as String,
              body: m['body']! as String,
              receivedAtMs: m['receivedAtMs']! as int,
            ),
            _ => throw const FormatException('message is not a map'),
          },
      ],
    );
  });

  /// Removes exactly [ids]; a no-op when [epoch] is stale.
  Future<void> ack(int epoch, List<int> ids) =>
      _call('ack', {'epoch': epoch, 'ids': ids}, (_) {});

  /// Subtracts `min(n, dropped)`; a no-op when [epoch] is stale.
  Future<void> ackDropped(int epoch, int n) =>
      _call('ackDropped', {'epoch': epoch, 'n': n}, (_) {});

  /// Empties the pending messages and resets `dropped`.
  Future<void> clearPending() => _call('clearPending', null, (_) {});

  /// Replaces the sender-key mirror.
  Future<void> setSenderKeys(Iterable<String> keys) =>
      _call('setSenderKeys', {'keys': keys.toList()}, (_) {});

  /// Rebinds a disconnected listener when Kotlin's guard allows it. Returns
  /// Kotlin's outcome (`toggled`, `connected`, `notEnabled`, `tooSoon` or
  /// `rateLimited`).
  Future<String> recoverListener() =>
      _call('recoverListener', null, (reply) => reply! as String);

  /// The listener and device state that `classifySmsCapture` reads.
  Future<CaptureStatus> status() => _call('status', null, (reply) {
    final map = reply as Map<Object?, Object?>;
    return CaptureStatus(
      listenerEnabled: map['listenerEnabled']! as bool,
      listenerConnected: map['listenerConnected']! as bool,
      apiLevel: map['apiLevel']! as int,
      lowRam: map['lowRam']! as bool,
      hasDefaultSmsApp: map['hasDefaultSmsApp']! as bool,
    );
  });

  /// Opens the notification-access settings; false when no page could open.
  Future<bool> openAccessSettings() =>
      _call('openAccessSettings', null, (reply) => reply! as bool);

  /// Opens the app's info page; false when it could not open.
  Future<bool> openAppDetails() =>
      _call('openAppDetails', null, (reply) => reply! as bool);

  /// One event each time the listener stores a message while Dart listens.
  ///
  /// It speaks the EventChannel protocol itself (as `platformTimeChanges`
  /// does), so a missing channel becomes a [SmsChannelError] on the stream
  /// instead of a reported Flutter error.
  Stream<void> ticks() {
    const codec = StandardMethodCodec();
    late final StreamController<void> controller;
    MethodChannel channel(BinaryMessenger m) =>
        MethodChannel(kSmsEventsChannel, codec, m);

    controller = StreamController<void>.broadcast(
      onListen: () async {
        final m = _resolved;
        m.setMessageHandler(kSmsEventsChannel, (data) async {
          if (data == null) {
            await controller.close();
            return null;
          }
          try {
            codec.decodeEnvelope(data);
            controller.add(null);
          } on PlatformException catch (e) {
            controller.addError(
              SmsChannelError('sms_events', e.code, e.message, e),
            );
          }
          return null;
        });
        try {
          await channel(m).invokeMethod<void>('listen');
        } on MissingPluginException catch (e) {
          m.setMessageHandler(kSmsEventsChannel, null);
          controller.addError(
            SmsChannelError(
              'sms_events',
              SmsChannelError.missingPlugin,
              null,
              e,
            ),
          );
        } on PlatformException catch (e) {
          m.setMessageHandler(kSmsEventsChannel, null);
          controller.addError(
            SmsChannelError('sms_events', e.code, e.message, e),
          );
        }
      },
      onCancel: () async {
        final m = _resolved;
        m.setMessageHandler(kSmsEventsChannel, null);
        try {
          await channel(m).invokeMethod<void>('cancel');
        } on MissingPluginException {
          // No channel, nothing to cancel.
        } on PlatformException {
          // Nothing more to do from here.
        }
      },
    );
    return controller.stream;
  }

  Future<T> _call<T>(
    String method,
    Object? arguments,
    T Function(Object? reply) decode,
  ) async {
    final Object? reply;
    try {
      reply = await _channel.invokeMethod<Object?>(method, arguments);
    } on MissingPluginException catch (e) {
      throw SmsChannelError(method, SmsChannelError.missingPlugin, null, e);
    } on PlatformException catch (e) {
      throw SmsChannelError(method, e.code, e.message, e);
    }
    try {
      return decode(reply);
    } on TypeError catch (e) {
      throw SmsChannelError(method, SmsChannelError.badReply, '$e', e);
    } on FormatException catch (e) {
      throw SmsChannelError(method, SmsChannelError.badReply, e.message, e);
    }
  }
}
