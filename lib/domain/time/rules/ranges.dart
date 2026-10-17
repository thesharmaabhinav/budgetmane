import '../../errors/model/invalid_period_start_day_error.dart';
import '../model/clock.dart';
import '../model/range_kind.dart';
import '../model/time_range.dart';
import 'calendar_boundaries.dart';
import 'local_time.dart';

/// The [kind] range that contains [utcMs], in [clock]'s local time zone.
///
/// `week` runs from Monday 00:00 local to the next Monday, `period` from the
/// last calendar boundary for [periodStartDay] to the next, and `year` from
/// 1 January 00:00 local to the next 1 January.
///
/// Throws [InvalidPeriodStartDayError] for every [kind] when [periodStartDay]
/// is outside 1–31.
TimeRange rangeFor(
  RangeKind kind,
  int utcMs, {
  required int periodStartDay,
  required Clock clock,
}) {
  if (periodStartDay < 1 || periodStartDay > 31) {
    throw InvalidPeriodStartDayError(periodStartDay);
  }
  final local = localWallClock(utcMs, clock);
  switch (kind) {
    case RangeKind.week:
      final monday = local.day - (local.weekday - DateTime.monday);
      return TimeRange(
        localMidnightUtcMs(local.year, local.month, monday, clock),
        localMidnightUtcMs(local.year, local.month, monday + 7, clock),
      );
    case RangeKind.period:
      return periodContaining(utcMs, periodStartDay, clock);
    case RangeKind.year:
      return TimeRange(
        localMidnightUtcMs(local.year, 1, 1, clock),
        localMidnightUtcMs(local.year + 1, 1, 1, clock),
      );
  }
}
