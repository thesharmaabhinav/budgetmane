import 'package:budgetmane/domain/ledger/model/transaction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_direction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_origin.dart';
import 'package:budgetmane/domain/ledger/model/transaction_status.dart';
import 'package:budgetmane/domain/money/model/money.dart';
import 'package:budgetmane/domain/parsing/model/banks.dart';
import 'package:budgetmane/domain/parsing/model/confidence_hint.dart';
import 'package:budgetmane/domain/parsing/rules/parse_sms.dart';
import 'package:budgetmane/domain/parsing/rules/review_confidence.dart';
import 'package:flutter_test/flutter_test.dart';

/// A bank-format UPI debit with a merchant, the account's last digits and a
/// reference.
const _bankFormat =
    'Rs.250.00 debited from A/c XX4521 on 12-10-26 to VPA swiggy@icici. '
    'UPI Ref 628512341111.';

/// A generic spend with no merchant, account or reference.
const _generic = 'Rs. 92.50 was spent on your card';

Transaction _review({String? rawBody, String? senderKey = 'HDFCBK'}) =>
    Transaction(
      id: 't',
      direction: TransactionDirection.debit,
      amount: Money(25000, 'INR'),
      merchant: 'Swiggy',
      categoryId: 'food',
      occurredAt: 0,
      createdAt: 0,
      origin: TransactionOrigin.paste,
      status: TransactionStatus.review,
      sourceHash: 'hash',
      rawBody: rawBody,
      sender: 'VM-HDFCBK-T',
      senderKey: senderKey,
    );

void main() {
  test('a bank-format body with merchant, last4 and ref is high', () {
    expect(
      parseSms('HDFCBK', _bankFormat, banks)!.confidence,
      greaterThanOrEqualTo(autoAddThreshold),
    );
    expect(
      reviewConfidence(_review(rawBody: _bankFormat), banks),
      ConfidenceHint.high,
    );
  });

  test('a generic body is low', () {
    expect(
      parseSms('HDFCBK', _generic, banks)!.confidence,
      lessThan(autoAddThreshold),
    );
    expect(
      reviewConfidence(_review(rawBody: _generic), banks),
      ConfidenceHint.low,
    );
  });

  test('no rawBody is low', () {
    expect(reviewConfidence(_review(), banks), ConfidenceHint.low);
  });

  test('a body that no longer parses is low', () {
    expect(
      reviewConfidence(_review(rawBody: 'Hello there'), banks),
      ConfidenceHint.low,
    );
  });

  test('a null senderKey still parses with the generic patterns', () {
    expect(
      reviewConfidence(_review(rawBody: _bankFormat, senderKey: null), banks),
      ConfidenceHint.high,
    );
  });
}
