import 'package:budgetmane/data/db/app_database.dart';
import 'package:budgetmane/data/errors/category_errors.dart';
import 'package:budgetmane/data/errors/data_error.dart';
import 'package:budgetmane/data/repositories/category_repository.dart';
import 'package:budgetmane/domain/errors/model/category_errors.dart';
import 'package:budgetmane/domain/ledger/model/category.dart';
import 'package:budgetmane/domain/ledger/model/category_seed.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:uuid/uuid.dart';

import '../../support/test_database.dart';

/// Makes every insert, update and delete on `categories` fail, to simulate a
/// storage failure. Fault injection on the in-memory test database only.
Future<void> failCategoryWrites(AppDatabase db) async {
  for (final op in const ['INSERT', 'UPDATE', 'DELETE']) {
    await db.customStatement(
      'CREATE TEMP TRIGGER fail_categories_$op BEFORE $op ON categories '
      "BEGIN SELECT RAISE(ABORT, 'write refused'); END;",
    );
  }
}

/// Inserts a transaction that references [categoryId].
Future<void> insertTransaction(AppDatabase db, String categoryId) => db
    .into(db.transactions)
    .insert(
      TransactionsCompanion.insert(
        id: const Uuid().v4(),
        direction: 'debit',
        amountMinor: 45000,
        currency: 'INR',
        merchant: 'Cafe',
        categoryId: categoryId,
        occurredAt: 0,
        createdAt: 0,
        origin: 'manual',
        status: 'manual',
      ),
    );

/// Inserts a budget that references [categoryId], ended at [endedAt] when
/// given.
Future<void> insertBudget(AppDatabase db, String categoryId, {int? endedAt}) =>
    db
        .into(db.budgets)
        .insert(
          BudgetsCompanion.insert(
            id: const Uuid().v4(),
            categoryId: categoryId,
            currency: 'INR',
            carryPenalty: false,
            startedAt: 0,
            endedAt: Value(endedAt),
          ),
        );

Matcher refused(CategoryRemovalReason reason) => throwsA(
  isA<CategoryRemovalRefusedError>().having((e) => e.reason, 'reason', reason),
);

