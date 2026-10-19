import 'package:budgetmane/domain/budget/rules/hp.dart';
import 'package:budgetmane/domain/budget/rules/hp_ratio.dart';
import 'package:budgetmane/domain/errors/model/currency_mismatch_error.dart';
import 'package:budgetmane/domain/money/model/money.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Money inr(int amount) => Money(amount, 'INR');

  group('hp', () {
    test('is max HP minus net spend', () {
      expect(hp(inr(8000), inr(4800)), inr(3200));
      expect(hp(inr(8000), inr(0)), inr(8000));
    });

    test('goes negative in debt', () {
      expect(hp(inr(5000), inr(6200)), inr(-1200));
    });

    test('throws CurrencyMismatchError across currencies', () {
      expect(
        () => hp(inr(5000), Money(100, 'USD')),
        throwsA(isA<CurrencyMismatchError>()),
      );
    });
  });

  group('hpRatio', () {
    test('is hp over max HP', () {
      expect(hpRatio(inr(3200), inr(8000)), 0.4);
      expect(hpRatio(inr(8000), inr(8000)), 1.0);
      expect(hpRatio(inr(0), inr(8000)), 0.0);
      expect(hpRatio(inr(-4000), inr(8000)), -0.5);
    });

    test('is clamped to -1', () {
      expect(hpRatio(inr(-12000), inr(8000)), -1.0);
    });

    test('with max HP 0 is -1 in debt, else 0', () {
      expect(hpRatio(inr(-1), inr(0)), -1.0);
      expect(hpRatio(inr(0), inr(0)), 0.0);
    });

    test('throws CurrencyMismatchError across currencies', () {
      expect(
        () => hpRatio(inr(3200), Money(8000, 'USD')),
        throwsA(
          isA<CurrencyMismatchError>()
              .having((e) => e.left, 'left', 'INR')
              .having((e) => e.right, 'right', 'USD'),
        ),
      );
    });
  });
}
