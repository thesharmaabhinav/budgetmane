import 'package:budgetmane/domain/ledger/model/transaction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_direction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_origin.dart';
import 'package:budgetmane/domain/ledger/model/transaction_status.dart';
import 'package:budgetmane/domain/ledger/rules/counted.dart';
import 'package:budgetmane/domain/money/model/money.dart';
import 'package:flutter_test/flutter_test.dart';

Transaction _with(TransactionStatus status) => Transaction(
  id: status.name,
  direction: TransactionDirection.debit,
  amount: Money(100, 'INR'),
  merchant: 'Swiggy',
  categoryId: 'food',
  occurredAt: 0,
  createdAt: 0,
  origin: status == TransactionStatus.manual
      ? TransactionOrigin.manual
      : TransactionOrigin.sms,
  status: status,
);

void main() {
  test('auto and manual count; review and ignored do not', () {
    expect(
      {for (final s in TransactionStatus.values) s: isCounted(_with(s))},
      {
        TransactionStatus.auto: true,
        TransactionStatus.review: false,
        TransactionStatus.ignored: false,
        TransactionStatus.manual: true,
      },
    );
  });
}
