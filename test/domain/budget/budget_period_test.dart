import 'package:budgetmane/domain/budget/model/budget.dart';
import 'package:budgetmane/domain/budget/model/budget_reset.dart';
import 'package:budgetmane/domain/budget/rules/budget_period.dart';
import 'package:budgetmane/domain/errors/model/invalid_period_start_day_error.dart';
import 'package:budgetmane/domain/time/model/time_range.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fixed_clock.dart';

void main() {
  final clock = FixedClock(
    localMs(ist, 2026, 4, 15, 12),
    offsetAt: fixedZone(ist),
  );

  int istMs(int y, int m, int d, [int h = 0]) => localMs(ist, y, m, d, h);

  Budget food({int? endedAt, int? startedAt}) => Budget(
    id: 'b',
    categoryId: 'food',
    currency: 'INR',
    carryPenalty: false,
    startedAt: startedAt ?? istMs(2026, 3, 10),
    endedAt: endedAt,
  );

  TimeRange? periodAt(
    int t, {
    Budget? budget,
    List<BudgetReset> resets = const [],
    int periodStartDay = 1,
  }) => budgetPeriodAt(
    budget ?? food(),
    resets,
    t,
    periodStartDay: periodStartDay,
    clock: clock,
  );

  test('the first period is partial, from startedAt', () {
    expect(
      periodAt(istMs(2026, 3, 20)),
      TimeRange(istMs(2026, 3, 10), istMs(2026, 4, 1)),
    );
  });

  test('a later period follows the calendar', () {
    expect(
      periodAt(istMs(2026, 4, 15)),
      TimeRange(istMs(2026, 4, 1), istMs(2026, 5, 1)),
    );
  });

  test('a reset mid-period splits it', () {
    final resets = [BudgetReset(budgetId: 'b', at: istMs(2026, 4, 12))];
    expect(
      periodAt(istMs(2026, 4, 15), resets: resets),
      TimeRange(istMs(2026, 4, 12), istMs(2026, 5, 1)),
    );
    expect(
      periodAt(istMs(2026, 4, 5), resets: resets),
      TimeRange(istMs(2026, 4, 1), istMs(2026, 4, 12)),
    );
  });

  test('an instant exactly at a reset starts the new period', () {
    final at = istMs(2026, 4, 12);
    expect(
      periodAt(
        at,
        resets: [BudgetReset(budgetId: 'b', at: at)],
      ),
      TimeRange(at, istMs(2026, 5, 1)),
    );
  });

  test('the latest earlier and earliest later resets bound the period', () {
    // Given out of order on purpose: the rule must not depend on it.
    final resets = [
      BudgetReset(budgetId: 'b', at: istMs(2026, 4, 25)),
      BudgetReset(budgetId: 'b', at: istMs(2026, 4, 8)),
      BudgetReset(budgetId: 'b', at: istMs(2026, 4, 20)),
      BudgetReset(budgetId: 'b', at: istMs(2026, 4, 12)),
    ];
    expect(
      periodAt(istMs(2026, 4, 15), resets: resets),
      TimeRange(istMs(2026, 4, 12), istMs(2026, 4, 20)),
    );
  });

  test('a reset in an earlier period does not move this one', () {
    expect(
      periodAt(
        istMs(2026, 4, 15),
        resets: [BudgetReset(budgetId: 'b', at: istMs(2026, 3, 20))],
      ),
      TimeRange(istMs(2026, 4, 1), istMs(2026, 5, 1)),
    );
  });

  test('a reset of another budget is ignored', () {
    final resets = [BudgetReset(budgetId: 'other', at: istMs(2026, 4, 12))];
    expect(
      periodAt(istMs(2026, 4, 15), resets: resets),
      TimeRange(istMs(2026, 4, 1), istMs(2026, 5, 1)),
    );
    expect(
      periodAt(istMs(2026, 4, 5), resets: resets),
      TimeRange(istMs(2026, 4, 1), istMs(2026, 5, 1)),
    );
  });

  test('an ended budget stops at endedAt and has no period after it', () {
    final ended = food(endedAt: istMs(2026, 4, 20));
    expect(
      periodAt(istMs(2026, 4, 15), budget: ended),
      TimeRange(istMs(2026, 4, 1), istMs(2026, 4, 20)),
    );
    expect(periodAt(istMs(2026, 4, 20), budget: ended), isNull);
    expect(periodAt(istMs(2026, 5, 15), budget: ended), isNull);
    expect(periodAt(istMs(2026, 3, 1), budget: ended), isNull);
  });

  test('there is no period before startedAt', () {
    expect(periodAt(istMs(2026, 3, 1)), isNull);
    expect(periodAt(istMs(2026, 3, 10) - 1), isNull);
    expect(
      periodAt(istMs(2026, 3, 10)),
      TimeRange(istMs(2026, 3, 10), istMs(2026, 4, 1)),
    );
  });

  test('an invalid period start day throws even before startedAt', () {
    expect(
      () => periodAt(istMs(2026, 3, 1), periodStartDay: 0),
      throwsA(isA<InvalidPeriodStartDayError>().having((e) => e.day, 'day', 0)),
    );
  });

  test('a period start day of 31 clamps in February', () {
    final budget = food(startedAt: istMs(2026, 1, 1));
    expect(
      periodAt(istMs(2026, 2, 10), budget: budget, periodStartDay: 31),
      TimeRange(istMs(2026, 1, 31), istMs(2026, 2, 28)),
    );
    expect(
      periodAt(istMs(2026, 3, 1), budget: budget, periodStartDay: 31),
      TimeRange(istMs(2026, 2, 28), istMs(2026, 3, 31)),
    );
  });
}
