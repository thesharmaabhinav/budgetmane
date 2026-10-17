import 'domain_error.dart';

/// Thrown when a conversion rate is not a positive decimal string.
final class InvalidRateError extends DomainError {
  const InvalidRateError(this.rate);

  final String rate;

  @override
  String toString() => 'InvalidRateError: "$rate" is not a rate above 0';
}
