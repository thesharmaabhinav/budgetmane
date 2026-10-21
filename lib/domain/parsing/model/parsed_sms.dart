// Mirrors the ParsedSms interface of Kharcha's mobile/src/lib/parser.ts (MIT).

import '../../ledger/model/transaction_direction.dart';
import '../../money/model/money.dart';

/// What `parseSms` reads from one bank SMS body (AD-9).
final class ParsedSms {
  const ParsedSms({
    required this.amount,
    required this.direction,
    required this.merchant,
    required this.categorySlug,
    required this.confidence,
    this.accountLast4,
    this.reference,
  });

  /// The transaction amount, exact.
  final Money amount;

  /// Whether money left or came in.
  final TransactionDirection direction;

  /// The merchant or counterparty, title-cased; the bank's name or `Unknown`
  /// when the body names none.
  final String merchant;

  /// One of `kCategorySeeds`' slugs.
  final String categorySlug;

  /// How sure the parse is, from 0 to 1.
  final double confidence;

  /// The masked account or card's last digits, if the body gives them.
  final String? accountLast4;

  /// The transaction reference (UPI Ref, RRN, UTR), if the body gives one.
  final String? reference;

  @override
  bool operator ==(Object other) =>
      other is ParsedSms &&
      other.amount == amount &&
      other.direction == direction &&
      other.merchant == merchant &&
      other.categorySlug == categorySlug &&
      other.confidence == confidence &&
      other.accountLast4 == accountLast4 &&
      other.reference == reference;

  @override
  int get hashCode => Object.hash(
    amount,
    direction,
    merchant,
    categorySlug,
    confidence,
    accountLast4,
    reference,
  );

  @override
  String toString() =>
      'ParsedSms(amount: $amount, direction: $direction, '
      'merchant: $merchant, categorySlug: $categorySlug, '
      'confidence: $confidence, accountLast4: $accountLast4, '
      'reference: $reference)';
}
