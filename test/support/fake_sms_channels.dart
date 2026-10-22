import 'dart:async';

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

  /// Every call in order, `setSenderKeys` pushes included.
  final List<String> order = [];
  bool openResult = true;

  Future<T> _record<T>(String method, T Function() reply) async {
    calls.add(method);
    order.add(method);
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

  // The in-memory PendingStore.

  /// The store's epoch; an ack with another epoch is a no-op.
  int epoch = 7;

  /// Messages the store dropped at its cap and not yet acknowledged.
  int dropped = 0;

  /// The pending messages, in id order.
  final List<PendingSms> pending = [];

  /// The most messages one `fetchPending` returns.
  int pageSize = 500;

  int _nextId = 1;

  /// The `afterId` of every `fetchPending` call.
  final List<int> fetches = [];

  /// Every `ack` call, written `epoch: [ids]` (for example `7: [1, 2]`).
  final List<String> acks = [];

  /// Every `ackDropped(epoch, n)` call.
  final List<(int, int)> droppedAcks = [];

  /// Every `setSenderKeys` push, in order. Pushes are not added to [calls].
  final List<Set<String>> pushes = [];

  /// When set, `fetchPending` waits for it before answering.
  Completer<void>? fetchGate;

  /// Runs before each `fetchPending` answers.
  void Function()? onFetch;

  /// Drives [ticks].
  final StreamController<void> tickController =
      StreamController<void>.broadcast();

  /// Adds a captured message with the next id and returns it.
  PendingSms addPending(String address, String body, int receivedAtMs) {
    final message = PendingSms(
      id: _nextId++,
      address: address,
      body: body,
      receivedAtMs: receivedAtMs,
    );
    pending.add(message);
    return message;
  }

  @override
  Future<PendingSmsPage> fetchPending({
    required int afterId,
    int limit = 500,
  }) async {
    calls.add('fetchPending');
    order.add('fetchPending');
    fetches.add(afterId);
    if (fetchGate case final gate?) await gate.future;
    onFetch?.call();
    if (errors['fetchPending'] case final e?) throw e;
    final after = [
      for (final m in pending)
        if (m.id > afterId) m,
    ];
    final size = limit < pageSize ? limit : pageSize;
    return PendingSmsPage(
      epoch: epoch,
      messages: after.take(size).toList(),
      more: after.length > size,
      dropped: dropped,
    );
  }

  @override
  Future<void> ack(int epoch, List<int> ids) => _record('ack', () {
    acks.add('$epoch: $ids');
    if (epoch == this.epoch) pending.removeWhere((m) => ids.contains(m.id));
  });

  @override
  Future<void> ackDropped(int epoch, int n) => _record('ackDropped', () {
    droppedAcks.add((epoch, n));
    if (epoch == this.epoch) dropped -= n < dropped ? n : dropped;
  });

  @override
  Future<void> clearPending() => _record('clearPending', () {
    pending.clear();
    dropped = 0;
  });

  @override
  Future<void> setSenderKeys(Iterable<String> keys) async {
    pushes.add(keys.toSet());
    order.add('setSenderKeys');
    if (errors['setSenderKeys'] case final e?) throw e;
  }

  @override
  Stream<void> ticks() => tickController.stream;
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
