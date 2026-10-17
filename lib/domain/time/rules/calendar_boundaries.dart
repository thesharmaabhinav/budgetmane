import 'dart:math';

import '../../errors/model/invalid_period_start_day_error.dart';
import '../model/clock.dart';
import '../model/time_range.dart';
import 'local_time.dart';

/// The calendar boundary in [year]-[month]: local 00:00 on [periodStartDay],
/// clamped to the month's last day (31 in February gives the 28th or 29th).
///
/// Out-of-range months roll over as in [DateTime.utc]. Throws
/// [InvalidPeriodStartDayError] when [periodStartDay] is outside 1–31.
int boundaryInMonth(int year, int month, int periodStartDay, Clock clock) {
  _checkPeriodStartDay(periodStartDay);
  final first = DateTime.utc(year, month);
  final lastDay = DateTime.utc(first.year, first.month + 1, 0).day;
  return localMidnightUtcMs(
    first.year,
    first.month,
    min(periodStartDay, lastDay),
    clock,
  );
}

/// The period containing [utcMs]: from the last calendar boundary at or before
/// it to the next one.
///
/// Throws [InvalidPeriodStartDayError] when [periodStartDay] is outside 1–31.
TimeRange periodContaining(int utcMs, int periodStartDay, Clock clock) {
  _checkPeriodStartDay(periodStartDay);
  final local = localWallClock(utcMs, clock);
  final year = local.year;
  final month = local.month;
  final boundary = boundaryInMonth(year, month, periodStartDay, clock);
  if (utcMs >= boundary) {
    return TimeRange(
      boundary,
      boundaryInMonth(year, month + 1, periodStartDay, clock),
    );
  }
  return TimeRange(
    boundaryInMonth(year, month - 1, periodStartDay, clock),
    boundary,
  );
}

void _checkPeriodStartDay(int day) {
  if (day < 1 || day > 31) throw InvalidPeriodStartDayError(day);
}
