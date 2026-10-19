import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The channel `MainActivity` answers with an `EventChannel` that forwards
/// Android's time, time-zone and date-change broadcasts.
const String kTimeChangeChannel = 'budgetmane/time_changes';

/// One event each time the device clock, time zone or date is changed.
///
/// Tests override it with their own stream. On platforms without the channel
/// (tests, the host) the default stream never emits and reports nothing.
final timeChangeProvider = Provider<Stream<void>>(
  (ref) => platformTimeChanges(),
);

/// The Android time-change broadcasts from [kTimeChangeChannel].
///
/// It speaks the `EventChannel` protocol itself, so that a
/// [MissingPluginException] from the `listen` call is swallowed instead of
/// being reported as a Flutter error. [messenger] defaults to the binding's.
Stream<void> platformTimeChanges({BinaryMessenger? messenger}) {
  const codec = StandardMethodCodec();
  late final StreamController<void> controller;
  BinaryMessenger resolve() =>
      messenger ?? ServicesBinding.instance.defaultBinaryMessenger;
  MethodChannel channel(BinaryMessenger m) =>
      MethodChannel(kTimeChangeChannel, codec, m);

  controller = StreamController<void>.broadcast(
    onListen: () async {
      final m = resolve();
      m.setMessageHandler(kTimeChangeChannel, (data) async {
        if (data == null) {
          await controller.close();
          return null;
        }
        try {
          codec.decodeEnvelope(data);
          controller.add(null);
        } on PlatformException {
          // A failed event carries no time change; drop it.
        }
        return null;
      });
      try {
        await channel(m).invokeMethod<void>('listen');
      } on MissingPluginException {
        m.setMessageHandler(kTimeChangeChannel, null);
      } on PlatformException {
        // The receiver could not register; the tick still runs at midnight
        // and on resume.
        m.setMessageHandler(kTimeChangeChannel, null);
      }
    },
    onCancel: () async {
      final m = resolve();
      m.setMessageHandler(kTimeChangeChannel, null);
      try {
        await channel(m).invokeMethod<void>('cancel');
      } on MissingPluginException {
        // No channel, nothing to cancel.
      } on PlatformException {
        // The receiver failed to unregister; nothing more to do from here.
      }
    },
  );
  return controller.stream;
}
