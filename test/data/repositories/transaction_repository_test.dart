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
      expect(t.createdAt, 2000);

      final row = await db.select(db.transactions).getSingle();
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
}
