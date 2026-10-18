import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/time/model/clock.dart';

/// The device clock and time zone.
class SystemClock implements Clock {
  const SystemClock();

  @override
  int nowUtcMs() => DateTime.now().millisecondsSinceEpoch;

  @override
  Duration localOffsetAt(int utcMs) =>
      DateTime.fromMillisecondsSinceEpoch(utcMs).timeZoneOffset;
}

/// The [Clock] every command reads "now" from; tests override it with a
/// fixed clock.
final clockProvider = Provider<Clock>((ref) => const SystemClock());
