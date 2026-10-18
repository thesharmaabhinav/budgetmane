import 'package:budgetmane/domain/time/rules/occurred_at.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fixed_clock.dart';

void main() {
  group('in IST', () {
    // 2026-10-18 14:35 IST.
    final now = localMs(ist, 2026, 10, 18, 14, 35);
    final clock = FixedClock(now, offsetAt: fixedZone(ist));

    test('today gives now', () {
      expect(occurredAtFor(2026, 10, 18, clock), now);
    });

    test('a later day is clamped to now', () {
      expect(occurredAtFor(2026, 10, 19, clock), now);
      expect(occurredAtFor(2027, 1, 1, clock), now);
    });

    test("an earlier day keeps now's local time of day", () {
      expect(
        occurredAtFor(2026, 10, 17, clock),
        localMs(ist, 2026, 10, 17, 14, 35),
      );
      expect(
        occurredAtFor(2025, 2, 28, clock),
        localMs(ist, 2025, 2, 28, 14, 35),
      );
    });

    test('today is the local day, not the UTC one', () {
      // 2026-10-19 01:00 IST is still 2026-10-18 in UTC.
      final early = localMs(ist, 2026, 10, 19, 1);
      final c = FixedClock(early, offsetAt: fixedZone(ist));
      expect(occurredAtFor(2026, 10, 19, c), early);
      expect(occurredAtFor(2026, 10, 18, c), localMs(ist, 2026, 10, 18, 1));
    });

    test('seconds and milliseconds of now carry over', () {
      final precise = now + 12345;
      final c = FixedClock(precise, offsetAt: fixedZone(ist));
      expect(
        occurredAtFor(2026, 10, 1, c),
        localMs(ist, 2026, 10, 1, 14, 35) + 12345,
      );
    });
  });

  group('across a DST gap', () {
    // Clocks spring forward from -05:00 to -04:00 at 2026-03-08 02:00 local
    // (07:00 UTC), so 02:00 to 02:59 local does not exist that day.
    const before = Duration(hours: -5);
    const after = Duration(hours: -4);
    final zone = steppedZone(
      transition: DateTime.utc(2026, 3, 8, 7),
      before: before,
      after: after,
    );

    test('a time of day inside the gap gives the first instant after it', () {
      final now = localMs(after, 2026, 3, 10, 2, 30);
      final clock = FixedClock(now, offsetAt: zone);
      expect(
        occurredAtFor(2026, 3, 8, clock),
        DateTime.utc(2026, 3, 8, 7).millisecondsSinceEpoch,
      );
    });

    test("a time of day outside the gap uses that day's offset", () {
      final now = localMs(after, 2026, 3, 10, 14);
      final clock = FixedClock(now, offsetAt: zone);
      expect(occurredAtFor(2026, 3, 7, clock), localMs(before, 2026, 3, 7, 14));
      expect(occurredAtFor(2026, 3, 8, clock), localMs(after, 2026, 3, 8, 14));
    });
  });
}
