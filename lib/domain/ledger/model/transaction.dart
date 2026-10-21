import '../../errors/model/empty_merchant_error.dart';
import '../../errors/model/invalid_amount_error.dart';
import '../../errors/model/invalid_converted_amount_error.dart';
import '../../money/model/money.dart';
import 'transaction_direction.dart';
import 'transaction_origin.dart';
import 'transaction_status.dart';

/// One ledger entry (the `transactions` table).
///
/// [amount] is what was paid or received, in any currency. [converted] is the
/// user-entered equivalent in another currency (the default currency for
/// manual entries); the rate itself is never stored. [occurredAt],
/// [createdAt] and [capturedAt] are UTC epoch ms. [capturedAt] is when a
/// captured SMS arrived; like [createdAt] and [origin] it is immutable, and it
/// is null on manual entries (AD-8 game time). [sourceHash], [rawBody],
/// [sender] and [senderKey] are set only on imported entries.
final class Transaction {
  /// Throws [InvalidAmountError] when [amount] is not above 0,
  /// [EmptyMerchantError] when [merchant] is blank, and
  /// [InvalidConvertedAmountError] when [converted] is not above 0 or is in
  /// the same currency as [amount]. [merchant] is stored trimmed.
  Transaction({
    required this.id,
    required this.direction,
    required this.amount,
    this.converted,
    required String merchant,
    required this.categoryId,
    required this.occurredAt,
    required this.createdAt,
    this.capturedAt,
    required this.origin,
    required this.status,
    this.sourceHash,
    this.rawBody,
    this.sender,
    this.senderKey,
  }) : merchant = checkMerchant(merchant) {
    if (amount.amountMinor <= 0) {
      throw InvalidAmountError('${amount.amountMinor}');
    }
    final converted = this.converted;
    if (converted != null) {
      if (converted.amountMinor <= 0) {
        throw const InvalidConvertedAmountError('not above 0');
      }
      if (converted.currency == amount.currency) {
        throw const InvalidConvertedAmountError('same currency as the amount');
      }
    }
  }

  /// The check the constructor applies to [merchant]: returns it trimmed, or
  /// throws [EmptyMerchantError] when that is empty.
  static String checkMerchant(String merchant) {
    final trimmed = merchant.trim();
    if (trimmed.isEmpty) throw const EmptyMerchantError();
    return trimmed;
  }

  final String id;
  final TransactionDirection direction;
  final Money amount;
  final Money? converted;
  final String merchant;
  final String categoryId;
  final int occurredAt;
  final int createdAt;
  final int? capturedAt;
  final TransactionOrigin origin;
  final TransactionStatus status;
  final String? sourceHash;
  final String? rawBody;
  final String? sender;
  final String? senderKey;

  @override
  bool operator ==(Object other) =>
      other is Transaction &&
      other.id == id &&
      other.direction == direction &&
      other.amount == amount &&
      other.converted == converted &&
      other.merchant == merchant &&
      other.categoryId == categoryId &&
      other.occurredAt == occurredAt &&
      other.createdAt == createdAt &&
      other.capturedAt == capturedAt &&
      other.origin == origin &&
      other.status == status &&
      other.sourceHash == sourceHash &&
      other.rawBody == rawBody &&
      other.sender == sender &&
      other.senderKey == senderKey;

  @override
  int get hashCode => Object.hash(
    id,
    direction,
    amount,
    converted,
    merchant,
    categoryId,
    occurredAt,
    createdAt,
    capturedAt,
    origin,
    status,
    sourceHash,
    rawBody,
    sender,
    senderKey,
  );

  @override
  String toString() =>
      'Transaction($id, ${direction.name} $amount'
      '${converted == null ? '' : ' ($converted)'}, "$merchant", '
      '${origin.name}/${status.name})';
}
