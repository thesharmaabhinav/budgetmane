import 'package:budgetmane/data/db/app_database.dart';
import 'package:budgetmane/data/errors/data_error.dart';
import 'package:budgetmane/data/repositories/category_repository.dart';
import 'package:budgetmane/data/repositories/transaction_repository.dart';
import 'package:budgetmane/domain/errors/model/empty_merchant_error.dart';
import 'package:budgetmane/domain/errors/model/invalid_converted_amount_error.dart';
import 'package:budgetmane/domain/ledger/model/transaction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_direction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_origin.dart';
import 'package:budgetmane/domain/ledger/model/transaction_status.dart';
import 'package:budgetmane/domain/money/model/money.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uuid/uuid.dart';

import '../../support/test_database.dart';

/// Makes every write to `transactions` fail, on the throwaway test database.
Future<void> failTransactionWrites(AppDatabase db) => db.customStatement(
  'CREATE TEMP TRIGGER fail_transactions_insert BEFORE INSERT ON transactions '
  "BEGIN SELECT RAISE(ABORT, 'write refused'); END;",
);

/// Makes every delete from `transactions` fail.
Future<void> failTransactionDeletes(AppDatabase db) => db.customStatement(
  'CREATE TEMP TRIGGER fail_transactions_delete BEFORE DELETE ON transactions '
  "BEGIN SELECT RAISE(ABORT, 'delete refused'); END;",
);

/// Makes every update of `transactions` fail.
Future<void> failTransactionUpdates(AppDatabase db) => db.customStatement(
  'CREATE TEMP TRIGGER fail_transactions_update BEFORE UPDATE ON transactions '
  "BEGIN SELECT RAISE(ABORT, 'update refused'); END;",
);

final _v4 = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
);

