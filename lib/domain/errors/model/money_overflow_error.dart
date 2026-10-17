import 'domain_error.dart';

/// Thrown when a money result does not fit in a signed 64-bit integer.
final class MoneyOverflowError extends DomainError {
  const MoneyOverflowError();

  @override
  String toString() => 'MoneyOverflowError: result exceeds 64 bits';
}
