import '../../errors/model/invalid_currency_error.dart';
import '../../errors/model/invalid_rate_error.dart';
import '../../errors/model/money_overflow_error.dart';
import '../model/iso4217.dart';
import '../model/money.dart';

final _rateFormat = RegExp(r'^(\d+)(?:\.(\d+))?$');
final _minInt64 = BigInt.from(-0x7FFFFFFFFFFFFFFF - 1);
final _maxInt64 = BigInt.from(0x7FFFFFFFFFFFFFFF);

/// Converts [from] into [targetCurrency] at [rate], where one major unit of
/// `from.currency` is worth [rate] major units of [targetCurrency].
///
/// [rate] is an exact decimal string such as `'83.125'`; it is never parsed as
/// a floating-point number. The result is rounded half-even to the target's
/// minor unit.
///
/// Throws [InvalidRateError] when [rate] is malformed or not above 0,
/// [InvalidCurrencyError] for an unknown [targetCurrency], and
/// [MoneyOverflowError] when the result does not fit in 64 bits.
Money convert(Money from, String rate, String targetCurrency) {
  final match = _rateFormat.firstMatch(rate);
  if (match == null) throw InvalidRateError(rate);
  final fraction = match.group(2) ?? '';
  final rateUnits = BigInt.parse('${match.group(1)}$fraction');
  if (rateUnits == BigInt.zero) throw InvalidRateError(rate);

  final targetExponent = Iso4217.minorUnits(targetCurrency);
  if (targetExponent == null) throw InvalidCurrencyError(targetCurrency);

  // amountMinor × rate × 10^targetExponent / 10^fromExponent, with the rate
  // held as rateUnits / 10^fraction.length.
  final ten = BigInt.from(10);
  final numerator =
      BigInt.from(from.amountMinor) * rateUnits * ten.pow(targetExponent);
  final denominator = ten.pow(fraction.length + from.exponent);

  final result = _divideHalfEven(numerator, denominator);
  if (result < _minInt64 || result > _maxInt64) {
    throw const MoneyOverflowError();
  }
  return Money(result.toInt(), targetCurrency);
}

/// Divides [numerator] by a positive [denominator], rounding half to even.
BigInt _divideHalfEven(BigInt numerator, BigInt denominator) {
  final negative = numerator.isNegative;
  final magnitude = numerator.abs();
  var quotient = magnitude ~/ denominator;
  final twiceRemainder = (magnitude - quotient * denominator) * BigInt.two;
  final comparison = twiceRemainder.compareTo(denominator);
  if (comparison > 0 || (comparison == 0 && quotient.isOdd)) {
    quotient += BigInt.one;
  }
  return negative ? -quotient : quotient;
}
