import '../../time/model/clock.dart';
import '../../time/model/time_range.dart';
import '../../time/rules/local_time.dart';
import '../model/hp_band.dart';

/// The lowest `hpRatio` of the [HpBand.healthy] band.
const double kHealthyBandFloor = 0.4;

/// The band of [ratio]: [HpBand.healthy] at or above [kHealthyBandFloor],
/// [HpBand.low] from 0 up to it, and [HpBand.debt] below 0.
HpBand hpBandOf(double ratio) {
  if (ratio < 0) return HpBand.debt;
  if (ratio < kHealthyBandFloor) return HpBand.low;
  return HpBand.healthy;
}

/// How many local dates, in [clock]'s zone, run from the date of [nowUtcMs]
/// through the last local date of [period] (the date of its last instant),
/// both included: 1 on the period's last day.
///
/// Returns 0 when [nowUtcMs] is at or after the period's end.
int daysLeftInPeriod(TimeRange period, int nowUtcMs, Clock clock) {
  if (nowUtcMs >= period.endUtcMs) return 0;
  final today = _localDate(nowUtcMs, clock);
  final last = _localDate(period.endUtcMs - 1, clock);
  // Both are UTC midnights carrying local dates, so the gap is whole days.
  return last.difference(today).inDays + 1;
}

DateTime _localDate(int utcMs, Clock clock) {
  final wall = localWallClock(utcMs, clock);
  return DateTime.utc(wall.year, wall.month, wall.day);
}
