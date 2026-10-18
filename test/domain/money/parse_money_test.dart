import 'package:budgetmane/domain/errors/model/invalid_amount_error.dart';
import 'package:budgetmane/domain/errors/model/invalid_currency_error.dart';
import 'package:budgetmane/domain/errors/model/too_many_decimals_error.dart';
import 'package:budgetmane/domain/money/model/money.dart';
import 'package:budgetmane/domain/money/rules/parse_money.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('whole and fractional amounts parse exactly', () {
    expect(parseMoney('450', 'INR'), Money(45000, 'INR'));
    expect(parseMoney('831.50', 'INR'), Money(83150, 'INR'));
    expect(parseMoney('831.5', 'INR'), Money(83150, 'INR'));
    expect(parseMoney('0.01', 'INR'), Money(1, 'INR'));
    expect(parseMoney('12', 'JPY'), Money(12, 'JPY'));
    expect(parseMoney('1.234', 'KWD'), Money(1234, 'KWD'));
  });

  test('surrounding whitespace is trimmed', () {
    expect(parseMoney('  10 ', 'USD'), Money(1000, 'USD'));
  });

  test('values a double would round stay exact', () {
    expect(
      parseMoney('92233720368547758.07', 'INR'),
      Money(9223372036854775807, 'INR'),
    );
    expect(parseMoney('0.29', 'USD').amountMinor, 29);
  });

  test('more fraction digits than the exponent throw TooManyDecimalsError', () {
    expect(
      () => parseMoney('12.5', 'JPY'),
      throwsA(
        isA<TooManyDecimalsError>()
            .having((e) => e.currency, 'currency', 'JPY')
            .having((e) => e.input, 'input', '12.5'),
      ),
    );
    expect(
      () => parseMoney('1.234', 'INR'),
      throwsA(isA<TooManyDecimalsError>()),
    );
  });

  test('zero, negative, malformed and empty throw InvalidAmountError', () {
    for (final text in [
      '0',
      '0.00',
      '-5',
      '1.2.3',
      '',
      '   ',
      'abc',
      '1,000',
      '.5',
      '5.',
      '+5',
      '1e3',
    ]) {
      expect(
        () => parseMoney(text, 'INR'),
        throwsA(isA<InvalidAmountError>()),
        reason: '"$text"',
      );
    }
  });

  test('an amount past 64 bits throws InvalidAmountError', () {
    expect(
      () => parseMoney('92233720368547758.08', 'INR'),
      throwsA(isA<InvalidAmountError>()),
    );
  });

  test('an unknown currency throws InvalidCurrencyError', () {
    expect(() => parseMoney('10', 'XYZ'), throwsA(isA<InvalidCurrencyError>()));
  });
}
