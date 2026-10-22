import 'package:budgetmane/data/db/app_database.dart';
import 'package:budgetmane/data/errors/data_error.dart';
import 'package:budgetmane/domain/errors/model/empty_merchant_error.dart';
import 'package:budgetmane/domain/errors/model/invalid_amount_error.dart';
import 'package:budgetmane/domain/errors/model/invalid_rate_error.dart';
import 'package:budgetmane/domain/errors/model/too_many_decimals_error.dart';
import 'package:budgetmane/domain/ledger/model/transaction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_direction.dart';
import 'package:budgetmane/domain/ledger/model/period_totals.dart';
import 'package:budgetmane/domain/ledger/model/transaction_origin.dart';
import 'package:budgetmane/domain/ledger/model/transaction_status.dart';
import 'package:budgetmane/domain/money/model/money.dart';
import 'package:budgetmane/state/categories/categories_provider.dart';
import 'package:budgetmane/state/clock_provider.dart';
import 'package:budgetmane/state/database_provider.dart';
import 'package:budgetmane/state/budget/bar_changes_provider.dart';
import 'package:budgetmane/state/ledger/ledger_provider.dart';
import 'package:budgetmane/state/sms/paste_sms_command.dart';
import 'package:budgetmane/state/transactions/transactions_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../data/repositories/transaction_repository_test.dart'
    show failTransactionDeletes, failTransactionWrites;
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

  group('edit', () {
    /// Adds ₹450 at Swiggy on [date] and returns it as stored.
    Future<Transaction> stored({DateTime? date}) async {
      await add(date: date);
      return container
          .read(transactionRepositoryProvider)
          .watchRecent(1)
          .first
          .then((l) => l.single);
    }

    Future<Transaction> edit(
      Transaction original, {
      String amount = '450',
      String currency = 'INR',
      String merchant = 'Swiggy',
      String? categoryId = '',
      DateTime? date,
      ConvertedEntryMode mode = ConvertedEntryMode.rate,
      String converted = '',
      TransactionDirection direction = TransactionDirection.debit,
    }) => notifier().edit(
      original,
      direction: direction,
      amountText: amount,
      currency: currency,
      merchant: merchant,
      categoryId: categoryId == '' ? food : categoryId,
      date: date ?? DateTime(2026, 10, 18),
      convertedMode: mode,
      convertedText: converted,
    );

    test('₹450 → 500 keeps id, createdAt, origin and status', () async {
      final original = await stored();
      final edited = await edit(original, amount: '500');
      expect(edited.amount, Money(50000, 'INR'));
      final row = (await rows()).single;
      expect(row.id, original.id);
      expect(row.amountMinor, 50000);
      expect(row.createdAt, original.createdAt);
      expect(row.origin, 'manual');
      expect(row.status, 'manual');
      expect(row.sourceHash, isNull);
    });

    test('a blank merchant writes nothing', () async {
      final original = await stored();
      await expectLater(
        edit(original, merchant: '  ', amount: '999'),
        refused((e) => e.merchant is EmptyMerchantError),
      );
      expect((await rows()).single.amountMinor, 45000);
    });

    test('to USD at rate 83 stores converted Money(41500, INR)', () async {
      final original = await stored();
      await edit(original, amount: '5', currency: 'USD', converted: '83');
      final row = (await rows()).single;
      expect(row.amountMinor, 500);
      expect(row.currency, 'USD');
      expect(row.convertedAmountMinor, 41500);
      expect(row.convertedCurrency, 'INR');
    });

    test('to USD with an empty rate is refused', () async {
      final original = await stored();
      await expectLater(
        edit(original, amount: '5', currency: 'USD'),
        refused((e) => e.converted is InvalidRateError),
      );
      expect((await rows()).single.currency, 'INR');
    });

    test('an untouched date keeps occurredAt', () async {
      final original = await stored(date: DateTime(2026, 10, 15));
      expect(original.occurredAt, localMs(ist, 2026, 10, 15, 14, 35));
      final edited = await edit(
        original,
        amount: '500',
        date: DateTime(2026, 10, 15),
      );
      expect(edited.occurredAt, original.occurredAt);
      expect((await rows()).single.occurredAt, original.occurredAt);
    });

    test('another day is dated like add', () async {
      final original = await stored();
      await edit(original, date: DateTime(2026, 10, 12));
      expect(
        (await rows()).single.occurredAt,
        localMs(ist, 2026, 10, 12, 14, 35),
      );
    });

    test('a row deleted elsewhere throws DataError', () async {
      final original = await stored();
      await notifier().delete(original.id);
      await expectLater(
        edit(original, amount: '500'),
        throwsA(isA<DataError>()),
      );
      expect(await rows(), isEmpty);
    });
  });

  group('delete and restore', () {
    test('restore after delete gives back the identical row', () async {
      await add();
      final before = (await rows()).single;
      final deleted = await notifier().delete(before.id);
      expect(await rows(), isEmpty);
      await notifier().restore(deleted);
      expect((await rows()).single, before);
    });

    test('two deletes each restore their own row', () async {
      await add(merchant: 'A');
      await add(merchant: 'B');
      final all = await rows();
      final a = await notifier().delete(all[0].id);
      final b = await notifier().delete(all[1].id);
      await notifier().restore(b);
      expect([for (final r in await rows()) r.merchant], [b.merchant]);
      await notifier().restore(a);
      expect(await rows(), unorderedEquals(all));
    });

    test('a drift failure on delete throws DataError; the row stays', () async {
      await add();
      await failTransactionDeletes(db);
      await expectLater(
        notifier().delete((await rows()).single.id),
        throwsA(isA<DataError>()),
      );
      expect(await rows(), hasLength(1));
    });

    test('a failed restore throws DataError; the row stays gone', () async {
      await add();
      final deleted = await notifier().delete((await rows()).single.id);
      await failTransactionWrites(db);
      await expectLater(notifier().restore(deleted), throwsA(isA<DataError>()));
      expect(await rows(), isEmpty);
    });
  });

  group('review (Story 3.6)', () {
    const body =
        'Rs.250.00 debited from A/c XX4521 on 12-10-26 to VPA swiggy@icici. '
        'UPI Ref 628512341111.';

    /// Pastes [body] and returns the stored review row.
    Future<Transaction> pasted() async {
      expect(
        await container
            .read(pasteSmsCommandProvider.notifier)
            .paste(sender: 'VM-HDFCBK-T', body: body),
        PasteOutcome.added,
      );
      return (await container
              .read(transactionRepositoryProvider)
              .watchReview()
              .first)
          .single;
    }

    Future<String> status(String id) async =>
        (await rows()).singleWhere((r) => r.id == id).status;

    test('approve sets manual, marks the edit and the row counts', () async {
      final sub = container.listen(periodTotalsProvider, (_, _) {});
      addTearDown(sub.close);
      final t = await pasted();
      await pumpEventQueue();
      expect(sub.read().requireValue, PeriodTotals());

      await notifier().approve(t.id);
      expect(await status(t.id), 'manual');
      expect(container.read(userLedgerEditsProvider), contains(t.id));
      await pumpEventQueue();
      expect(
        sub.read().requireValue,
        PeriodTotals(debits: [Money(25000, 'INR')]),
      );
    });

    test(
      'ignore returns the prior row; restoreStatus puts back review',
      () async {
        final t = await pasted();
        final before = await notifier().ignore(t.id);
        expect(before.status, TransactionStatus.review);
        expect(await status(t.id), 'ignored');
        expect(container.read(userLedgerEditsProvider), contains(t.id));

        await notifier().restoreStatus(before);
        expect(await status(t.id), 'review');
      },
    );

    test('approve of an unknown id throws DataError', () async {
      await expectLater(notifier().approve('nope'), throwsA(isA<DataError>()));
    });

    test(
      'edit + Save on a review row stores the edit and approves it',
      () async {
        final t = await pasted();
        await notifier().edit(
          t,
          direction: t.direction,
          amountText: '250',
          currency: 'INR',
          merchant: 'Swiggy Instamart',
          categoryId: food,
          date: DateTime(2026, 10, 18),
        );
        final row = (await rows()).single;
        expect(row.merchant, 'Swiggy Instamart');
        expect(row.status, 'manual');
        expect(row.origin, 'paste');
      },
    );

    test('edit of an auto or manual row keeps its status', () async {
      final auto = Transaction(
        id: 'auto',
        direction: TransactionDirection.debit,
        amount: Money(9900, 'INR'),
        merchant: 'Uber',
        categoryId: food,
        occurredAt: now,
        createdAt: now,
        origin: TransactionOrigin.sms,
        status: TransactionStatus.auto,
        sourceHash: 'h',
      );
      await container.read(transactionRepositoryProvider).restore(auto);
      await notifier().edit(
        auto,
        direction: auto.direction,
        amountText: '100',
        currency: 'INR',
        merchant: 'Uber',
        categoryId: food,
        date: DateTime(2026, 10, 18),
      );
      expect(await status('auto'), 'auto');

      await add();
      final manual = (await rows()).singleWhere((r) => r.id != 'auto');
      final stored = await container
          .read(transactionRepositoryProvider)
          .watchAll()
          .first
          .then((l) => l.singleWhere((t) => t.id == manual.id));
      await notifier().edit(
        stored,
        direction: stored.direction,
        amountText: '500',
        currency: 'INR',
        merchant: 'Swiggy',
        categoryId: food,
        date: DateTime(2026, 10, 18),
      );
      expect(await status(manual.id), 'manual');
    });
  });
}
