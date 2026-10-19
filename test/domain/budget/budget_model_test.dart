import 'package:budgetmane/domain/budget/model/budget.dart';
import 'package:budgetmane/domain/budget/model/budget_limit.dart';
import 'package:budgetmane/domain/budget/model/budget_reset.dart';
import 'package:budgetmane/domain/errors/model/currency_mismatch_error.dart';
import 'package:budgetmane/domain/errors/model/invalid_amount_error.dart';
import 'package:budgetmane/domain/errors/model/invalid_currency_error.dart';
import 'package:budgetmane/domain/money/model/money.dart';
import 'package:flutter_test/flutter_test.dart';

Budget budget({String currency = 'INR', int? endedAt}) => Budget(
  id: 'b',
  categoryId: 'c',
  currency: currency,
  carryPenalty: false,
  startedAt: 100,
  endedAt: endedAt,
);

BudgetLimit limit(Money money, {String budgetCurrency = 'INR'}) => BudgetLimit(
  budgetId: 'b',
  limit: money,
  effectiveFrom: 100,
  budgetCurrency: budgetCurrency,
);

void main() {
  group('Budget', () {
    test('a non-ISO currency throws InvalidCurrencyError', () {
      expect(
        () => budget(currency: 'inr'),
        throwsA(
          isA<InvalidCurrencyError>().having((e) => e.code, 'code', 'inr'),
        ),
      );
      expect(
        () => budget(currency: 'XXX'),
        throwsA(isA<InvalidCurrencyError>()),
      );
    });

    test('isActive is true until endedAt is set', () {
      expect(budget().isActive, isTrue);
      expect(budget(endedAt: 200).isActive, isFalse);
    });

    test('has value equality', () {
      expect(budget(), budget());
      expect(budget().hashCode, budget().hashCode);
      expect(budget(), isNot(budget(endedAt: 200)));
      expect(budget(), isNot(budget(currency: 'USD')));
    });
  });

  group('BudgetLimit', () {
    test('a limit in another currency throws CurrencyMismatchError', () {
      expect(
        () => limit(Money(100, 'USD')),
        throwsA(
          isA<CurrencyMismatchError>()
              .having((e) => e.left, 'left', 'INR')
              .having((e) => e.right, 'right', 'USD'),
        ),
      );
    });

    test('a zero or negative limit throws InvalidAmountError', () {
      expect(
        () => limit(Money(0, 'INR')),
        throwsA(isA<InvalidAmountError>().having((e) => e.input, 'input', '0')),
      );
      expect(
        () => limit(Money(-5, 'INR')),
        throwsA(
          isA<InvalidAmountError>().having((e) => e.input, 'input', '-5'),
        ),
      );
    });

    test('a positive limit in the budget currency is accepted', () {
      final l = limit(Money(800000, 'INR'));
      expect(l.limit, Money(800000, 'INR'));
      expect(l.effectiveFrom, 100);
      expect(l.budgetId, 'b');
    });

    test('has value equality', () {
      expect(limit(Money(1, 'INR')), limit(Money(1, 'INR')));
      expect(limit(Money(1, 'INR')).hashCode, limit(Money(1, 'INR')).hashCode);
      expect(limit(Money(1, 'INR')), isNot(limit(Money(2, 'INR'))));
    });
  });

  group('BudgetReset', () {
    test('has value equality', () {
      const a = BudgetReset(budgetId: 'b', at: 1);
      expect(a, const BudgetReset(budgetId: 'b', at: 1));
      expect(a.hashCode, const BudgetReset(budgetId: 'b', at: 1).hashCode);
      expect(a, isNot(const BudgetReset(budgetId: 'b', at: 2)));
      expect(a, isNot(const BudgetReset(budgetId: 'x', at: 1)));
    });
  });
}
