import 'package:budgetmane/domain/time/model/clock.dart';

/// A [Clock] for tests: a fixed "now" and a simulated local time zone.
class FixedClock implements Clock {
  FixedClock(this._nowUtcMs, {Duration Function(int utcMs)? offsetAt})
    : _offsetAt = offsetAt ?? fixedZone(Duration.zero);

  final int _nowUtcMs;
  final Duration Function(int utcMs) _offsetAt;

  @override
  int nowUtcMs() => _nowUtcMs;

  @override
  Duration localOffsetAt(int utcMs) => _offsetAt(utcMs);
}

/// India Standard Time, UTC+05:30 all year.
const ist = Duration(hours: 5, minutes: 30);

/// A zone with the same [offset] at every instant.
Duration Function(int) fixedZone(Duration offset) =>
    (_) => offset;

/// A zone whose offset changes from [before] to [after] at [transition].
///
/// With `after > before` local clocks spring forward (a gap); with
/// `after < before` they fall back (an overlap).
Duration Function(int) steppedZone({
  required DateTime transition,
  required Duration before,
  required Duration after,
}) {
  final transitionMs = transition.millisecondsSinceEpoch;
  return (utcMs) => utcMs < transitionMs ? before : after;
}

/// The UTC epoch milliseconds of a local wall-clock time at [offset].
int localMs(
  Duration offset,
  int year,
  int month,
  int day, [
  int hour = 0,
  int minute = 0,
]) =>
    DateTime.utc(year, month, day, hour, minute).millisecondsSinceEpoch -
    offset.inMilliseconds;

/// A [Clock] whose "now" a test can move, in a simulated local time zone.
class MutableClock implements Clock {
  MutableClock(this.now, {Duration Function(int utcMs)? offsetAt})
    : _offsetAt = offsetAt ?? fixedZone(Duration.zero);

  int now;
  final Duration Function(int utcMs) _offsetAt;

  @override
  int nowUtcMs() => now;

  @override
  Duration localOffsetAt(int utcMs) => _offsetAt(utcMs);
}
