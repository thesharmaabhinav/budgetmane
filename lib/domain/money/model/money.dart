import '../../errors/model/currency_mismatch_error.dart';
import '../../errors/model/invalid_currency_error.dart';
import '../../errors/model/money_overflow_error.dart';
import 'iso4217.dart';

const int _minInt64 = -0x7FFFFFFFFFFFFFFF - 1;

/// An exact amount in one ISO-4217 currency, held in that currency's minor
/// units (paise for INR, yen for JPY, fils for KWD).
///
/// Arithmetic and comparison across currencies throw [CurrencyMismatchError],
/// and a result that does not fit in 64 bits throws [MoneyOverflowError].
final class Money implements Comparable<Money> {
  /// Throws [InvalidCurrencyError] when [currency] is not in [Iso4217].
  Money(this.amountMinor, this.currency) {
    if (!Iso4217.isValid(currency)) throw InvalidCurrencyError(currency);
  }

  final int amountMinor;
  final String currency;

  /// The currency's minor-unit exponent, for example 2 for INR.
  int get exponent => Iso4217.minorUnits(currency)!;

  Money operator +(Money other) {
    _checkSameCurrency(other);
    final a = amountMinor;
    final b = other.amountMinor;
    final result = a + b;
    if (((a ^ result) & (b ^ result)) < 0) throw const MoneyOverflowError();
    return Money(result, currency);
  }

  Money operator -(Money other) {
    _checkSameCurrency(other);
    final a = amountMinor;
    final b = other.amountMinor;
    final result = a - b;
    if (((a ^ b) & (a ^ result)) < 0) throw const MoneyOverflowError();
    return Money(result, currency);
  }

  Money operator -() {
    if (amountMinor == _minInt64) throw const MoneyOverflowError();
    return Money(-amountMinor, currency);
  }

  @override
  int compareTo(Money other) {
    _checkSameCurrency(other);
    return amountMinor.compareTo(other.amountMinor);
  }

  bool operator <(Money other) => compareTo(other) < 0;
  bool operator <=(Money other) => compareTo(other) <= 0;
  bool operator >(Money other) => compareTo(other) > 0;
  bool operator >=(Money other) => compareTo(other) >= 0;

  void _checkSameCurrency(Money other) {
    if (other.currency != currency) {
      throw CurrencyMismatchError(currency, other.currency);
    }
  }

  @override
  bool operator ==(Object other) =>
      other is Money &&
      other.amountMinor == amountMinor &&
      other.currency == currency;

  @override
  int get hashCode => Object.hash(amountMinor, currency);

  @override
  String toString() => 'Money($amountMinor, $currency)';
}
