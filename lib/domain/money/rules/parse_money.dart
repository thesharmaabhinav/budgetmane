import '../../errors/model/invalid_amount_error.dart';
import '../../errors/model/invalid_currency_error.dart';
import '../../errors/model/too_many_decimals_error.dart';
import '../model/iso4217.dart';
import '../model/money.dart';

final _amountFormat = RegExp(r'^(\d+)(?:\.(\d+))?$');
final _maxInt64 = BigInt.from(0x7FFFFFFFFFFFFFFF);

/// Parses [text] (trimmed) as an amount above 0 in [currency], exactly: never
/// through a floating-point number.
///
/// [text] is digits with an optional `.` and fraction digits, such as `450`
/// or `831.50`.
///
/// Throws [TooManyDecimalsError] when the fraction has more digits than the
/// currency's exponent (`12.5` JPY), [InvalidAmountError] when [text] is
/// empty, malformed, zero or too large for 64 bits, and
/// [InvalidCurrencyError] for an unknown [currency].
Money parseMoney(String text, String currency) {
  final exponent = Iso4217.minorUnits(currency);
  if (exponent == null) throw InvalidCurrencyError(currency);

  final trimmed = text.trim();
  final match = _amountFormat.firstMatch(trimmed);
  if (match == null) throw InvalidAmountError(trimmed);
  final fraction = match.group(2) ?? '';
  if (fraction.length > exponent) {
    throw TooManyDecimalsError(trimmed, currency);
  }

  final minor = BigInt.parse(
    '${match.group(1)}${fraction.padRight(exponent, '0')}',
  );
  if (minor == BigInt.zero || minor > _maxInt64) {
    throw InvalidAmountError(trimmed);
  }
  return Money(minor.toInt(), currency);
}
