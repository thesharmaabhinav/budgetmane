import 'package:budgetmane/domain/ledger/model/ledger_query.dart';
import 'package:budgetmane/domain/ledger/model/transaction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_direction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_origin.dart';
import 'package:budgetmane/domain/ledger/model/transaction_status.dart';
import 'package:budgetmane/domain/ledger/rules/ledger_filter.dart';
import 'package:budgetmane/domain/money/model/money.dart';
import 'package:flutter_test/flutter_test.dart';

Transaction _t(
  String id, {
  String merchant = 'Swiggy',
  TransactionStatus status = TransactionStatus.manual,
  String categoryId = 'food',
}) => Transaction(
  id: id,
  direction: TransactionDirection.debit,
  amount: Money(100, 'INR'),
  merchant: merchant,
  categoryId: categoryId,
  occurredAt: 0,
  createdAt: 0,
  origin: status == TransactionStatus.manual
      ? TransactionOrigin.manual
      : TransactionOrigin.sms,
  status: status,
);

List<String> _ids(List<Transaction> list, LedgerQuery query) => [
  for (final t in filterLedger(list, query, (t) => t)) t.id,
];

void main() {
  final byStatus = [
    _t('auto', status: TransactionStatus.auto),
    _t('manual'),
    _t('review', status: TransactionStatus.review),
    _t('ignored', status: TransactionStatus.ignored),
  ];

  group('foldCase', () {
    test('folds case, final sigma and ß', () {
      expect(foldCase('Swiggy'), 'swiggy');
      expect(foldCase('ΣΟΦΟΣ'), foldCase('σοφος'));
      expect(foldCase('Straße'), 'strasse');
    });
  });

  group('status filter', () {
    test('All keeps every status, in order', () {
      expect(_ids(byStatus, const LedgerQuery()), [
        'auto',
        'manual',
        'review',
        'ignored',
      ]);
    });

    test('Counted keeps auto and manual only', () {
      expect(
        _ids(byStatus, const LedgerQuery(status: LedgerStatusFilter.counted)),
        ['auto', 'manual'],
      );
    });

    test('Review and Ignored keep only that status', () {
      expect(
        _ids(byStatus, const LedgerQuery(status: LedgerStatusFilter.review)),
        ['review'],
      );
      expect(
        _ids(byStatus, const LedgerQuery(status: LedgerStatusFilter.ignored)),
        ['ignored'],
      );
    });
  });

  group('search', () {
    final list = [
      _t('swiggy'),
      _t('cafe', merchant: 'Straße Café'),
      _t('sofos', merchant: 'ΣΟΦΟΣ'),
      _t('uber', merchant: 'Uber'),
    ];

    test('is trimmed and case-insensitive', () {
      expect(_ids(list, const LedgerQuery(text: '  swig ')), ['swiggy']);
    });

    test('folds ß to ss and final sigma to sigma', () {
      expect(_ids(list, const LedgerQuery(text: 'strasse')), ['cafe']);
      expect(_ids(list, const LedgerQuery(text: 'σ')), ['sofos']);
      expect(_ids(list, const LedgerQuery(text: 'σοφος')), ['sofos']);
    });

    test('matches anywhere in the merchant', () {
      expect(_ids(list, const LedgerQuery(text: 'CAF')), ['cafe']);
    });

    test('a blank query does not narrow', () {
      expect(_ids(list, const LedgerQuery(text: '   ')), hasLength(4));
    });

    test('combines with the status filter', () {
      final rows = [
        _t('uber', merchant: 'Uber', status: TransactionStatus.review),
      ];
      expect(
        _ids(
          rows,
          const LedgerQuery(status: LedgerStatusFilter.counted, text: 'uber'),
        ),
        isEmpty,
      );
    });
  });

  test('a category limits the rows; filter and search still apply', () {
    final list = [
      _t('food-swiggy'),
      _t('food-review', status: TransactionStatus.review),
      _t('food-zomato', merchant: 'Zomato'),
      _t('travel-swiggy', categoryId: 'travel'),
    ];
    expect(_ids(list, const LedgerQuery(categoryId: 'food')), [
      'food-swiggy',
      'food-review',
      'food-zomato',
    ]);
    expect(
      _ids(
        list,
        const LedgerQuery(
          categoryId: 'food',
          status: LedgerStatusFilter.counted,
          text: 'swig',
        ),
      ),
      ['food-swiggy'],
    );
  });

  test('matchesLedgerQuery agrees with filterLedger', () {
    expect(matchesLedgerQuery(_t('a'), const LedgerQuery(text: 'swi')), isTrue);
    expect(matchesLedgerQuery(_t('a'), const LedgerQuery(text: 'x')), isFalse);
  });

  test('LedgerQuery is a value type', () {
    const a = LedgerQuery(text: 'x', categoryId: 'food');
    const b = LedgerQuery(text: 'x', categoryId: 'food');
    expect(a, b);
    expect(a.hashCode, b.hashCode);
    expect(a, isNot(const LedgerQuery(text: 'y', categoryId: 'food')));
  });
}
