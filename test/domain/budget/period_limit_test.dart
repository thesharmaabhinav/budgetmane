import 'package:budgetmane/domain/budget/model/budget.dart';
import 'package:budgetmane/domain/budget/model/budget_limit.dart';
import 'package:budgetmane/domain/budget/model/budget_reset.dart';
import 'package:budgetmane/domain/budget/rules/budget_period.dart';
import 'package:budgetmane/domain/budget/rules/period_limit.dart';
import 'package:budgetmane/domain/money/model/money.dart';
import 'package:budgetmane/domain/time/model/time_range.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fixed_clock.dart';

void main() {
  final clock = FixedClock(
    localMs(ist, 2026, 4, 15, 12),
    offsetAt: fixedZone(ist),
  );

  int istMs(int y, int m, int d) => localMs(ist, y, m, d);

  final food = Budget(
    id: 'b',
    categoryId: 'food',
    currency: 'INR',
    carryPenalty: false,
    startedAt: istMs(2026, 3, 10),
  );

  BudgetLimit version(int amount, int from, {String budgetId = 'b'}) =>
      BudgetLimit(
        budgetId: budgetId,
        limit: Money(amount, 'INR'),
        effectiveFrom: from,
        budgetCurrency: 'INR',
      );

  final march = TimeRange(istMs(2026, 3, 10), istMs(2026, 4, 1));
  final april = TimeRange(istMs(2026, 4, 1), istMs(2026, 5, 1));

  test('a limit change mid-period applies to that period only', () {
    final limits = [
      version(8000, istMs(2026, 3, 10)),
      version(5000, istMs(2026, 4, 12)),
    ];
    expect(periodLimit(food, limits, april), Money(5000, 'INR'));
    expect(periodLimit(food, limits, march), Money(8000, 'INR'));
  });

  test('the period comes from budgetPeriodAt', () {
    final limits = [
      version(8000, istMs(2026, 3, 10)),
      version(5000, istMs(2026, 4, 12)),
    ];
    final period = budgetPeriodAt(
      food,
      const <BudgetReset>[],
      istMs(2026, 3, 20),
      periodStartDay: 1,
      clock: clock,
    )!;
    expect(periodLimit(food, limits, period), Money(8000, 'INR'));
  });

  test('a version effective exactly at period.end does not apply', () {
    final limits = [
      version(8000, istMs(2026, 3, 10)),
      version(5000, april.startUtcMs),
    ];
    expect(periodLimit(food, limits, march), Money(8000, 'INR'));
  });

  test('versions at the same effectiveFrom resolve to the later input', () {
    final at = istMs(2026, 4, 12);
    expect(
      periodLimit(food, [version(5000, at), version(6000, at)], april),
      Money(6000, 'INR'),
    );
    expect(
      periodLimit(food, [version(6000, at), version(5000, at)], april),
      Money(5000, 'INR'),
    );
  });

  test('the greatest effectiveFrom wins regardless of input order', () {
    final limits = [
      version(5000, istMs(2026, 4, 12)),
      version(8000, istMs(2026, 3, 10)),
    ];
    expect(periodLimit(food, limits, april), Money(5000, 'INR'));
  });

  test('versions of other budgets are ignored', () {
    final limits = [
      version(8000, istMs(2026, 3, 10)),
      version(1000, istMs(2026, 4, 12), budgetId: 'other'),
    ];
    expect(periodLimit(food, limits, april), Money(8000, 'INR'));
  });

  test('null when no version applies before period.end', () {
    expect(periodLimit(food, const [], april), isNull);
    expect(
      periodLimit(food, [version(8000, istMs(2026, 5, 1))], april),
      isNull,
    );
    expect(
      periodLimit(food, [
        version(8000, istMs(2026, 3, 10), budgetId: 'other'),
      ], april),
      isNull,
    );
  });
}
