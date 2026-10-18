import '../model/clock.dart';
import 'local_time.dart';

/// The `occurredAt` (UTC epoch ms) for an entry the user dated local
/// [year]-[month]-[day], by [clock].
///
/// Today, or a later day, gives now. An earlier day gives that local day at
/// now's local time of day, so entries on one day keep their entry order and
/// no DST-skipped midnight is ever needed; if a DST gap skips that time, the
/// first valid local instant after it is used. The result is never after now.
int occurredAtFor(int year, int month, int day, Clock clock) {
  final now = clock.nowUtcMs();
  final today = localWallClock(now, clock);
  final picked = DateTime.utc(year, month, day);
  final todayDate = DateTime.utc(today.year, today.month, today.day);
  if (!picked.isBefore(todayDate)) return now;

  final wall = DateTime.utc(
    picked.year,
    picked.month,
    picked.day,
    today.hour,
    today.minute,
    today.second,
    today.millisecond,
  ).millisecondsSinceEpoch;
  final result = localWallClockToUtcMs(wall, clock);
  return result < now ? result : now;
}
