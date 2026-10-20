import 'dart:async';

import 'package:budgetmane/data/db/app_database.dart';
import 'package:budgetmane/data/errors/data_error.dart';
import 'package:budgetmane/domain/errors/model/category_errors.dart';
import 'package:budgetmane/domain/ledger/model/category.dart';
import 'package:budgetmane/state/categories/categories_provider.dart';
import 'package:budgetmane/state/clock_provider.dart';
import 'package:budgetmane/state/database_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:flutter_test/flutter_test.dart';

import '../../data/repositories/category_repository_test.dart'
    show failCategoryWrites, insertBudget, insertTransaction;
import '../../support/fixed_clock.dart';
import '../../support/test_database.dart';

/// The first value of [provider] in [c] that satisfies [until].
Future<T> settle<T>(
  ProviderContainer c,
  ProviderListenable<AsyncValue<T>> provider, [
  bool Function(T value)? until,
]) {
  final done = Completer<T>();
  final sub = c.listen<AsyncValue<T>>(provider, (_, next) {
    final value = next.value;
    if (next.hasValue &&
        !done.isCompleted &&
        (until?.call(value as T) ?? true)) {
      done.complete(value as T);
    }
  }, fireImmediately: true);
  return done.future
      .timeout(const Duration(seconds: 5))
      .whenComplete(sub.close);
}

