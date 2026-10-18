import 'package:budgetmane/data/db/app_database.dart';
import 'package:budgetmane/data/errors/data_error.dart';
import 'package:budgetmane/domain/errors/model/empty_merchant_error.dart';
import 'package:budgetmane/domain/errors/model/invalid_amount_error.dart';
import 'package:budgetmane/domain/errors/model/invalid_rate_error.dart';
import 'package:budgetmane/domain/errors/model/too_many_decimals_error.dart';
import 'package:budgetmane/domain/ledger/model/transaction_direction.dart';
import 'package:budgetmane/domain/money/model/money.dart';
import 'package:budgetmane/state/categories/categories_provider.dart';
import 'package:budgetmane/state/clock_provider.dart';
import 'package:budgetmane/state/database_provider.dart';
import 'package:budgetmane/state/transactions/transactions_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../data/repositories/transaction_repository_test.dart'
    show failTransactionWrites;
import '../../support/fixed_clock.dart';
import '../../support/test_database.dart';

void main() {
  // 2026-10-18 14:35 IST.
  final now = localMs(ist, 2026, 10, 18, 14, 35);
  late AppDatabase db;
  late ProviderContainer container;
  late String food;

  setUp(() async {
    db = openTestDatabase();
    container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        clockProvider.overrideWithValue(
          FixedClock(now, offsetAt: fixedZone(ist)),
        ),
      ],
    );
    await container.read(categoryRepositoryProvider).seedIfEmpty();
    food = (await db.select(db.categories).get())
        .singleWhere((c) => c.slug == 'food')
        .id;
  });

  tearDown(() async {
    container.dispose();
    await db.close();
  });

  TransactionsNotifier notifier() =>
      container.read(transactionsProvider.notifier);

  Future<void> add({
    String amount = '450',
    String currency = 'INR',
    String merchant = 'Swiggy',
    String? categoryId = '',
    DateTime? date,
    ConvertedEntryMode mode = ConvertedEntryMode.rate,
    String converted = '',
    TransactionDirection direction = TransactionDirection.debit,
  }) => notifier().add(
    direction: direction,
    amountText: amount,
    currency: currency,
    merchant: merchant,
    categoryId: categoryId == '' ? food : categoryId,
    date: date ?? DateTime(2026, 10, 18),
    convertedMode: mode,
    convertedText: converted,
  );

  Future<List<TransactionRow>> rows() => db.select(db.transactions).get();

  Matcher refused(bool Function(TransactionInputError e) test) =>
      throwsA(isA<TransactionInputError>().having(test, 'fields', isTrue));

  test('today() is the local date by the clock', () {
    expect(notifier().today(), DateTime(2026, 10, 18));
  });

  test('happy INR: Money(45000, INR), no converted, dated now', () async {
    await add();
    final row = (await rows()).single;
    expect(row.amountMinor, 45000);
    expect(row.currency, 'INR');
    expect(row.convertedAmountMinor, isNull);
    expect(row.occurredAt, now);
    expect(row.createdAt, now);
    expect(row.origin, 'manual');
    expect(row.status, 'manual');
    expect(row.sourceHash, isNull);
  });

  test('an earlier date keeps now\'s local time of day', () async {
    await add(date: DateTime(2026, 10, 15));
    final row = (await rows()).single;
    expect(row.occurredAt, localMs(ist, 2026, 10, 15, 14, 35));
    expect(row.createdAt, now);
  });

  test('zero, negative, junk or empty amounts save nothing', () async {
    for (final text in ['0', '-5', '1.2.3', '']) {
      await expectLater(
        add(amount: text),
        refused((e) => e.amount is InvalidAmountError),
        reason: '"$text"',
      );
    }
    expect(await rows(), isEmpty);
  });

  test('12.5 JPY throws TooManyDecimalsError', () async {
    await expectLater(
      add(amount: '12.5', currency: 'JPY', converted: '0.56'),
      refused((e) => e.amount is TooManyDecimalsError),
    );
    expect(await rows(), isEmpty);
  });

  test('a blank merchant throws EmptyMerchantError', () async {
    await expectLater(
      add(merchant: '   '),
      refused((e) => e.merchant is EmptyMerchantError),
    );
    expect(await rows(), isEmpty);
  });

  test('no category is refused', () async {
    await expectLater(add(categoryId: null), refused((e) => e.categoryMissing));
    expect(await rows(), isEmpty);
  });

  test('every refused field is reported at once', () async {
    await expectLater(
      add(amount: '', merchant: '', categoryId: null),
      refused(
        (e) =>
            e.amount != null &&
            e.merchant != null &&
            e.categoryMissing &&
            e.converted == null,
      ),
    );
  });

  test('USD by rate stores converted Money(83125, INR)', () async {
    await add(amount: '10', currency: 'USD', converted: '83.125');
    final row = (await rows()).single;
    expect(row.amountMinor, 1000);
    expect(row.currency, 'USD');
    expect(row.convertedAmountMinor, 83125);
    expect(row.convertedCurrency, 'INR');
  });

  test('USD by charged stores converted Money(83150, INR)', () async {
    await add(
      amount: '10',
      currency: 'USD',
      mode: ConvertedEntryMode.charged,
      converted: '831.50',
    );
    final row = (await rows()).single;
    expect(row.convertedAmountMinor, 83150);
    expect(row.convertedCurrency, 'INR');
  });

  test('an empty or zero rate saves nothing', () async {
    for (final rate in ['', '0']) {
      await expectLater(
        add(amount: '10', currency: 'USD', converted: rate),
        refused((e) => e.converted is InvalidRateError),
        reason: '"$rate"',
      );
    }
    await expectLater(
      add(
        amount: '10',
        currency: 'USD',
        mode: ConvertedEntryMode.charged,
        converted: '0',
      ),
      refused((e) => e.converted != null),
    );
    expect(await rows(), isEmpty);
  });

  test('a rate that rounds to 0 is refused', () async {
    await expectLater(
      add(amount: '0.01', currency: 'USD', converted: '0.1'),
      refused((e) => e.converted != null),
    );
  });

  test('the default currency ignores any converted text', () async {
    await add(converted: '83.125');
    expect((await rows()).single.convertedAmountMinor, isNull);
  });

  test('a drift failure throws DataError and saves nothing', () async {
    await failTransactionWrites(db);
    await expectLater(add(), throwsA(isA<DataError>()));
    expect(await rows(), isEmpty);
  });

  test(
    'recentTransactionsProvider gives the latest 5 with local times',
    () async {
      final sub = container.listen(recentTransactionsProvider, (_, _) {});
      addTearDown(sub.close);
      for (var day = 10; day <= 16; day++) {
        await add(merchant: 'm$day', date: DateTime(2026, 10, day));
      }
      await add(
        merchant: 'Acme',
        amount: '2000',
        direction: TransactionDirection.credit,
      );
      await pumpEventQueue();
      final items = container.read(recentTransactionsProvider).value!;
      expect(items, hasLength(kRecentTransactionLimit));
      expect(
        [for (final i in items) i.transaction.merchant],
        ['Acme', 'm16', 'm15', 'm14', 'm13'],
      );
      expect(items.first.transaction.amount, Money(200000, 'INR'));
      final local = items.first.localOccurredAt;
      expect(
        [local.year, local.month, local.day, local.hour, local.minute],
        [2026, 10, 18, 14, 35],
      );
    },
  );
}
