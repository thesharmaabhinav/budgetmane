import 'package:budgetmane/domain/budget/model/budget.dart';
import 'package:budgetmane/domain/budget/rules/net_spend.dart';
import 'package:budgetmane/domain/errors/model/money_overflow_error.dart';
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

  final food = Budget(
    id: 'b',
    categoryId: 'food',
    currency: 'INR',
    carryPenalty: false,
    startedAt: istMs(2026, 3, 10),
  );
  final april = TimeRange(istMs(2026, 4, 1), istMs(2026, 5, 1));
  final inApril = istMs(2026, 4, 15);
  var n = 0;

  Transaction tx(
    Money amount, {
    TransactionDirection direction = TransactionDirection.debit,
    TransactionStatus status = TransactionStatus.manual,
    String categoryId = 'food',
    int? at,
    Money? converted,
  }) => Transaction(
    id: '${n++}',
    direction: direction,
    amount: amount,
    converted: converted,
    merchant: 'Shop',
    categoryId: categoryId,
    occurredAt: at ?? inApril,
    createdAt: inApril,
    origin: status == TransactionStatus.manual
        ? TransactionOrigin.manual
        : TransactionOrigin.sms,
    status: status,
  );

  const credit = TransactionDirection.credit;

  group('countedAmount and needsRate', () {
    test('an amount in the budget currency counts as is', () {
      final t = tx(Money(3000, 'INR'), converted: Money(36, 'USD'));
      expect(countedAmount(t, food), Money(3000, 'INR'));
      expect(needsRate(t, food), isFalse);
    });

    test('USD with an INR converted amount contributes the INR', () {
      final t = tx(Money(1000, 'USD'), converted: Money(83000, 'INR'));
      expect(countedAmount(t, food), Money(83000, 'INR'));
      expect(needsRate(t, food), isFalse);
    });

    test('USD without a converted amount contributes nothing', () {
      final t = tx(Money(1000, 'USD'));
      expect(countedAmount(t, food), isNull);
      expect(needsRate(t, food), isTrue);
    });

    test('a converted amount in a third currency contributes nothing', () {
      final t = tx(Money(1000, 'USD'), converted: Money(900, 'EUR'));
      expect(countedAmount(t, food), isNull);
      expect(needsRate(t, food), isTrue);
    });

    test('looks only at currency, not status, category or time', () {
      final t = tx(
        Money(1000, 'USD'),
        status: TransactionStatus.ignored,
        categoryId: 'travel',
        at: istMs(2020, 1, 1),
      );
      expect(needsRate(t, food), isTrue);
    });
  });

  group('netSpend', () {
    test('debits add and credits subtract', () {
      expect(
        netSpend(food, april, [
          tx(Money(3000, 'INR')),
          tx(Money(2000, 'INR')),
          tx(Money(1000, 'INR'), direction: credit),
        ]),
        Money(4000, 'INR'),
      );
    });

    test('is floored at 0 when credits exceed debits', () {
      expect(
        netSpend(food, april, [
          tx(Money(1000, 'INR')),
          tx(Money(5000, 'INR'), direction: credit),
        ]),
        Money(0, 'INR'),
      );
    });

    test('a credit before the debits it offsets is not floored alone', () {
      expect(
        netSpend(food, april, [
          tx(Money(1000, 'INR'), direction: credit),
          tx(Money(3000, 'INR')),
        ]),
        Money(2000, 'INR'),
      );
    });

    test('uses the converted amount when it is in the budget currency', () {
      expect(
        netSpend(food, april, [
          tx(Money(1000, 'USD'), converted: Money(83000, 'INR')),
          tx(Money(1000, 'USD')),
          tx(Money(500, 'INR')),
        ]),
        Money(83500, 'INR'),
      );
    });

    test('review and ignored rows contribute nothing', () {
      expect(
        netSpend(food, april, [
          tx(Money(100, 'INR'), status: TransactionStatus.review),
          tx(Money(200, 'INR'), status: TransactionStatus.ignored),
          tx(Money(400, 'INR'), status: TransactionStatus.auto),
        ]),
        Money(400, 'INR'),
      );
    });

    test('rows outside the period or category contribute nothing', () {
      expect(
        netSpend(food, april, [
          tx(Money(100, 'INR'), at: april.endUtcMs),
          tx(Money(200, 'INR'), at: april.startUtcMs - 1),
          tx(Money(400, 'INR'), categoryId: 'travel'),
          tx(Money(800, 'INR'), at: april.startUtcMs),
          tx(Money(1600, 'INR'), at: april.endUtcMs - 1),
        ]),
        Money(2400, 'INR'),
      );
    });

    test('an empty ledger gives 0 in the budget currency', () {
      expect(netSpend(food, april, const []), Money(0, 'INR'));
    });

    test('a sum past 64 bits throws MoneyOverflowError', () {
      const max = 0x7FFFFFFFFFFFFFFF;
      expect(
        () =>
            netSpend(food, april, [tx(Money(max, 'INR')), tx(Money(1, 'INR'))]),
        throwsA(isA<MoneyOverflowError>()),
      );
    });
  });
}
