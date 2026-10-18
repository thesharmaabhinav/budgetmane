import 'package:budgetmane/domain/errors/model/money_overflow_error.dart';
import 'package:budgetmane/domain/ledger/model/period_totals.dart';
import 'package:budgetmane/domain/ledger/model/transaction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_direction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_origin.dart';
import 'package:budgetmane/domain/ledger/model/transaction_status.dart';
import 'package:budgetmane/domain/ledger/rules/totals.dart';
import 'package:budgetmane/domain/money/model/money.dart';
import 'package:budgetmane/domain/time/model/range_kind.dart';
import 'package:budgetmane/domain/time/model/time_range.dart';
import 'package:budgetmane/domain/time/rules/ranges.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fixed_clock.dart';

void main() {
  // 2026-10-18 14:35 IST; the period starting on the 1st.
  final now = localMs(ist, 2026, 10, 18, 14, 35);
  final clock = FixedClock(now, offsetAt: fixedZone(ist));
  final range = rangeFor(
    RangeKind.period,
    now,
    periodStartDay: 1,
    clock: clock,
  );
  var n = 0;

  Transaction tx(
    Money amount, {
    TransactionDirection direction = TransactionDirection.debit,
    TransactionStatus status = TransactionStatus.manual,
    int? at,
    Money? converted,
  }) => Transaction(
    id: '${n++}',
    direction: direction,
    amount: amount,
    converted: converted,
    merchant: 'Shop',
    categoryId: 'food',
    occurredAt: at ?? now,
    createdAt: now,
    origin: status == TransactionStatus.manual
        ? TransactionOrigin.manual
        : TransactionOrigin.sms,
    status: status,
  );

  test('the range is 1 Oct to 1 Nov local', () {
    expect(
      range,
      TimeRange(localMs(ist, 2026, 10, 1), localMs(ist, 2026, 11, 1)),
    );
  });

  test('mixed currencies stay apart, per direction', () {
    final totals = totalsFor(
      [
        tx(Money(45000, 'INR')),
        tx(Money(30000, 'INR'), status: TransactionStatus.auto),
        tx(Money(1299, 'USD')),
        tx(Money(200000, 'INR'), direction: TransactionDirection.credit),
      ],
      range,
      leadingCurrency: 'INR',
    );
    expect(totals.debits, [Money(75000, 'INR'), Money(1299, 'USD')]);
    expect(totals.credits, [Money(200000, 'INR')]);
    expect(totals.isEmpty, isFalse);
  });

  test('review and ignored rows are left out', () {
    final totals = totalsFor(
      [
        tx(Money(100, 'INR'), status: TransactionStatus.review),
        tx(Money(200, 'INR'), status: TransactionStatus.ignored),
        tx(Money(300, 'INR')),
      ],
      range,
      leadingCurrency: 'INR',
    );
    expect(totals, PeriodTotals(debits: [Money(300, 'INR')]));
  });

  test('rows before the start or at the end are out of range', () {
    final totals = totalsFor(
      [
        tx(Money(100, 'INR'), at: range.startUtcMs - 1),
        tx(Money(200, 'INR'), at: range.endUtcMs),
        tx(Money(400, 'INR'), at: range.startUtcMs),
        tx(Money(800, 'INR'), at: range.endUtcMs - 1),
      ],
      range,
      leadingCurrency: 'INR',
    );
    expect(totals.debits, [Money(1200, 'INR')]);
  });

  test('the leading currency comes first, then ISO codes ascending', () {
    final totals = totalsFor(
      [
        tx(Money(100, 'INR')),
        tx(Money(100, 'EUR')),
        tx(Money(100, 'USD')),
        tx(Money(100, 'AED'), direction: TransactionDirection.credit),
        tx(Money(100, 'USD'), direction: TransactionDirection.credit),
      ],
      range,
      leadingCurrency: 'USD',
    );
    expect([for (final m in totals.debits) m.currency], ['USD', 'EUR', 'INR']);
    expect([for (final m in totals.credits) m.currency], ['USD', 'AED']);
  });

  test('a converted amount is ignored: the original currency counts', () {
    final totals = totalsFor(
      [tx(Money(1299, 'USD'), converted: Money(108000, 'INR'))],
      range,
      leadingCurrency: 'INR',
    );
    expect(totals.debits, [Money(1299, 'USD')]);
  });

  test('nothing counted gives empty totals', () {
    final totals = totalsFor(
      [
        tx(Money(100, 'INR'), status: TransactionStatus.review),
        tx(Money(100, 'INR'), at: range.startUtcMs - 1),
      ],
      range,
      leadingCurrency: 'INR',
    );
    expect(totals.isEmpty, isTrue);
    expect(totals, PeriodTotals());
    expect(totalsFor(const [], range, leadingCurrency: 'INR').isEmpty, isTrue);
  });

  test('a new period start day re-derives the range', () {
    final mid = rangeFor(
      RangeKind.period,
      now,
      periodStartDay: 15,
      clock: clock,
    );
    final rows = [
      tx(Money(100, 'INR'), at: localMs(ist, 2026, 10, 10)),
      tx(Money(200, 'INR'), at: localMs(ist, 2026, 10, 16)),
    ];
    expect(totalsFor(rows, range, leadingCurrency: 'INR').debits, [
      Money(300, 'INR'),
    ]);
    expect(totalsFor(rows, mid, leadingCurrency: 'INR').debits, [
      Money(200, 'INR'),
    ]);
  });

  test('a total past 64 bits throws MoneyOverflowError', () {
    const max = 0x7FFFFFFFFFFFFFFF;
    expect(
      () => totalsFor(
        [tx(Money(max, 'INR')), tx(Money(1, 'INR'))],
        range,
        leadingCurrency: 'INR',
      ),
      throwsA(isA<MoneyOverflowError>()),
    );
  });

  test('PeriodTotals lists are unmodifiable and compare by value', () {
    final totals = PeriodTotals(debits: [Money(1, 'INR')]);
    expect(() => totals.debits.add(Money(1, 'USD')), throwsUnsupportedError);
    expect(totals, PeriodTotals(debits: [Money(1, 'INR')]));
    expect(totals.hashCode, PeriodTotals(debits: [Money(1, 'INR')]).hashCode);
    expect(totals == PeriodTotals(credits: [Money(1, 'INR')]), isFalse);
  });
}
