import 'package:budgetmane/domain/errors/model/invalid_currency_error.dart';
import 'package:budgetmane/domain/errors/model/invalid_rate_error.dart';
import 'package:budgetmane/domain/errors/model/money_overflow_error.dart';
import 'package:budgetmane/domain/money/model/money.dart';
import 'package:budgetmane/domain/money/rules/convert.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('convert', () {
    test('JPY to INR adds two decimal places', () {
      // ¥1000 at 0.5523 = ₹552.30.
      expect(convert(Money(1000, 'JPY'), '0.5523', 'INR'), Money(55230, 'INR'));
    });

    test('KWD to INR drops a decimal place and rounds to nearest', () {
      // 1.250 KWD at 272.15 = ₹340.1875, which rounds to ₹340.19.
      expect(convert(Money(1250, 'KWD'), '272.15', 'INR'), Money(34019, 'INR'));
    });

    test('USD to INR rounds a half-way result to even', () {
      // $1.00 at 83.125 = 8312.5 paise, then at 83.135 = 8313.5 paise.
      expect(convert(Money(100, 'USD'), '83.125', 'INR'), Money(8312, 'INR'));
      expect(convert(Money(100, 'USD'), '83.135', 'INR'), Money(8314, 'INR'));
    });

    test('rounds half-even symmetrically for negative amounts', () {
      expect(convert(Money(-100, 'USD'), '83.125', 'INR'), Money(-8312, 'INR'));
      expect(convert(Money(-100, 'USD'), '83.135', 'INR'), Money(-8314, 'INR'));
    });

    test('INR to JPY rounds to whole yen', () {
      // ₹100.50 at 1.81 = ¥181.905, which rounds to ¥182.
      expect(convert(Money(10050, 'INR'), '1.81', 'JPY'), Money(182, 'JPY'));
    });

    test('accepts integer rates and same-currency conversion', () {
      expect(convert(Money(250, 'USD'), '83', 'INR'), Money(20750, 'INR'));
      expect(convert(Money(450, 'INR'), '1', 'INR'), Money(450, 'INR'));
    });

    test('rejects a malformed rate or one not above 0', () {
      const rates = [
        '0',
        '0.000',
        '-1',
        'abc',
        '1,5',
        ' 2',
        '2 ',
        '',
        '.5',
        '1.',
        '1e3',
        '+1',
        '١', // ARABIC-INDIC DIGIT ONE
      ];
      for (final rate in rates) {
        expect(
          () => convert(Money(100, 'USD'), rate, 'INR'),
          throwsA(isA<InvalidRateError>().having((e) => e.rate, 'rate', rate)),
          reason: rate,
        );
      }
    });

    test('rejects an unknown target currency', () {
      expect(
        () => convert(Money(100, 'USD'), '83', 'XYZ'),
        throwsA(isA<InvalidCurrencyError>()),
      );
    });

    test('throws when the result does not fit in 64 bits', () {
      expect(
        () => convert(Money(0x7FFFFFFFFFFFFFFF, 'JPY'), '1', 'INR'),
        throwsA(isA<MoneyOverflowError>()),
      );
      expect(
        () => convert(Money(-0x7FFFFFFFFFFFFFFF - 1, 'JPY'), '1', 'INR'),
        throwsA(isA<MoneyOverflowError>()),
      );
      // Results right at the limits still fit.
      expect(
        convert(Money(0x7FFFFFFFFFFFFFFF, 'INR'), '1', 'INR'),
        Money(0x7FFFFFFFFFFFFFFF, 'INR'),
      );
      expect(
        convert(Money(-0x7FFFFFFFFFFFFFFF - 1, 'INR'), '1', 'INR'),
        Money(-0x7FFFFFFFFFFFFFFF - 1, 'INR'),
      );
    });
  });
}
