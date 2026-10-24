import 'package:budgetmane/domain/errors/model/money_overflow_error.dart';
import 'package:budgetmane/domain/ledger/model/category.dart';
import 'package:budgetmane/domain/ledger/model/category_breakdown.dart';
import 'package:budgetmane/domain/ledger/model/transaction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_direction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_origin.dart';
import 'package:budgetmane/domain/ledger/model/transaction_status.dart';
import 'package:budgetmane/domain/ledger/rules/category_totals.dart';
import 'package:budgetmane/domain/money/model/money.dart';
import 'package:budgetmane/domain/time/model/range_kind.dart';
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

  Category cat(String id, String name, {int? archivedAt}) => Category(
    id: id,
    name: name,
    iconKey: 'food',
    colorToken: 'cat-food',
    slug: id,
    archivedAt: archivedAt,
  );

  final food = cat('food', 'Food');
  final travel = cat('travel', 'Travel');
  final bills = cat('bills', 'Bills');
  final salary = cat('salary', 'Salary');
  final old = cat('old', 'Old', archivedAt: 1);
  final categories = {
    for (final c in [food, travel, bills, salary, old]) c.id: c,
  };

  var n = 0;
  Transaction tx(
    Money amount, {
    String categoryId = 'food',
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
    categoryId: categoryId,
    occurredAt: at ?? now,
    createdAt: now,
    origin: status == TransactionStatus.manual
        ? TransactionOrigin.manual
        : TransactionOrigin.sms,
    status: status,
  );

  List<CategoryBreakdown> run(
    List<Transaction> ledger, {
    String leading = 'INR',
  }) => categoryTotals(
    ledger,
    range,
    categories: categories,
    leadingCurrency: leading,
  );

  test('totals sort descending, then by name', () {
    final result = run([
      tx(Money(485000, 'INR')),
      tx(Money(485000, 'INR'), categoryId: 'travel'),
      tx(Money(500000, 'INR'), categoryId: 'bills'),
      tx(Money(400000, 'INR'), categoryId: 'bills'),
    ]);
    expect(result, [
      CategoryBreakdown(TransactionDirection.debit, 'INR', [
        CategoryTotal(bills, Money(900000, 'INR')),
        CategoryTotal(food, Money(485000, 'INR')),
        CategoryTotal(travel, Money(485000, 'INR')),
      ]),
    ]);
  });

  test('equal totals and names fall back to the category id', () {
    final a = cat('a', 'Same');
    final b = cat('b', 'Same');
    final result = categoryTotals(
      [
        tx(Money(100, 'INR'), categoryId: 'b'),
        tx(Money(100, 'INR'), categoryId: 'a'),
      ],
      range,
      categories: {'a': a, 'b': b},
      leadingCurrency: 'INR',
    );
    expect(result.single.totals.map((t) => t.category.id), ['a', 'b']);
  });

  test('splits by direction and currency, debits first', () {
    final result = run([
      tx(
        Money(200000, 'INR'),
        direction: TransactionDirection.credit,
        categoryId: 'salary',
      ),
      tx(Money(1299, 'USD')),
      tx(Money(45000, 'INR')),
    ]);
    expect(
      [for (final b in result) (b.direction, b.currency)],
      [
        (TransactionDirection.debit, 'INR'),
        (TransactionDirection.debit, 'USD'),
        (TransactionDirection.credit, 'INR'),
      ],
    );
  });

  test('the leading currency comes first, then ISO order', () {
    final result = run([
      tx(Money(100, 'INR')),
      tx(Money(100, 'EUR')),
      tx(Money(100, 'USD')),
    ], leading: 'USD');
    expect([for (final b in result) b.currency], ['USD', 'EUR', 'INR']);
  });

  test('uncounted rows and rows outside the half-open range are left out', () {
    final result = run([
      tx(Money(100, 'INR'), status: TransactionStatus.review),
      tx(Money(200, 'INR'), status: TransactionStatus.ignored),
      tx(Money(400, 'INR'), at: range.startUtcMs - 1),
      tx(Money(800, 'INR'), at: range.endUtcMs),
      tx(Money(1600, 'INR'), at: range.startUtcMs),
      tx(Money(3200, 'INR'), status: TransactionStatus.auto),
    ]);
    expect(result.single.totals.single.total, Money(4800, 'INR'));
  });

  test('a converted row counts at its original amount and currency', () {
    final result = run([
      tx(Money(1299, 'USD'), converted: Money(108000, 'INR')),
    ]);
    expect(result.single.currency, 'USD');
    expect(result.single.totals.single.total, Money(1299, 'USD'));
  });

  test('unknown categories are skipped, archived ones included', () {
    final result = run([
      tx(Money(100, 'INR'), categoryId: 'missing'),
      tx(Money(200, 'INR'), categoryId: 'old'),
    ]);
    expect(result, [
      CategoryBreakdown(TransactionDirection.debit, 'INR', [
        CategoryTotal(old, Money(200, 'INR')),
      ]),
    ]);
  });

  test('only debits gives no credit breakdown', () {
    final result = run([tx(Money(100, 'INR'))]);
    expect(result.single.direction, TransactionDirection.debit);
  });

  test('nothing counted gives no breakdowns', () {
    expect(
      run([tx(Money(100, 'INR'), status: TransactionStatus.review)]),
      isEmpty,
    );
    expect(run(const []), isEmpty);
  });

  test('a currency with only unknown categories has no breakdown', () {
    final result = run([
      tx(Money(100, 'INR'), categoryId: 'missing'),
      tx(Money(100, 'USD')),
    ]);
    expect([for (final b in result) b.currency], ['USD']);
  });

  test('an overflowing total throws', () {
    expect(
      () => run([tx(Money(0x7FFFFFFFFFFFFFFF, 'INR')), tx(Money(1, 'INR'))]),
      throwsA(isA<MoneyOverflowError>()),
    );
  });

  test('the model has value equality and unmodifiable lists', () {
    final a = CategoryBreakdown(TransactionDirection.debit, 'INR', [
      CategoryTotal(food, Money(1, 'INR')),
    ]);
    final b = CategoryBreakdown(TransactionDirection.debit, 'INR', [
      CategoryTotal(food, Money(1, 'INR')),
    ]);
    expect(a, b);
    expect(a.hashCode, b.hashCode);
    expect(
      () => a.totals.add(CategoryTotal(food, Money(1, 'INR'))),
      throwsUnsupportedError,
    );
  });
}
