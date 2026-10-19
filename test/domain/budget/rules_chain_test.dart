import 'package:budgetmane/domain/budget/model/budget.dart';
import 'package:budgetmane/domain/budget/model/budget_limit.dart';
import 'package:budgetmane/domain/budget/model/budget_reset.dart';
import 'package:budgetmane/domain/budget/rules/budget_period.dart';
import 'package:budgetmane/domain/budget/rules/hp.dart';
import 'package:budgetmane/domain/budget/rules/hp_ratio.dart';
import 'package:budgetmane/domain/budget/rules/net_spend.dart';
import 'package:budgetmane/domain/budget/rules/period_limit.dart';
import 'package:budgetmane/domain/ledger/model/transaction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_direction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_origin.dart';
import 'package:budgetmane/domain/ledger/model/transaction_status.dart';
import 'package:budgetmane/domain/money/model/money.dart';
import 'package:budgetmane/domain/time/model/time_range.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fixed_clock.dart';

void main() {
  int istMs(int y, int m, int d) => localMs(ist, y, m, d);

  final clock = FixedClock(istMs(2026, 4, 20), offsetAt: fixedZone(ist));
  final food = Budget(
    id: 'b',
    categoryId: 'food',
    currency: 'INR',
    carryPenalty: false,
    startedAt: istMs(2026, 3, 10),
  );
  final limits = [
    BudgetLimit(
      budgetId: 'b',
      limit: Money(8000, 'INR'),
      effectiveFrom: istMs(2026, 3, 10),
      budgetCurrency: 'INR',
    ),
    BudgetLimit(
      budgetId: 'b',
      limit: Money(5000, 'INR'),
      effectiveFrom: istMs(2026, 4, 12),
      budgetCurrency: 'INR',
    ),
  ];
  final resets = [BudgetReset(budgetId: 'b', at: istMs(2026, 4, 12))];

  Transaction debit(String id, int amount, int at) => Transaction(
    id: id,
    direction: TransactionDirection.debit,
    amount: Money(amount, 'INR'),
    merchant: 'Shop',
    categoryId: 'food',
    occurredAt: at,
    createdAt: at,
    origin: TransactionOrigin.manual,
    status: TransactionStatus.manual,
  );

  final ledger = [
    debit('a', 3000, istMs(2026, 4, 5)),
    debit('b', 6000, istMs(2026, 4, 15)),
  ];

  test('a limit change and reset at the same instant split April', () {
    final before = budgetPeriodAt(
      food,
      resets,
      istMs(2026, 4, 5),
      periodStartDay: 1,
      clock: clock,
    )!;
    final after = budgetPeriodAt(
      food,
      resets,
      istMs(2026, 4, 15),
      periodStartDay: 1,
      clock: clock,
    )!;
    expect(before, TimeRange(istMs(2026, 4, 1), istMs(2026, 4, 12)));
    expect(after, TimeRange(istMs(2026, 4, 12), istMs(2026, 5, 1)));

    final beforeLimit = periodLimit(food, limits, before)!;
    final beforeSpend = netSpend(food, before, ledger);
    final beforeHp = hp(beforeLimit, beforeSpend);
    expect(beforeLimit, Money(8000, 'INR'));
    expect(beforeSpend, Money(3000, 'INR'));
    expect(beforeHp, Money(5000, 'INR'));
    expect(hpRatio(beforeHp, beforeLimit), 0.625);

    final afterLimit = periodLimit(food, limits, after)!;
    final afterSpend = netSpend(food, after, ledger);
    final afterHp = hp(afterLimit, afterSpend);
    expect(afterLimit, Money(5000, 'INR'));
    expect(afterSpend, Money(6000, 'INR'));
    expect(afterHp, Money(-1000, 'INR'));
    expect(hpRatio(afterHp, afterLimit), -0.2);
  });
}
