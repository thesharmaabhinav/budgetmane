import 'domain_error.dart';

/// Thrown when an amount is malformed, empty, or not above 0.
final class InvalidAmountError extends DomainError {
  const InvalidAmountError(this.input);

  /// The rejected text, or the rejected minor-unit amount.
  final String input;

  @override
  String toString() => 'InvalidAmountError: "$input" is not an amount above 0';
}
