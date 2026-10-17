import 'package:budgetmane/domain/errors/model/currency_mismatch_error.dart';
import 'package:budgetmane/domain/errors/model/invalid_currency_error.dart';
import 'package:budgetmane/domain/errors/model/money_overflow_error.dart';
import 'package:budgetmane/domain/money/model/iso4217.dart';
import 'package:budgetmane/domain/money/model/money.dart';
import 'package:flutter_test/flutter_test.dart';

const maxInt64 = 0x7FFFFFFFFFFFFFFF;
const minInt64 = -0x7FFFFFFFFFFFFFFF - 1;

void main() {
  group('Iso4217', () {
    test('supplies minor-unit exponents', () {
      expect(Iso4217.minorUnits('INR'), 2);
      expect(Iso4217.minorUnits('USD'), 2);
      expect(Iso4217.minorUnits('JPY'), 0);
      expect(Iso4217.minorUnits('KWD'), 3);
      expect(Iso4217.minorUnits('CLF'), 4);
    });

    test('uses exponents 0, 3 and 4 only for the listed codes', () {
      const expected = {
        0: ['BIF', 'CLP', 'DJF', 'GNF', 'ISK', 'JPY', 'KMF', 'KRW', 'PYG'],
        3: ['BHD', 'IQD', 'JOD', 'KWD', 'LYD', 'OMR', 'TND'],
        4: ['CLF', 'UYW'],
        2: ['AED', 'EUR', 'GBP', 'MGA', 'MRU', 'SGD', 'XCG', 'ZWG'],
      };
      const moreZero = ['RWF', 'UGX', 'UYI', 'VND', 'VUV', 'XAF', 'XOF', 'XPF'];
      for (final MapEntry(key: exponent, value: codes) in expected.entries) {
        for (final code in codes) {
          expect(Iso4217.minorUnits(code), exponent, reason: code);
        }
      }
      for (final code in moreZero) {
        expect(Iso4217.minorUnits(code), 0, reason: code);
      }
    });

    test('leaves out unknown codes and codes with no minor unit', () {
      for (final code in ['XAU', 'XDR', 'XXX', 'XTS', 'XYZ', 'inr', '']) {
        expect(Iso4217.isValid(code), isFalse, reason: code);
        expect(Iso4217.minorUnits(code), isNull, reason: code);
      }
    });
  });

  group('Money', () {
    test('constructs with a valid currency and exposes its exponent', () {
      final money = Money(45000, 'INR');
      expect(money.amountMinor, 45000);
      expect(money.currency, 'INR');
      expect(money.exponent, 2);
      expect(Money(1000, 'JPY').exponent, 0);
      expect(Money(1250, 'KWD').exponent, 3);
    });

    test('rejects a code that is not in the ISO-4217 table', () {
      for (final code in ['inr', 'XYZ', '', 'XAU', ' INR']) {
        expect(
          () => Money(1, code),
          throwsA(
            isA<InvalidCurrencyError>().having((e) => e.code, 'code', code),
          ),
          reason: code,
        );
      }
    });

    test('adds, subtracts and negates exactly', () {
      expect(Money(45000, 'INR') + Money(5050, 'INR'), Money(50050, 'INR'));
      expect(Money(45000, 'INR') - Money(50000, 'INR'), Money(-5000, 'INR'));
      expect(-Money(450, 'INR'), Money(-450, 'INR'));
    });

    test('compares same-currency amounts', () {
      final small = Money(100, 'INR');
      final large = Money(200, 'INR');
      expect(small.compareTo(large), lessThan(0));
      expect(large.compareTo(small), greaterThan(0));
      expect(small.compareTo(Money(100, 'INR')), 0);
      expect(small < large, isTrue);
      expect(small <= Money(100, 'INR'), isTrue);
      expect(large > small, isTrue);
      expect(large >= Money(200, 'INR'), isTrue);
      expect(large < small, isFalse);
    });

    test('has value equality', () {
      expect(Money(100, 'INR'), Money(100, 'INR'));
      expect(Money(100, 'INR').hashCode, Money(100, 'INR').hashCode);
      expect(Money(100, 'INR'), isNot(Money(100, 'USD')));
      expect(Money(100, 'INR'), isNot(Money(101, 'INR')));
      expect(Money(100, 'INR').toString(), 'Money(100, INR)');
    });

    test('throws on mixed currencies', () {
      final inr = Money(100, 'INR');
      final usd = Money(100, 'USD');
      final mismatch = throwsA(
        isA<CurrencyMismatchError>()
            .having((e) => e.left, 'left', 'INR')
            .having((e) => e.right, 'right', 'USD'),
      );
      expect(() => inr + usd, mismatch);
      expect(() => inr - usd, mismatch);
      expect(() => inr.compareTo(usd), mismatch);
      expect(() => inr < usd, mismatch);
      expect(() => inr <= usd, mismatch);
      expect(() => inr > usd, mismatch);
      expect(() => inr >= usd, mismatch);
    });

    test('throws instead of wrapping past 64 bits', () {
      final overflow = throwsA(isA<MoneyOverflowError>());
      expect(() => Money(maxInt64, 'INR') + Money(1, 'INR'), overflow);
      expect(() => Money(minInt64, 'INR') + Money(-1, 'INR'), overflow);
      expect(() => Money(minInt64, 'INR') - Money(1, 'INR'), overflow);
      expect(() => Money(maxInt64, 'INR') - Money(-1, 'INR'), overflow);
      expect(() => -Money(minInt64, 'INR'), overflow);
    });

    test('allows results right at the 64-bit limits', () {
      expect(
        Money(maxInt64 - 1, 'INR') + Money(1, 'INR'),
        Money(maxInt64, 'INR'),
      );
      expect(
        Money(minInt64 + 1, 'INR') - Money(1, 'INR'),
        Money(minInt64, 'INR'),
      );
      expect(-Money(maxInt64, 'INR'), Money(-maxInt64, 'INR'));
    });
  });
}
