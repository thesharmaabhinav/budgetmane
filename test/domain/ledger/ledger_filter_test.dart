import 'package:budgetmane/domain/ledger/model/ledger_query.dart';
import 'package:budgetmane/domain/ledger/model/transaction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_direction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_origin.dart';
import 'package:budgetmane/domain/ledger/model/transaction_status.dart';
import 'package:budgetmane/domain/ledger/rules/ledger_filter.dart';
import 'package:budgetmane/domain/money/model/money.dart';
import 'package:budgetmane/domain/time/model/time_range.dart';
import 'package:flutter_test/flutter_test.dart';

Transaction _t(
  String id, {
  String merchant = 'Swiggy',
  TransactionStatus status = TransactionStatus.manual,
  String categoryId = 'food',
  TransactionDirection direction = TransactionDirection.debit,
  Money? amount,
  Money? converted,
  int occurredAt = 0,
}) => Transaction(
  id: id,
  direction: direction,
  amount: amount ?? Money(100, 'INR'),
  converted: converted,
  merchant: merchant,
  categoryId: categoryId,
  occurredAt: occurredAt,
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
    const r = LedgerQuery(range: TimeRange(0, 10));
    expect(r, const LedgerQuery(range: TimeRange(0, 10)));
    expect(r.hashCode, const LedgerQuery(range: TimeRange(0, 10)).hashCode);
    expect(r, isNot(const LedgerQuery(range: TimeRange(0, 11))));
    expect(r, isNot(const LedgerQuery()));
    expect(r.toString(), contains('TimeRange(0, 10)'));
  });

  group('range filter', () {
    Transaction at(String id, int ms) => Transaction(
      id: id,
      direction: TransactionDirection.debit,
      amount: Money(100, 'INR'),
      merchant: 'Swiggy',
      categoryId: 'food',
      occurredAt: ms,
      createdAt: 0,
      origin: TransactionOrigin.manual,
      status: TransactionStatus.manual,
    );
    final list = [
      at('before', 99),
      at('start', 100),
      at('inside', 150),
      at('last', 199),
      at('end', 200),
    ];

    test('the start is included and the end excluded', () {
      expect(_ids(list, const LedgerQuery(range: TimeRange(100, 200))), [
        'start',
        'inside',
        'last',
      ]);
    });

    test('no range matches every time', () {
      expect(_ids(list, const LedgerQuery()), [
        'before',
        'start',
        'inside',
        'last',
        'end',
      ]);
    });

    test('range combines with category and status', () {
      // In range: a review row (status excludes it) and another category
      // (category excludes it); out of range: `end` (range excludes it).
      expect(
        _ids(
          [
            ...list,
            _t('other', categoryId: 'travel', occurredAt: 120),
            _t('review', status: TransactionStatus.review, occurredAt: 130),
          ],
          const LedgerQuery(
            range: TimeRange(0, 200),
            categoryId: 'food',
            status: LedgerStatusFilter.counted,
          ),
        ),
        ['before', 'start', 'inside', 'last'],
      );
    });
  });

  group('direction filter', () {
    final list = [
      _t('debit'),
      _t('credit', direction: TransactionDirection.credit),
    ];

    test('limits to that direction', () {
      expect(
        _ids(list, const LedgerQuery(direction: TransactionDirection.debit)),
        ['debit'],
      );
      expect(
        _ids(list, const LedgerQuery(direction: TransactionDirection.credit)),
        ['credit'],
      );
    });

    test('no direction matches both', () {
      expect(_ids(list, const LedgerQuery()), ['debit', 'credit']);
    });
  });

  group('currency filter', () {
    final list = [
      _t('inr'),
      _t('usd', amount: Money(1000, 'USD'), converted: Money(83000, 'INR')),
    ];

    test('matches amount.currency, never converted', () {
      expect(_ids(list, const LedgerQuery(currency: 'INR')), ['inr']);
      expect(_ids(list, const LedgerQuery(currency: 'USD')), ['usd']);
    });

    test('no currency matches every currency', () {
      expect(_ids(list, const LedgerQuery()), ['inr', 'usd']);
    });
  });

  test('category, range, direction, currency and status combine', () {
    final list = [
      _t('hit', occurredAt: 10),
      _t('refund', direction: TransactionDirection.credit, occurredAt: 10),
      _t('usd', amount: Money(1000, 'USD'), occurredAt: 10),
      _t('review', status: TransactionStatus.review, occurredAt: 10),
      _t('travel', categoryId: 'travel', occurredAt: 10),
      _t('late', occurredAt: 20),
    ];
    expect(
      _ids(
        list,
        const LedgerQuery(
          status: LedgerStatusFilter.counted,
          categoryId: 'food',
          range: TimeRange(0, 20),
          direction: TransactionDirection.debit,
          currency: 'INR',
        ),
      ),
      ['hit'],
    );
  });

  test('direction and currency are part of LedgerQuery equality', () {
    const q = LedgerQuery(
      direction: TransactionDirection.debit,
      currency: 'INR',
    );
    expect(
      q,
      const LedgerQuery(direction: TransactionDirection.debit, currency: 'INR'),
    );
    expect(
      q.hashCode,
      const LedgerQuery(
        direction: TransactionDirection.debit,
        currency: 'INR',
      ).hashCode,
    );
    expect(
      q,
      isNot(
        const LedgerQuery(
          direction: TransactionDirection.credit,
          currency: 'INR',
        ),
      ),
    );
    expect(
      q,
      isNot(
        const LedgerQuery(
          direction: TransactionDirection.debit,
          currency: 'USD',
        ),
      ),
    );
    expect(q.toString(), contains('direction: TransactionDirection.debit'));
    expect(q.toString(), contains('currency: INR'));
  });
}
