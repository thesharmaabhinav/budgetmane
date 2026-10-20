import 'package:budgetmane/domain/budget/model/hp_band.dart';
import 'package:budgetmane/domain/budget/rules/display.dart';
import 'package:budgetmane/domain/time/model/time_range.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fixed_clock.dart';

int istMs(int y, int m, int d, [int h = 0, int min = 0]) =>
    localMs(ist, y, m, d, h, min);

void main() {
  group('hpBandOf', () {
    test('is healthy at and above 0.4', () {
      expect(hpBandOf(1), HpBand.healthy);
      expect(hpBandOf(0.4), HpBand.healthy);
      expect(hpBandOf(0.625), HpBand.healthy);
    });

    test('is low from 0 up to 0.4', () {
      expect(hpBandOf(0.3999), HpBand.low);
      expect(hpBandOf(0.0001), HpBand.low);
      expect(hpBandOf(0), HpBand.low);
    });

    test('is debt below 0', () {
      expect(hpBandOf(-0.0001), HpBand.debt);
      expect(hpBandOf(-0.24), HpBand.debt);
      expect(hpBandOf(-1), HpBand.debt);
    });
  });

  group('healthPercent', () {
    test('floors the clamped ratio to a whole percent', () {
      expect(healthPercent(-0.15), 0);
      expect(healthPercent(-1), 0);
      expect(healthPercent(0), 0);
      expect(healthPercent(0.396), 39);
      expect(healthPercent(0.29), 29);
      expect(healthPercent(0.25), 25);
      expect(healthPercent(0.4), 40);
      expect(healthPercent(0.7), 70);
      expect(healthPercent(1.0), 100);
    });
  });

  group('daysLeftInPeriod', () {
    final clock = FixedClock(0, offsetAt: fixedZone(ist));
    // October in IST: [Oct 1 00:00, Nov 1 00:00).
    final october = TimeRange(istMs(2026, 10, 1), istMs(2026, 11, 1));

    test('counts today through the last local date', () {
      expect(daysLeftInPeriod(october, istMs(2026, 10, 20, 9), clock), 12);
      expect(daysLeftInPeriod(october, istMs(2026, 10, 1), clock), 31);
    });

    test('is 1 all through the last local date', () {
      expect(daysLeftInPeriod(october, istMs(2026, 10, 31), clock), 1);
      expect(daysLeftInPeriod(october, istMs(2026, 10, 31, 23, 59), clock), 1);
    });

    test('uses local dates, not UTC ones', () {
      // 2026-10-30 23:00 UTC is already Oct 31 in IST.
      final utc = DateTime.utc(2026, 10, 30, 23).millisecondsSinceEpoch;
      expect(daysLeftInPeriod(october, utc, clock), 1);
    });

    test('a period ending mid-day keeps that date as its last', () {
      // Ended at Oct 20 15:00 local: Oct 20 is the last date.
      final ended = TimeRange(istMs(2026, 10, 1), istMs(2026, 10, 20, 15));
      expect(daysLeftInPeriod(ended, istMs(2026, 10, 18, 9), clock), 3);
    });

    test('spans a DST change by local dates', () {
      final transition = DateTime.utc(2026, 3, 29, 1);
      final cet = FixedClock(
        0,
        offsetAt: steppedZone(
          transition: transition,
          before: const Duration(hours: 1),
          after: const Duration(hours: 2),
        ),
      );
      final march = TimeRange(
        localMs(const Duration(hours: 1), 2026, 3, 1),
        localMs(const Duration(hours: 2), 2026, 4, 1),
      );
      final now = localMs(const Duration(hours: 1), 2026, 3, 28, 12);
      expect(daysLeftInPeriod(march, now, cet), 4);
    });

    test('is 0 at or after the end', () {
      expect(daysLeftInPeriod(october, istMs(2026, 11, 1), clock), 0);
      expect(daysLeftInPeriod(october, istMs(2026, 11, 5), clock), 0);
    });
  });
}