void main() {
  const now = 1760000000000;
  late AppDatabase db;
  late ProviderContainer c;

  setUp(() async {
    db = openTestDatabase();
    c = ProviderContainer.test(
      overrides: [
        databaseProvider.overrideWithValue(db),
        clockProvider.overrideWithValue(FixedClock(now)),
      ],
    );
    await c.read(categoryRepositoryProvider).seedIfEmpty();
  });
  tearDown(() => db.close());

  CategoriesNotifier notifier() => c.read(categoriesProvider.notifier);
  Future<List<Category>> all([bool Function(List<Category>)? until]) =>
      settle(c, categoriesProvider, until);
  Future<List<Category>> active([bool Function(List<Category>)? until]) =>
      settle(c, activeCategoriesProvider, until);
  Future<Category> bySlug(String slug) async =>
      (await all()).singleWhere((x) => x.slug == slug);
  bool hasSlug(List<Category> list, String slug) =>
      list.any((x) => x.slug == slug);

  test('SystemClock reads the device clock', () {
    const clock = SystemClock();
    final before = DateTime.now().millisecondsSinceEpoch;
    expect(clock.nowUtcMs(), greaterThanOrEqualTo(before));
    expect(
      clock.localOffsetAt(before),
      DateTime.fromMillisecondsSinceEpoch(before).timeZoneOffset,
    );
  });

  test('categoriesProvider streams the eight seeds', () async {
    expect(await all(), hasLength(8));
    expect(await active(), hasLength(8));
  });

  test('add lists the category and puts it in activeCategories', () async {
    final coffee = await notifier().add(
      name: 'Coffee',
      iconKey: 'coffee',
      colorToken: 'cat-rose',
    );
    expect(coffee.slug, 'coffee');
    final list = await active((l) => hasSlug(l, 'coffee'));
    expect(list.singleWhere((x) => x.slug == 'coffee'), coffee);
  });

  test('a clashing name gets food-2, then food-3 (matrix)', () async {
    expect(
      (await notifier().add(name: 'Food', iconKey: 'x', colorToken: 'x')).slug,
      'food-2',
    );
    expect(
      (await notifier().add(name: 'Food!', iconKey: 'x', colorToken: 'x')).slug,
      'food-3',
    );
  });

  test('a non-ASCII name gets category, then category-2 (matrix)', () async {
    expect(
      (await notifier().add(name: 'खाना', iconKey: 'x', colorToken: 'x')).slug,
      'category',
    );
    expect(
      (await notifier().add(name: 'भोजन', iconKey: 'x', colorToken: 'x')).slug,
      'category-2',
    );
  });

  test('rename keeps the slug', () async {
    final travel = await bySlug('travel');
    await notifier().rename(
      travel.id,
      name: 'Trips',
      iconKey: travel.iconKey,
      colorToken: travel.colorToken,
    );
    final list = await all((l) => l.any((x) => x.name == 'Trips'));
    expect(list.singleWhere((x) => x.name == 'Trips').slug, 'travel');
  });

  test('empty and duplicate names throw and save nothing (matrix)', () async {
    final travel = await bySlug('travel');
    await expectLater(
      notifier().add(name: '   ', iconKey: 'x', colorToken: 'x'),
      throwsA(isA<EmptyCategoryNameError>()),
    );
    await expectLater(
      notifier().rename(
        travel.id,
        name: 'groceries',
        iconKey: 'x',
        colorToken: 'x',
      ),
      throwsA(isA<DuplicateCategoryNameError>()),
    );
    expect(await all(), hasLength(8));
    expect(await bySlug('travel'), travel);
  });

  test('archive uses the clock; restore brings it back', () async {
    final shopping = await bySlug('shopping');
    await notifier().archive(shopping.id);
    final afterArchive = await active((l) => !hasSlug(l, 'shopping'));
    expect(afterArchive, hasLength(7));
    final archived = (await all()).singleWhere((x) => x.slug == 'shopping');
    expect(archived.archivedAt, now);

    await notifier().restore(shopping.id);
    final afterRestore = await active((l) => hasSlug(l, 'shopping'));
    expect(afterRestore, hasLength(8));
  });

  test('archiving transfers is refused (matrix)', () async {
    final transfers = await bySlug('transfers');
    await expectLater(
      notifier().archive(transfers.id),
      throwsA(
        isA<CategoryRemovalRefusedError>().having(
          (e) => e.reason,
          'reason',
          CategoryRemovalReason.transfers,
        ),
      ),
    );
    expect(await active(), hasLength(8));
  });

  test('archiving a category with an active budget throws '
      'CategoryHasBudgetError (matrix: archive refused)', () async {
    final food = await bySlug('food');
    await insertBudget(db, food.id);
    await expectLater(
      notifier().archive(food.id),
      throwsA(
        isA<CategoryHasBudgetError>().having(
          (e) => e.categoryId,
          'categoryId',
          food.id,
        ),
      ),
    );
    expect((await bySlug('food')).archivedAt, isNull);
  });

  test('archiving a category whose budget ended succeeds', () async {
    final food = await bySlug('food');
    await insertBudget(db, food.id, endedAt: 10);
    await notifier().archive(food.id);
    final archived = await all(
      (l) => l.singleWhere((x) => x.id == food.id).isArchived,
    );
    expect(archived.singleWhere((x) => x.id == food.id).archivedAt, now);
  });

  test('archiving the last active category is refused (matrix)', () async {
    // Seeded data always keeps transfers active, so empty the table first.
    // Fixture setup on the throwaway in-memory test database only.
    await db.delete(db.categories).go();
    final only = await notifier().add(
      name: 'Only',
      iconKey: 'x',
      colorToken: 'x',
    );
    await expectLater(
      notifier().archive(only.id),
      throwsA(
        isA<CategoryRemovalRefusedError>().having(
          (e) => e.reason,
          'reason',
          CategoryRemovalReason.lastActive,
        ),
      ),
    );
  });

  test('deletableCategoryIds excludes used ones and transfers', () async {
    final food = await bySlug('food');
    final travel = await bySlug('travel');
    final transfers = await bySlug('transfers');
    await insertTransaction(db, food.id);
    final ids = await settle<Set<String>>(
      c,
      deletableCategoryIdsProvider,
      (ids) => !ids.contains(food.id),
    );
    expect(ids, contains(travel.id));
    expect(ids, isNot(contains(transfers.id)));
    expect(ids, hasLength(6));
  });

  test('deleting a used category throws DataError and keeps it', () async {
    final food = await bySlug('food');
    await insertTransaction(db, food.id);
    await expectLater(notifier().delete(food.id), throwsA(isA<DataError>()));
    expect(await all(), hasLength(8));
  });

  test('delete removes an unused category', () async {
    final coffee = await notifier().add(
      name: 'Coffee',
      iconKey: 'coffee',
      colorToken: 'cat-rose',
    );
    await notifier().delete(coffee.id);
    final list = await all((l) => !hasSlug(l, 'coffee'));
    expect(list, hasLength(8));
  });

  test('a drift failure throws DataError; the state is unchanged', () async {
    final before = await all();
    await failCategoryWrites(db);
    await expectLater(
      notifier().add(name: 'Coffee', iconKey: 'x', colorToken: 'x'),
      throwsA(isA<DataError>()),
    );
    await expectLater(
      notifier().archive(before.first.id),
      throwsA(isA<DataError>()),
    );
    await pumpEventQueue();
    expect(c.read(categoriesProvider).value, before);
  });
}
