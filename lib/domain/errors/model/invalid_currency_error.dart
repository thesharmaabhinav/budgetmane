import 'domain_error.dart';

/// Thrown when a currency code is not in the bundled ISO-4217 table.
final class InvalidCurrencyError extends DomainError {
  const InvalidCurrencyError(this.code);

  final String code;

  @override
  String toString() => 'InvalidCurrencyError: "$code" is not an ISO-4217 code';
}