void main() {
  late AppDatabase db;
  late TransactionRepository repository;
  late String food;

  setUp(() async {
    db = openTestDatabase();
    repository = TransactionRepository(db, const Uuid());
    await CategoryRepository(db, const Uuid()).seedIfEmpty();
    food = (await db.select(db.categories).get())
        .singleWhere((c) => c.slug == 'food')
        .id;
  });

  tearDown(() => db.close());

  Future<Transaction> add({
    Money? amount,
    Money? converted,
    String merchant = 'Swiggy',
    int occurredAt = 1000,
    int createdAt = 2000,
    String? categoryId,
    TransactionDirection direction = TransactionDirection.debit,
  }) => repository.addManual(
    direction: direction,
    amount: amount ?? Money(45000, 'INR'),
    converted: converted,
    merchant: merchant,
    categoryId: categoryId ?? food,
    occurredAt: occurredAt,
    createdAtUtcMs: createdAt,
  );

  group('addManual', () {
    test('stores a manual row and returns it', () async {
      final t = await add(merchant: '  Swiggy ');
      expect(t.id, matches(_v4));
      expect(t.merchant, 'Swiggy');
      expect(t.origin, TransactionOrigin.manual);
      expect(t.status, TransactionStatus.manual);
      expect(t.sourceHash, isNull);
      expect(t.capturedAt, isNull);
      expect(t.createdAt, 2000);

      final row = await db.select(db.transactions).getSingle();
      expect(row.capturedAt, isNull);
      expect(row.id, t.id);
      expect(row.direction, 'debit');
      expect(row.amountMinor, 45000);
      expect(row.currency, 'INR');
      expect(row.convertedAmountMinor, isNull);
      expect(row.convertedCurrency, isNull);
      expect(row.merchant, 'Swiggy');
      expect(row.categoryId, food);
      expect(row.occurredAt, 1000);
      expect(row.createdAt, 2000);
      expect(row.origin, 'manual');
      expect(row.status, 'manual');
      expect(row.sourceHash, isNull);
      expect(row.rawBody, isNull);
      expect(row.sender, isNull);
      expect(row.senderKey, isNull);
    });

    test('stores the converted amount, never a rate', () async {
      await add(amount: Money(1000, 'USD'), converted: Money(83125, 'INR'));
      final row = await db.select(db.transactions).getSingle();
      expect(row.amountMinor, 1000);
      expect(row.currency, 'USD');
      expect(row.convertedAmountMinor, 83125);
      expect(row.convertedCurrency, 'INR');
    });

    test('an invalid model is refused and nothing is written', () async {
      await expectLater(
        add(merchant: '  '),
        throwsA(isA<EmptyMerchantError>()),
      );
      await expectLater(
        add(converted: Money(100, 'INR')),
        throwsA(isA<InvalidConvertedAmountError>()),
      );
      expect(await db.select(db.transactions).get(), isEmpty);
    });

    test('an unknown category throws DataError', () async {
      await expectLater(add(categoryId: 'nope'), throwsA(isA<DataError>()));
      expect(await db.select(db.transactions).get(), isEmpty);
    });

    test('a drift failure throws DataError and saves nothing', () async {
      await failTransactionWrites(db);
      await expectLater(add(), throwsA(isA<DataError>()));
      expect(await db.select(db.transactions).get(), isEmpty);
    });
  });

  group('watchRecent', () {
    test('is empty for an empty ledger', () async {
      expect(await repository.watchRecent(5).first, isEmpty);
    });

    test(
      'newest occurredAt first, then newest createdAt, up to limit',
      () async {
        final a = await add(merchant: 'a', occurredAt: 100, createdAt: 1);
        final b = await add(merchant: 'b', occurredAt: 300, createdAt: 2);
        final c = await add(merchant: 'c', occurredAt: 200, createdAt: 3);
        final d = await add(merchant: 'd', occurredAt: 200, createdAt: 4);
        expect(await repository.watchRecent(10).first, [b, d, c, a]);
        expect(await repository.watchRecent(2).first, [b, d]);
      },
    );

    test('reads back the stored model, converted amount included', () async {
      final t = await add(
        amount: Money(1000, 'USD'),
        converted: Money(83150, 'INR'),
        direction: TransactionDirection.credit,
      );
      expect(await repository.watchRecent(5).first, [t]);
    });

    test('re-emits after an add', () async {
      final stream = repository.watchRecent(5);
      final seen = <int>[];
      final sub = stream.listen((list) => seen.add(list.length));
      await pumpEventQueue();
      await add();
      await pumpEventQueue();
      await sub.cancel();
      expect(seen, [0, 1]);
    });
  });

  group('watchAll', () {
    test('is empty for an empty ledger', () async {
      expect(await repository.watchAll().first, isEmpty);
    });

    test('every row, in the same order as watchRecent, no limit', () async {
      final a = await add(merchant: 'a', occurredAt: 100, createdAt: 1);
      final b = await add(merchant: 'b', occurredAt: 300, createdAt: 2);
      final c = await add(merchant: 'c', occurredAt: 200, createdAt: 3);
      final d = await add(merchant: 'd', occurredAt: 200, createdAt: 4);
      for (var i = 0; i < 6; i++) {
        await add(merchant: 'old$i', occurredAt: 10, createdAt: 10 + i);
      }
      final all = await repository.watchAll().first;
      expect(all, hasLength(10));
      expect(all.take(4), [b, d, c, a]);
      expect(all, await repository.watchRecent(100).first);
    });

    test('re-emits after a delete', () async {
      final t = await add();
      final seen = <int>[];
      final sub = repository.watchAll().listen((l) => seen.add(l.length));
      await pumpEventQueue();
      await repository.delete(t.id);
      await pumpEventQueue();
      await sub.cancel();
      expect(seen, [1, 0]);
    });
  });

  group('updateManual', () {
    test(
      'writes only the editable fields and returns the stored row',
      () async {
        final t = await add();
        final groceries = (await db.select(db.categories).get())
            .singleWhere((c) => c.slug == 'groceries')
            .id;
        final updated = await repository.updateManual(
          t.id,
          direction: TransactionDirection.credit,
          amount: Money(1000, 'USD'),
          converted: Money(83000, 'INR'),
          merchant: '  Acme ',
          categoryId: groceries,
          occurredAt: 1500,
        );
        expect(updated.id, t.id);
        expect(updated.createdAt, t.createdAt);
        expect(updated.origin, TransactionOrigin.manual);
        expect(updated.status, TransactionStatus.manual);
        expect(updated.merchant, 'Acme');
        expect(await repository.watchRecent(5).first, [updated]);

        final row = await db.select(db.transactions).getSingle();
        expect(row.direction, 'credit');
        expect(row.amountMinor, 1000);
        expect(row.currency, 'USD');
        expect(row.convertedAmountMinor, 83000);
        expect(row.convertedCurrency, 'INR');
        expect(row.categoryId, groceries);
        expect(row.occurredAt, 1500);
        expect(row.createdAt, 2000);
      },
    );

    test('clears a converted amount', () async {
      final t = await add(
        amount: Money(1000, 'USD'),
        converted: Money(83000, 'INR'),
      );
      await repository.updateManual(
        t.id,
        direction: t.direction,
        amount: Money(45000, 'INR'),
        merchant: t.merchant,
        categoryId: t.categoryId,
        occurredAt: t.occurredAt,
      );
      final row = await db.select(db.transactions).getSingle();
      expect(row.convertedAmountMinor, isNull);
      expect(row.convertedCurrency, isNull);
    });

    test('keeps the import fields of an imported row', () async {
      final imported = Transaction(
        id: 'sms-1',
        direction: TransactionDirection.debit,
        amount: Money(45000, 'INR'),
        merchant: 'Swiggy',
        categoryId: food,
        occurredAt: 1000,
        createdAt: 2000,
        capturedAt: 1500,
        origin: TransactionOrigin.sms,
        status: TransactionStatus.auto,
        sourceHash: 'hash',
        rawBody: 'body',
        sender: 'AX-HDFC',
        senderKey: 'hdfc',
      );
      await repository.restore(imported);
      final updated = await repository.updateManual(
        'sms-1',
        direction: TransactionDirection.debit,
        amount: Money(50000, 'INR'),
        merchant: 'Swiggy',
        categoryId: food,
        occurredAt: 1000,
      );
      expect(updated.amount, Money(50000, 'INR'));
      expect(updated.capturedAt, 1500);
      expect(updated.createdAt, 2000);
      expect(updated.origin, TransactionOrigin.sms);
      expect(updated.status, TransactionStatus.auto);
      expect(updated.sourceHash, 'hash');
      expect(updated.rawBody, 'body');
      expect(updated.sender, 'AX-HDFC');
      expect(updated.senderKey, 'hdfc');
      expect(await repository.watchRecent(5).first, [updated]);
      final stored = await db.select(db.transactions).getSingle();
      expect(stored.capturedAt, 1500);
      expect(stored.createdAt, 2000);
      expect(stored.origin, 'sms');
    });

    test('an invalid edit is refused and nothing is written', () async {
      final t = await add();
      await expectLater(
        repository.updateManual(
          t.id,
          direction: t.direction,
          amount: t.amount,
          merchant: '  ',
          categoryId: t.categoryId,
          occurredAt: t.occurredAt,
        ),
        throwsA(isA<EmptyMerchantError>()),
      );
      expect(await repository.watchRecent(5).first, [t]);
    });

    test('a missing row throws DataError', () async {
      await expectLater(
        repository.updateManual(
          'gone',
          direction: TransactionDirection.debit,
          amount: Money(100, 'INR'),
          merchant: 'x',
          categoryId: food,
          occurredAt: 1,
        ),
        throwsA(isA<DataError>()),
      );
      expect(await db.select(db.transactions).get(), isEmpty);
    });

    test('a drift failure throws DataError and changes nothing', () async {
      final t = await add();
      await failTransactionUpdates(db);
      await expectLater(
        repository.updateManual(
          t.id,
          direction: t.direction,
          amount: Money(50000, 'INR'),
          merchant: t.merchant,
          categoryId: t.categoryId,
          occurredAt: t.occurredAt,
        ),
        throwsA(isA<DataError>()),
      );
      expect(await repository.watchRecent(5).first, [t]);
    });
  });

  group('delete and restore', () {
    test('delete returns the full row and restore puts it back', () async {
      final t = await add(
        amount: Money(1000, 'USD'),
        converted: Money(83150, 'INR'),
      );
      final other = await add(merchant: 'Other', createdAt: 3000);
      final deleted = await repository.delete(t.id);
      expect(deleted, t);
      expect(await repository.watchRecent(5).first, [other]);

      await repository.restore(deleted);
      expect(await repository.watchRecent(5).first, [other, t]);
    });

    test('deleting a missing row throws DataError', () async {
      await expectLater(repository.delete('gone'), throwsA(isA<DataError>()));
    });

    test('a drift failure on delete throws DataError; the row stays', () async {
      final t = await add();
      await failTransactionDeletes(db);
      await expectLater(repository.delete(t.id), throwsA(isA<DataError>()));
      expect(await repository.watchRecent(5).first, [t]);
    });

    test('restoring a row that is still stored throws DataError', () async {
      final t = await add();
      await expectLater(repository.restore(t), throwsA(isA<DataError>()));
      expect(await repository.watchRecent(5).first, [t]);
    });
  });

  group('recategorize', () {
    late String shopping;

    setUp(() async {
      shopping = (await db.select(db.categories).get())
          .singleWhere((c) => c.slug == 'shopping')
          .id;
    });

    Future<Transaction> imported(
      String id,
      TransactionStatus status, {
      int occurredAt = 1000,
    }) async {
      final t = Transaction(
        id: id,
        direction: TransactionDirection.debit,
        amount: Money(45000, 'INR'),
        merchant: 'Groww',
        categoryId: food,
        occurredAt: occurredAt,
        createdAt: occurredAt,
        origin: TransactionOrigin.sms,
        status: status,
        sourceHash: 'hash-$id',
        rawBody: 'Rs.450 debited',
        sender: 'VM-HDFCBK-S',
        senderKey: 'HDFCBK',
      );
      await repository.restore(t);
      return t;
    }

    Future<String> categoryOf(String id) async => (await (db.select(
      db.transactions,
    )..where((t) => t.id.equals(id))).getSingle()).categoryId;

    test(
      'setCategory writes only categoryId and returns the row before',
      () async {
        final t = await imported('a', TransactionStatus.review);
        final before = await repository.setCategory('a', shopping);
        expect(before, t);
        final after = (await repository.watchAll().first).single;
        expect(after.categoryId, shopping);
        expect(after.status, TransactionStatus.review);
        expect(after.merchant, t.merchant);
        expect(after.sourceHash, t.sourceHash);
      },
    );

    test('setCategory on a missing row or category is a DataError', () async {
      await imported('a', TransactionStatus.review);
      await expectLater(
        repository.setCategory('nope', shopping),
        throwsA(isA<DataError>()),
      );
      await expectLater(
        repository.setCategory('a', 'nope'),
        throwsA(isA<DataError>()),
      );
      expect(await categoryOf('a'), food);
    });

    test('setCategoryForReview moves only the given review rows', () async {
      await imported('r1', TransactionStatus.review);
      await imported('r2', TransactionStatus.review);
      await imported('m', TransactionStatus.manual);
      await imported('auto', TransactionStatus.auto);
      await imported('ig', TransactionStatus.ignored);
      await imported('r3', TransactionStatus.review);
      expect(
        await repository.setCategoryForReview([
          'r1',
          'r2',
          'm',
          'auto',
          'ig',
          'nope',
        ], shopping),
        2,
      );
      expect(await categoryOf('r1'), shopping);
      expect(await categoryOf('r2'), shopping);
      for (final id in ['m', 'auto', 'ig', 'r3']) {
        expect(await categoryOf(id), food, reason: id);
      }
      expect(await repository.setCategoryForReview(const [], shopping), 0);
    });

    test('getReview reads the review rows newest first', () async {
      await imported('old', TransactionStatus.review, occurredAt: 1);
      await imported('new', TransactionStatus.review, occurredAt: 9);
      await imported('m', TransactionStatus.manual, occurredAt: 5);
      expect(
        [for (final t in await repository.getReview()) t.id],
        ['new', 'old'],
      );
    });
  });
}
