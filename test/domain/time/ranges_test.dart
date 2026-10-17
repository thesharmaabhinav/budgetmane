import 'package:budgetmane/domain/errors/model/invalid_period_start_day_error.dart';
import 'package:budgetmane/domain/time/model/range_kind.dart';
import 'package:budgetmane/domain/time/model/time_range.dart';
import 'package:budgetmane/domain/time/rules/local_time.dart';
import 'package:budgetmane/domain/time/rules/ranges.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fixed_clock.dart';

void main() {
  final istClock = FixedClock(0, offsetAt: fixedZone(ist));

  int istMs(int y, int m, int d, [int h = 0]) => localMs(ist, y, m, d, h);

  group('week', () {
    test('starts Monday 00:00 local and lasts seven days', () {
      // Saturday 17 October 2026 falls in the week of Monday 12 October.
      expect(
        rangeFor(
          RangeKind.week,
          istMs(2026, 10, 17, 12),
          periodStartDay: 1,
          clock: istClock,
        ),
        TimeRange(istMs(2026, 10, 12), istMs(2026, 10, 19)),
      );
    });

    test('uses the local date, not the UTC date', () {
      // Monday 19 October 02:00 IST is still Sunday in UTC.
      final instant = istMs(2026, 10, 19, 2);
      expect(
        DateTime.fromMillisecondsSinceEpoch(instant, isUtc: true).weekday,
        DateTime.sunday,
      );
      expect(
        rangeFor(
          RangeKind.week,
          instant,
          periodStartDay: 1,
          clock: istClock,
        ).startUtcMs,
        istMs(2026, 10, 19),
      );
    });

    test('a Monday at midnight starts its own week', () {
      final monday = istMs(2026, 10, 19);
      expect(
        rangeFor(RangeKind.week, monday, periodStartDay: 1, clock: istClock),
        TimeRange(monday, istMs(2026, 10, 26)),
      );
      expect(
        rangeFor(
          RangeKind.week,
          monday - 1,
          periodStartDay: 1,
          clock: istClock,
        ).endUtcMs,
        monday,
      );
    });

    test('a week that contains a DST change is not seven 24-hour days', () {
      // Clocks fall back from 03:00 (UTC+2) to 02:00 (UTC+1) on Sunday
      // 25 October 2026.
      final clock = FixedClock(
        0,
        offsetAt: steppedZone(
          transition: DateTime.utc(2026, 10, 25, 1),
          before: const Duration(hours: 2),
          after: const Duration(hours: 1),
        ),
      );
      final week = rangeFor(
        RangeKind.week,
        DateTime.utc(2026, 10, 21, 12).millisecondsSinceEpoch,
        periodStartDay: 1,
        clock: clock,
      );
      expect(
        week,
        TimeRange(
          DateTime.utc(2026, 10, 18, 22).millisecondsSinceEpoch,
          DateTime.utc(2026, 10, 25, 23).millisecondsSinceEpoch,
        ),
      );
      expect(
        week.endUtcMs - week.startUtcMs,
        const Duration(days: 7, hours: 1).inMilliseconds,
      );
    });

    test(
      'a Monday with no local midnight starts at its first valid instant',
      () {
        // Clocks jump from 00:00 (UTC+1) to 01:00 (UTC+2) on Monday 19 October.
        final transition = DateTime.utc(2026, 10, 18, 23);
        final clock = FixedClock(
          0,
          offsetAt: steppedZone(
            transition: transition,
            before: const Duration(hours: 1),
            after: const Duration(hours: 2),
          ),
        );
        final week = rangeFor(
          RangeKind.week,
          DateTime.utc(2026, 10, 21, 12).millisecondsSinceEpoch,
          periodStartDay: 1,
          clock: clock,
        );
        expect(week.startUtcMs, transition.millisecondsSinceEpoch);
        final local = localWallClock(week.startUtcMs, clock);
        expect([local.weekday, local.hour], [DateTime.monday, 1]);
        expect(
          week.endUtcMs,
          DateTime.utc(2026, 10, 25, 22).millisecondsSinceEpoch,
        );
      },
    );
  });

  group('week across months', () {
    test('a week can start in the previous month', () {
      // Thursday 1 October 2026 is in the week of Monday 28 September.
      expect(
        rangeFor(
          RangeKind.week,
          istMs(2026, 10, 1, 9),
          periodStartDay: 1,
          clock: istClock,
        ),
        TimeRange(istMs(2026, 9, 28), istMs(2026, 10, 5)),
      );
    });

    test('a week can run into the next year', () {
      // Wednesday 30 December 2026 is in the week of Monday 28 December.
      expect(
        rangeFor(
          RangeKind.week,
          istMs(2026, 12, 30, 9),
          periodStartDay: 1,
          clock: istClock,
        ),
        TimeRange(istMs(2026, 12, 28), istMs(2027, 1, 4)),
      );
    });

    test('rejects a start day outside 1-31 for every kind', () {
      for (final kind in RangeKind.values) {
        expect(
          () => rangeFor(
            kind,
            istMs(2026, 10, 17),
            periodStartDay: 0,
            clock: istClock,
          ),
          throwsA(isA<InvalidPeriodStartDayError>()),
          reason: kind.name,
        );
      }
    });
  });

  group('period', () {
    test('delegates to the calendar boundaries', () {
      expect(
        rangeFor(
          RangeKind.period,
          istMs(2026, 10, 17),
          periodStartDay: 15,
          clock: istClock,
        ),
        TimeRange(istMs(2026, 10, 15), istMs(2026, 11, 15)),
      );
    });

    test('rejects a start day outside 1-31', () {
      expect(
        () => rangeFor(
          RangeKind.period,
          istMs(2026, 10, 17),
          periodStartDay: 32,
          clock: istClock,
        ),
        throwsA(isA<InvalidPeriodStartDayError>()),
      );
    });
  });

  group('year', () {
    test('is the local calendar year, including a leap day', () {
      final year = rangeFor(
        RangeKind.year,
        istMs(2028, 2, 29, 12),
        periodStartDay: 1,
        clock: istClock,
      );
      expect(year, TimeRange(istMs(2028, 1, 1), istMs(2029, 1, 1)));
      expect(
        year.endUtcMs - year.startUtcMs,
        const Duration(days: 366).inMilliseconds,
      );
    });

    test('uses the local date at the year end', () {
      // 1 January 2027 01:00 IST is still 2026 in UTC.
      expect(
        rangeFor(
          RangeKind.year,
          istMs(2027, 1, 1, 1),
          periodStartDay: 1,
          clock: istClock,
        ),
        TimeRange(istMs(2027, 1, 1), istMs(2028, 1, 1)),
      );
    });
  });
}
