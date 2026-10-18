import 'domain_error.dart';

/// Thrown when a converted amount is not above 0, is in the same currency as
/// the amount, or can't be worked out from the rate or charged amount given.
final class InvalidConvertedAmountError extends DomainError {
  const InvalidConvertedAmountError(this.reason);

  final String reason;

  @override
  String toString() => 'InvalidConvertedAmountError: $reason';
}
