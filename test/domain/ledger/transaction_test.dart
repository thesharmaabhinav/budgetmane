import 'package:budgetmane/domain/errors/model/empty_merchant_error.dart';
import 'package:budgetmane/domain/errors/model/invalid_amount_error.dart';
import 'package:budgetmane/domain/errors/model/invalid_converted_amount_error.dart';
import 'package:budgetmane/domain/errors/model/invalid_currency_error.dart';
import 'package:budgetmane/domain/ledger/model/transaction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_direction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_origin.dart';
import 'package:budgetmane/domain/ledger/model/transaction_status.dart';
import 'package:budgetmane/domain/money/model/money.dart';
import 'package:flutter_test/flutter_test.dart';

Transaction make({
  Money? amount,
  Money? converted,
  String merchant = 'Swiggy',
  String id = 'a',
  int? capturedAt,
}) => Transaction(
  id: id,
  direction: TransactionDirection.debit,
  amount: amount ?? Money(45000, 'INR'),
  converted: converted,
  merchant: merchant,
  categoryId: 'food',
  occurredAt: 10,
  createdAt: 20,
  capturedAt: capturedAt,
  origin: TransactionOrigin.manual,
  status: TransactionStatus.manual,
);

void main() {
  test('a valid entry keeps its fields', () {
    final t = make(amount: Money(1000, 'USD'), converted: Money(83125, 'INR'));
    expect(t.amount, Money(1000, 'USD'));
    expect(t.converted, Money(83125, 'INR'));
    expect(t.sourceHash, isNull);
    expect(t.capturedAt, isNull);
    expect(t.origin, TransactionOrigin.manual);
    expect(t.status, TransactionStatus.manual);
  });

  test('an amount of 0 or less throws InvalidAmountError', () {
    expect(
      () => make(amount: Money(0, 'INR')),
      throwsA(isA<InvalidAmountError>()),
    );
    expect(
      () => make(amount: Money(-500, 'INR')),
      throwsA(isA<InvalidAmountError>()),
    );
  });

  test('a blank merchant throws EmptyMerchantError', () {
    for (final m in ['', '   ', '\t\n']) {
      expect(() => make(merchant: m), throwsA(isA<EmptyMerchantError>()));
    }
    expect(Transaction.checkMerchant('  Acme '), 'Acme');
    expect(make(merchant: '  Acme ').merchant, 'Acme');
  });

  test('a converted amount of 0 or less throws', () {
    for (final minor in [0, -1]) {
      expect(
        () => make(amount: Money(1000, 'USD'), converted: Money(minor, 'INR')),
        throwsA(isA<InvalidConvertedAmountError>()),
      );
    }
  });

  test('a converted amount in the same currency throws', () {
    expect(
      () => make(converted: Money(45000, 'INR')),
      throwsA(isA<InvalidConvertedAmountError>()),
    );
  });

  test('an invalid currency is refused by Money', () {
    expect(
      () => make(amount: Money(100, 'XXX')),
      throwsA(isA<InvalidCurrencyError>()),
    );
  });

  test('equality covers every field', () {
    expect(make(), make());
    expect(make().hashCode, make().hashCode);
    expect(make(), isNot(make(id: 'b')));
    expect(make(), isNot(make(merchant: 'Zomato')));
    expect(make(capturedAt: 1), isNot(make()));
    expect(make(capturedAt: 1), make(capturedAt: 1));
    expect(make(capturedAt: 1).hashCode, make(capturedAt: 1).hashCode);
    expect(
      make(amount: Money(1000, 'USD'), converted: Money(1, 'INR')),
      isNot(make(amount: Money(1000, 'USD'), converted: Money(2, 'INR'))),
    );
  });
}
