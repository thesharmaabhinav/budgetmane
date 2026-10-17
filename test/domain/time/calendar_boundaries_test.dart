import 'package:budgetmane/domain/errors/model/invalid_period_start_day_error.dart';
import 'package:budgetmane/domain/time/model/time_range.dart';
import 'package:budgetmane/domain/time/rules/calendar_boundaries.dart';
import 'package:budgetmane/domain/time/rules/local_time.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fixed_clock.dart';

void main() {
  final clock = FixedClock(
    localMs(ist, 2026, 10, 17, 12),
    offsetAt: fixedZone(ist),
  );

  int istMs(int y, int m, int d, [int h = 0, int min = 0]) =>
      localMs(ist, y, m, d, h, min);

  TimeRange istRange(List<int> start, List<int> end) => TimeRange(
    istMs(start[0], start[1], start[2]),
    istMs(end[0], end[1], end[2]),
  );

  group('boundaryInMonth', () {
    test('is local midnight on the start day', () {
      expect(boundaryInMonth(2026, 10, 1, clock), istMs(2026, 10, 1));
      expect(boundaryInMonth(2026, 10, 15, clock), istMs(2026, 10, 15));
    });

    test('clamps to the last day of a short month', () {
      expect(boundaryInMonth(2027, 2, 31, clock), istMs(2027, 2, 28));
      expect(boundaryInMonth(2028, 2, 31, clock), istMs(2028, 2, 29));
      expect(boundaryInMonth(2027, 2, 29, clock), istMs(2027, 2, 28));
      expect(boundaryInMonth(2028, 2, 29, clock), istMs(2028, 2, 29));
      expect(boundaryInMonth(2028, 2, 30, clock), istMs(2028, 2, 29));
      expect(boundaryInMonth(2026, 4, 31, clock), istMs(2026, 4, 30));
      expect(boundaryInMonth(2026, 3, 31, clock), istMs(2026, 3, 31));
    });

    test('rolls months over the year end', () {
      expect(boundaryInMonth(2026, 13, 15, clock), istMs(2027, 1, 15));
      expect(boundaryInMonth(2027, 0, 15, clock), istMs(2026, 12, 15));
    });

    test('rejects a start day outside 1-31', () {
      for (final day in [0, 32, -1]) {
        expect(
          () => boundaryInMonth(2026, 10, day, clock),
          throwsA(
            isA<InvalidPeriodStartDayError>().having((e) => e.day, 'day', day),
          ),
        );
      }
    });

    test('uses the first valid instant when DST skips midnight', () {
      // Clocks jump from 00:00 (UTC-4) to 01:00 (UTC-3) on 6 September 2026.
      final transition = DateTime.utc(2026, 9, 6, 4);
      final gapClock = FixedClock(
        0,
        offsetAt: steppedZone(
          transition: transition,
          before: const Duration(hours: -4),
          after: const Duration(hours: -3),
        ),
      );
      final boundary = boundaryInMonth(2026, 9, 6, gapClock);
      expect(boundary, transition.millisecondsSinceEpoch);
      final local = localWallClock(boundary, gapClock);
      expect([local.day, local.hour, local.minute], [6, 1, 0]);
      // Other months in that zone are unaffected.
      expect(
        boundaryInMonth(2026, 10, 6, gapClock),
        localMs(const Duration(hours: -3), 2026, 10, 6),
      );
    });

    test('handles a gap that starts before midnight', () {
      // Clocks jump from 23:30 (UTC+10:30) to 00:30 (UTC+11:30) on 4 October.
      final transition = DateTime.utc(2026, 10, 3, 13);
      final gapClock = FixedClock(
        0,
        offsetAt: steppedZone(
          transition: transition,
          before: const Duration(hours: 10, minutes: 30),
          after: const Duration(hours: 11, minutes: 30),
        ),
      );
      final boundary = boundaryInMonth(2026, 10, 4, gapClock);
      expect(boundary, transition.millisecondsSinceEpoch);
      final local = localWallClock(boundary, gapClock);
      expect([local.day, local.hour, local.minute], [4, 0, 30]);
    });

    test('uses the earlier instant when midnight occurs twice', () {
      // Clocks fall back from 01:00 (UTC+2) to 00:00 (UTC+1) on 1 November.
      final overlapClock = FixedClock(
        0,
        offsetAt: steppedZone(
          transition: DateTime.utc(2026, 10, 31, 23),
          before: const Duration(hours: 2),
          after: const Duration(hours: 1),
        ),
      );
      expect(
        boundaryInMonth(2026, 11, 1, overlapClock),
        DateTime.utc(2026, 10, 31, 22).millisecondsSinceEpoch,
      );
    });
  });

  group('periodContaining', () {
    test('periodStartDay 1 runs over the calendar month', () {
      expect(
        periodContaining(istMs(2026, 10, 17, 12), 1, clock),
        istRange([2026, 10, 1], [2026, 11, 1]),
      );
    });

    test('uses the local month, not the UTC month', () {
      // 1 November 2026 01:00 IST is still 31 October in UTC.
      final instant = istMs(2026, 11, 1, 1);
      expect(
        DateTime.fromMillisecondsSinceEpoch(instant, isUtc: true).month,
        10,
      );
      expect(
        periodContaining(instant, 1, clock),
        istRange([2026, 11, 1], [2026, 12, 1]),
      );
    });

    test('periodStartDay 15 runs from the 15th to the 15th', () {
      expect(
        periodContaining(istMs(2026, 10, 17), 15, clock),
        istRange([2026, 10, 15], [2026, 11, 15]),
      );
      expect(
        periodContaining(istMs(2026, 10, 14, 23, 59), 15, clock),
        istRange([2026, 9, 15], [2026, 10, 15]),
      );
    });

    test('periodStartDay 15 crosses the year end', () {
      expect(
        periodContaining(istMs(2026, 12, 20), 15, clock),
        istRange([2026, 12, 15], [2027, 1, 15]),
      );
      expect(
        periodContaining(istMs(2027, 1, 10), 15, clock),
        istRange([2026, 12, 15], [2027, 1, 15]),
      );
    });

    test('periodStartDay 29 clamps in a non-leap February', () {
      expect(
        periodContaining(istMs(2027, 2, 28, 10), 29, clock),
        istRange([2027, 2, 28], [2027, 3, 29]),
      );
      expect(
        periodContaining(istMs(2027, 2, 27), 29, clock),
        istRange([2027, 1, 29], [2027, 2, 28]),
      );
    });

    test('periodStartDay 29 lands on 29 February in a leap year', () {
      expect(
        periodContaining(istMs(2028, 2, 29, 10), 29, clock),
        istRange([2028, 2, 29], [2028, 3, 29]),
      );
    });

    test('periodStartDay 30 clamps to 29 February in a leap year', () {
      expect(
        periodContaining(istMs(2028, 3, 15), 30, clock),
        istRange([2028, 2, 29], [2028, 3, 30]),
      );
    });

    test('periodStartDay 31 follows each month end', () {
      expect(
        periodContaining(istMs(2027, 3, 1), 31, clock),
        istRange([2027, 2, 28], [2027, 3, 31]),
      );
      expect(
        periodContaining(istMs(2028, 2, 10), 31, clock),
        istRange([2028, 1, 31], [2028, 2, 29]),
      );
      expect(
        periodContaining(istMs(2026, 4, 30, 8), 31, clock),
        istRange([2026, 4, 30], [2026, 5, 31]),
      );
    });

    test('an instant exactly at a boundary starts the new period', () {
      final boundary = istMs(2026, 10, 15);
      expect(
        periodContaining(boundary, 15, clock),
        istRange([2026, 10, 15], [2026, 11, 15]),
      );
      expect(
        periodContaining(boundary - 1, 15, clock),
        istRange([2026, 9, 15], [2026, 10, 15]),
      );
    });

    test('the period contains its start but not its end', () {
      final period = periodContaining(istMs(2026, 10, 17), 1, clock);
      expect(period.contains(period.startUtcMs), isTrue);
      expect(period.contains(period.endUtcMs - 1), isTrue);
      expect(period.contains(period.endUtcMs), isFalse);
    });

    test('rejects a start day outside 1-31', () {
      expect(
        () => periodContaining(istMs(2026, 10, 17), 0, clock),
        throwsA(isA<InvalidPeriodStartDayError>()),
      );
      expect(
        () => periodContaining(istMs(2026, 10, 17), 32, clock),
        throwsA(isA<InvalidPeriodStartDayError>()),
      );
    });
  });
}
