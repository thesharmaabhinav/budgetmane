import 'domain_error.dart';

/// Thrown when two amounts in different currencies are combined or compared.
final class CurrencyMismatchError extends DomainError {
  const CurrencyMismatchError(this.left, this.right);

  final String left;
  final String right;

  @override
  String toString() => 'CurrencyMismatchError: $left and $right';
}
