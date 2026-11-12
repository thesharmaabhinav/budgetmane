import 'package:budgetmane/domain/ledger/model/transaction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_direction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_origin.dart';
import 'package:budgetmane/domain/ledger/model/transaction_status.dart';
import 'package:budgetmane/domain/ledger/rules/merchant_key.dart';
import 'package:budgetmane/domain/money/model/money.dart';
import 'package:budgetmane/domain/parsing/model/bank.dart';
import 'package:budgetmane/domain/parsing/model/banks.dart';
import 'package:budgetmane/domain/parsing/rules/parse_sms.dart';
import 'package:flutter_test/flutter_test.dart';

Transaction _row(
  String id,
  String merchant, {
  TransactionStatus status = TransactionStatus.review,
  bool imported = true,
}) => Transaction(
  id: id,
  direction: TransactionDirection.debit,
  amount: Money(45000, 'INR'),
  merchant: merchant,
  categoryId: 'transfers',
  occurredAt: 1,
  createdAt: 1,
  origin: imported ? TransactionOrigin.sms : TransactionOrigin.manual,
  status: status,
  sourceHash: imported ? 'hash-$id' : null,
);

const _hdfcBank = Bank(
  bankId: 'hdfc_short',
  name: 'HDFC Bank',
  sector: BankSector.privateSector,
  senderKeys: [],
  coverage: BankCoverage.generic,
  formats: [],
);

void main() {
  group('merchantKey', () {
    test('trims, collapses whitespace and folds case', () {
      expect(merchantKey('Groww'), 'groww');
      expect(merchantKey('GROWW '), 'groww');
      expect(merchantKey('  Zerodha   Broking\tLtd '), 'zerodha broking ltd');
      expect(merchantKey('STRASSE'), merchantKey('Straße'));
    });
  });

  group('learnableMerchantKey', () {
    test('an imported row learns under its merchant key', () {
      expect(learnableMerchantKey(_row('a', 'Groww'), banks), 'groww');
    });

    test('a manual row (no sourceHash) never learns', () {
      expect(
        learnableMerchantKey(
          _row('a', 'Groww', imported: false, status: TransactionStatus.manual),
          banks,
        ),
        isNull,
      );
    });

    test('kUnknownMerchant is what parseSms names an SMS with no merchant '
        'from an unregistered sender, and it never learns', () {
      final parsed = parseSms(null, 'Rs. 92.50 was spent on your card', banks);
      expect(parsed, isNotNull);
      expect(parsed!.merchant, kUnknownMerchant);
      expect(learnableMerchantKey(_row('a', parsed.merchant), banks), isNull);
    });

    test('the Unknown merchant never learns', () {
      expect(learnableMerchantKey(_row('a', 'Unknown'), banks), isNull);
      expect(learnableMerchantKey(_row('a', ' UNKNOWN '), banks), isNull);
    });

    test('a registry bank name never learns', () {
      expect(learnableMerchantKey(_row('a', 'HDFC Bank'), [_hdfcBank]), isNull);
      expect(
        learnableMerchantKey(_row('a', 'hdfc  bank limited'), banks),
        isNull,
      );
      expect(
        learnableMerchantKey(_row('a', 'State Bank of India'), banks),
        isNull,
      );
    });
  });

  group('reviewIdsForMerchant', () {
    test('picks only the other review rows with the key', () {
      final rows = [
        _row('picked', 'Groww'),
        _row('r1', 'GROWW'),
        _row('r2', ' groww '),
        _row('manual', 'Groww', status: TransactionStatus.manual),
        _row('auto', 'Groww', status: TransactionStatus.auto),
        _row('ignored', 'Groww', status: TransactionStatus.ignored),
        _row('other', 'Swiggy'),
      ];
      expect(reviewIdsForMerchant(rows, 'groww', exceptId: 'picked'), [
        'r1',
        'r2',
      ]);
      expect(reviewIdsForMerchant(rows, 'groww'), ['picked', 'r1', 'r2']);
    });
  });
}
