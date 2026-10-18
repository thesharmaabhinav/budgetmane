import 'domain_error.dart';

/// Thrown when an amount has more fraction digits than its currency's
/// minor-unit exponent, such as `12.5` JPY.
final class TooManyDecimalsError extends DomainError {
  const TooManyDecimalsError(this.input, this.currency);

  final String input;
  final String currency;

  @override
  String toString() =>
      'TooManyDecimalsError: "$input" has too many decimals for $currency';
}
