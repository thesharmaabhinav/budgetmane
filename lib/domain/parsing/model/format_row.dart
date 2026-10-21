import '../../ledger/model/transaction_direction.dart';

/// One bank SMS format, as data (AD-9). The only shape a bank format takes:
/// the parser (Story 3.3) reads these rows, and there are no per-bank
/// functions anywhere.
///
/// Group indices are 1-based capture-group numbers in [pattern].
final class FormatRow {
  const FormatRow({
    required this.pattern,
    required this.direction,
    required this.amountGroup,
    this.merchantGroup,
    this.currencyGroup,
    this.accountGroup,
    this.referenceGroup,
    required this.confidence,
  });

  /// The regular expression source the message body must match. It is
  /// always compiled as `RegExp(pattern, caseSensitive: false)` (Kharcha's
  /// patterns are all case-insensitive); the parser and the coverage test
  /// both use exactly that.
  final String pattern;

  /// Whether a match is a debit or a credit.
  final TransactionDirection direction;

  /// The capture group holding the amount.
  final int amountGroup;

  /// The capture group holding the merchant or counterparty, if any.
  final int? merchantGroup;

  /// The capture group holding the currency code or symbol, if any.
  final int? currencyGroup;

  /// The capture group holding the masked account or card number, if any.
  final int? accountGroup;

  /// The capture group holding the transaction reference, if any.
  final int? referenceGroup;

  /// How sure a match is, from 0 to 1.
  final double confidence;

  @override
  bool operator ==(Object other) =>
      other is FormatRow &&
      other.pattern == pattern &&
      other.direction == direction &&
      other.amountGroup == amountGroup &&
      other.merchantGroup == merchantGroup &&
      other.currencyGroup == currencyGroup &&
      other.accountGroup == accountGroup &&
      other.referenceGroup == referenceGroup &&
      other.confidence == confidence;

  @override
  int get hashCode => Object.hash(
    pattern,
    direction,
    amountGroup,
    merchantGroup,
    currencyGroup,
    accountGroup,
    referenceGroup,
    confidence,
  );

  @override
  String toString() =>
      'FormatRow(pattern: $pattern, direction: $direction, '
      'amountGroup: $amountGroup, merchantGroup: $merchantGroup, '
      'currencyGroup: $currencyGroup, accountGroup: $accountGroup, '
      'referenceGroup: $referenceGroup, confidence: $confidence)';
}
