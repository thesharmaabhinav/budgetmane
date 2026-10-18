import 'domain_error.dart';

/// Thrown when a transaction's merchant is blank after trimming.
final class EmptyMerchantError extends DomainError {
  const EmptyMerchantError();

  @override
  String toString() => 'EmptyMerchantError: the merchant is blank';
}
