import '../model/clock.dart';

/// The local wall-clock time at [utcMs], in the zone that [clock] reports.
///
/// The result is a UTC [DateTime] used only to carry the local fields (year,
/// month, day, weekday, hour); its instant is not [utcMs].
DateTime localWallClock(int utcMs, Clock clock) =>
    DateTime.fromMillisecondsSinceEpoch(
      utcMs + clock.localOffsetAt(utcMs).inMilliseconds,
      isUtc: true,
    );

/// The UTC instant of local 00:00 on [year]-[month]-[day].
///
/// Out-of-range months and days roll over as in [DateTime.utc]. When 00:00
/// occurs twice on that date, the earlier instant is returned. When a DST
/// transition skips 00:00, the first valid local instant after it is returned.
/// Assumes at most one offset change within a day of that midnight.
int localMidnightUtcMs(int year, int month, int day, Clock clock) {
  const dayMs = Duration.millisecondsPerDay;
  final wall = DateTime.utc(year, month, day).millisecondsSinceEpoch;
  final offsetBefore = _offsetMs(wall - dayMs, clock);
  final offsetAfter = _offsetMs(wall + dayMs, clock);

  int? earliest;
  for (final offset in {offsetBefore, offsetAfter}) {
    final candidate = wall - offset;
    if (_offsetMs(candidate, clock) == offset &&
        (earliest == null || candidate < earliest)) {
      earliest = candidate;
    }
  }
  if (earliest != null) return earliest;

  // 00:00 falls in a gap: find the instant the offset switches to the new one.
  var low = wall - offsetAfter;
  var high = wall - offsetBefore;
  while (high - low > 1) {
    final mid = low + (high - low) ~/ 2;
    if (_offsetMs(mid, clock) == offsetAfter) {
      high = mid;
    } else {
      low = mid;
    }
  }
  return high;
}

int _offsetMs(int utcMs, Clock clock) =>
    clock.localOffsetAt(utcMs).inMilliseconds;