void main() {
  late AppDatabase db;
  late CategoryRepository repository;

  setUp(() {
    db = openTestDatabase();
    repository = CategoryRepository(db, const Uuid());
  });
  tearDown(() => db.close());

  Future<List<Category>> all() => repository.watchAll().first;
  Future<Category> bySlug(String slug) async =>
      (await all()).singleWhere((c) => c.slug == slug);
  Future<Category> plain(String name) =>
      repository.add(name: name, iconKey: 'house', colorToken: 'cat-rose');

  group('seedIfEmpty', () {
    test(
      'an empty table gets the eight seeds (matrix: first launch)',
      () async {
        await repository.seedIfEmpty();
        final rows = await db.select(db.categories).get();
        expect(rows, hasLength(8));
        for (final seed in kCategorySeeds) {
          final row = rows.singleWhere((r) => r.slug == seed.slug);
          expect(row.name, seed.name);
          expect(row.iconKey, seed.iconKey);
          expect(row.colorToken, seed.colorToken);
          expect(row.archivedAt, isNull);
          expect(Uuid.isValidUUID(fromString: row.id), isTrue);
        }
        expect(rows.map((r) => r.id).toSet(), hasLength(8));
      },
    );

    test('a second run inserts nothing (matrix: relaunch)', () async {
      await repository.seedIfEmpty();
      await repository.seedIfEmpty();
      expect(await db.select(db.categories).get(), hasLength(8));
    });

    test('a table with any rows gets nothing', () async {
      await plain('Only');
      await repository.seedIfEmpty();
      expect(await db.select(db.categories).get(), hasLength(1));
    });

    test('a drift failure throws DataError', () async {
      await failCategoryWrites(db);
      await expectLater(repository.seedIfEmpty(), throwsA(isA<DataError>()));
      expect(await db.select(db.categories).get(), isEmpty);
    });
  });

  test('watchAll sorts by name ignoring case', () async {
    await plain('beta');
    await plain('Alpha');
    await plain('Gamma');
    expect([for (final c in await all()) c.name], ['Alpha', 'beta', 'Gamma']);
  });

  group('add', () {
    setUp(() => repository.seedIfEmpty());

    test('trims the name and derives the slug', () async {
      final c = await repository.add(
        name: '  Coffee ',
        iconKey: 'coffee',
        colorToken: 'cat-rose',
      );
      expect(c.name, 'Coffee');
      expect(c.slug, 'coffee');
      expect(await bySlug('coffee'), c);
    });

    test('a clashing slug gets -2 then -3 (matrix: slug clash)', () async {
      // "Food" differs from the seed name "Food & dining"; its slug clashes.
      expect((await plain('Food')).slug, 'food-2');
      expect((await plain('Food!')).slug, 'food-3');
    });

    test('a non-ASCII name gets category, then category-2', () async {
      expect((await plain('खाना')).slug, 'category');
      expect((await plain('भोजन')).slug, 'category-2');
    });

    test('a blank name saves nothing (matrix: empty name)', () async {
      await expectLater(plain('   '), throwsA(isA<EmptyCategoryNameError>()));
      expect(await all(), hasLength(8));
    });

    test('a duplicate name saves nothing, archived ones included', () async {
      await expectLater(
        plain('GROCERIES'),
        throwsA(isA<DuplicateCategoryNameError>()),
      );
      await repository.archive((await bySlug('shopping')).id, 1);
      await expectLater(
        plain('shopping'),
        throwsA(isA<DuplicateCategoryNameError>()),
      );
      expect(await all(), hasLength(8));
    });

    test('a slug held by an archived category is not reused', () async {
      final coffee = await plain('Coffee');
      await repository.archive(coffee.id, 1);
      await repository.update(
        coffee.id,
        name: 'Old coffee',
        iconKey: 'coffee',
        colorToken: 'cat-rose',
      );
      expect((await plain('Coffee')).slug, 'coffee-2');
    });

    test('a drift failure throws DataError and saves nothing', () async {
      await failCategoryWrites(db);
      await expectLater(plain('Coffee'), throwsA(isA<DataError>()));
      expect(await all(), hasLength(8));
    });
  });

  group('update', () {
    setUp(() => repository.seedIfEmpty());

    test('a rename keeps the slug', () async {
      final travel = await bySlug('travel');
      final renamed = await repository.update(
        travel.id,
        name: 'Trips',
        iconKey: 'bus',
        colorToken: 'cat-cyan',
      );
      expect(renamed.slug, 'travel');
      expect(renamed.name, 'Trips');
      expect(renamed.iconKey, 'bus');
      expect(renamed.colorToken, 'cat-cyan');
      expect(await bySlug('travel'), renamed);
    });

    test('renaming to its own name in another case is allowed', () async {
      final travel = await bySlug('travel');
      final c = await repository.update(
        travel.id,
        name: 'TRAVEL',
        iconKey: travel.iconKey,
        colorToken: travel.colorToken,
      );
      expect(c.name, 'TRAVEL');
    });

    test('a duplicate name saves nothing (matrix: duplicate name)', () async {
      final travel = await bySlug('travel');
      await expectLater(
        repository.update(
          travel.id,
          name: 'groceries',
          iconKey: travel.iconKey,
          colorToken: travel.colorToken,
        ),
        throwsA(isA<DuplicateCategoryNameError>()),
      );
      expect(await bySlug('travel'), travel);
    });

    test('a blank name saves nothing', () async {
      final travel = await bySlug('travel');
      await expectLater(
        repository.update(
          travel.id,
          name: ' ',
          iconKey: 'bus',
          colorToken: 'cat-cyan',
        ),
        throwsA(isA<EmptyCategoryNameError>()),
      );
      expect(await bySlug('travel'), travel);
    });

    test('an unknown id throws DataError(CategoryNotFound)', () async {
      await expectLater(
        repository.update('nope', name: 'X', iconKey: 'bus', colorToken: 'x'),
        throwsA(
          isA<DataError>().having(
            (e) => e.cause,
            'cause',
            isA<CategoryNotFound>(),
          ),
        ),
      );
    });

    test('a drift failure throws DataError and keeps the row', () async {
      final travel = await bySlug('travel');
      await failCategoryWrites(db);
      await expectLater(
        repository.update(
          travel.id,
          name: 'Trips',
          iconKey: 'bus',
          colorToken: 'cat-cyan',
        ),
        throwsA(isA<DataError>()),
      );
      expect(await bySlug('travel'), travel);
    });
  });

  // The table is not seeded here, so no transfers row keeps one active.
  test(
    'the last unarchived category is refused (matrix: archive last)',
    () async {
      final repo = repository;
      final a = await repo.add(name: 'A', iconKey: 'house', colorToken: 'x');
      final b = await repo.add(name: 'B', iconKey: 'house', colorToken: 'x');
      await repo.archive(a.id, 1);
      await expectLater(
        repo.archive(b.id, 2),
        refused(CategoryRemovalReason.lastActive),
      );
      await expectLater(
        repo.delete(b.id),
        refused(CategoryRemovalReason.lastActive),
      );
      final rows = await db.select(db.categories).get();
      expect(rows, hasLength(2));
      expect(rows.singleWhere((r) => r.id == b.id).archivedAt, isNull);
    },
  );

  group('archive and restore', () {
    setUp(() => repository.seedIfEmpty());

    test(
      'archive sets archivedAt and keeps the row; restore clears it',
      () async {
        final shopping = await bySlug('shopping');
        await repository.archive(shopping.id, 1234);
        expect((await bySlug('shopping')).archivedAt, 1234);

        await repository.archive(shopping.id, 9999);
        expect(
          (await bySlug('shopping')).archivedAt,
          1234,
          reason: 'archiving again keeps the first time',
        );

        await repository.restore(shopping.id);
        expect((await bySlug('shopping')).archivedAt, isNull);
      },
    );

    test('transfers is refused (matrix: archive transfers)', () async {
      final transfers = await bySlug('transfers');
      await expectLater(
        repository.archive(transfers.id, 1),
        refused(CategoryRemovalReason.transfers),
      );
      expect((await bySlug('transfers')).archivedAt, isNull);
    });

    test('an active budget refuses it with DataError(CategoryHasActiveBudget) '
        '(matrix: archive refused)', () async {
      final food = await bySlug('food');
      await insertBudget(db, food.id);
      await expectLater(
        repository.archive(food.id, 1),
        throwsA(
          isA<DataError>().having(
            (e) => e.cause,
            'cause',
            isA<CategoryHasActiveBudget>().having((c) => c.id, 'id', food.id),
          ),
        ),
      );
      expect((await bySlug('food')).archivedAt, isNull);
    });

    test('an ended budget allows it (matrix: archive after end)', () async {
      final food = await bySlug('food');
      await insertBudget(db, food.id, endedAt: 10);
      await repository.archive(food.id, 1234);
      expect((await bySlug('food')).archivedAt, 1234);
    });

    test('an already archived category returns early even with an active '
        'budget', () async {
      final food = await bySlug('food');
      await repository.archive(food.id, 1234);
      await insertBudget(db, food.id);
      await repository.archive(food.id, 9999);
      expect((await bySlug('food')).archivedAt, 1234);
    });

    test('a drift failure throws DataError and keeps the state', () async {
      final shopping = await bySlug('shopping');
      await failCategoryWrites(db);
      await expectLater(
        repository.archive(shopping.id, 1),
        throwsA(isA<DataError>()),
      );
      expect((await bySlug('shopping')).archivedAt, isNull);
    });
  });

  group('delete', () {
    setUp(() => repository.seedIfEmpty());

    test('an unreferenced category is deletable and goes', () async {
      final coffee = await plain('Coffee');
      expect(await repository.deletableIds(), contains(coffee.id));
      await repository.delete(coffee.id);
      expect((await all()).map((c) => c.id), isNot(contains(coffee.id)));
    });

    test(
      'a category used by a transaction or budget is kept (matrix)',
      () async {
        final food = await bySlug('food');
        final bills = await bySlug('bills');
        await insertTransaction(db, food.id);
        await insertBudget(db, bills.id);

        final ids = await repository.deletableIds();
        expect(ids, isNot(contains(food.id)));
        expect(ids, isNot(contains(bills.id)));
        expect(ids, contains((await bySlug('travel')).id));

        for (final c in [food, bills]) {
          await expectLater(
            repository.delete(c.id),
            throwsA(
              isA<DataError>().having(
                (e) => e.cause,
                'cause',
                isA<CategoryInUse>().having((e) => e.id, 'id', c.id),
              ),
            ),
          );
        }
        expect(await all(), hasLength(8));
      },
    );

    test('transfers is refused even though it is unreferenced', () async {
      final transfers = await bySlug('transfers');
      expect(await repository.deletableIds(), contains(transfers.id));
      await expectLater(
        repository.delete(transfers.id),
        refused(CategoryRemovalReason.transfers),
      );
      expect(await all(), hasLength(8));
    });

    for (final (name, reference) in [
      ('transaction', insertTransaction),
      ('budget', insertBudget),
    ]) {
      test('watchDeletableIds re-emits after a $name insert', () async {
        final food = await bySlug('food');
        final stream = repository.watchDeletableIds();
        final emitted = expectLater(
          stream,
          emitsInOrder([contains(food.id), isNot(contains(food.id))]),
        );
        await pumpEventQueue();
        await reference(db, food.id);
        await emitted;
      });
    }

    test('a drift failure throws DataError and keeps the row', () async {
      final coffee = await plain('Coffee');
      await failCategoryWrites(db);
      await expectLater(
        repository.delete(coffee.id),
        throwsA(isA<DataError>()),
      );
      expect((await all()).map((c) => c.id), contains(coffee.id));
    });
  });
}
