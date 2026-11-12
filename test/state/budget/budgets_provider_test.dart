import 'dart:async';

import 'package:budgetmane/data/db/app_database.dart';
import 'package:budgetmane/data/errors/budget_errors.dart';
import 'package:budgetmane/data/errors/data_error.dart';
import 'package:budgetmane/domain/budget/model/budget_card_data.dart';
import 'package:budgetmane/domain/budget/model/budget_view.dart';
import 'package:budgetmane/domain/budget/model/hp_band.dart';
import 'package:budgetmane/domain/errors/model/invalid_amount_error.dart';
import 'package:budgetmane/domain/errors/model/too_many_decimals_error.dart';
import 'package:budgetmane/domain/ledger/model/category.dart';
import 'package:budgetmane/domain/ledger/model/transaction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_direction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_origin.dart';
import 'package:budgetmane/domain/ledger/model/transaction_status.dart';
import 'package:budgetmane/domain/money/model/money.dart';
import 'package:budgetmane/state/budget/budget_repository_provider.dart';
import 'package:budgetmane/state/budget/budget_views_provider.dart';
import 'package:budgetmane/state/budget/budgets_provider.dart';
import 'package:budgetmane/state/categories/categories_provider.dart';
import 'package:budgetmane/state/clock_provider.dart';
import 'package:budgetmane/state/database_provider.dart';
import 'package:budgetmane/state/settings/settings_provider.dart';
import 'package:budgetmane/state/time_change_provider.dart';
import 'package:budgetmane/state/transactions/transactions_provider.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:flutter_test/flutter_test.dart';

import '../../support/fixed_clock.dart';
import '../../support/test_database.dart';

int istMs(int y, int m, int d, [int h = 0, int min = 0]) =>
    localMs(ist, y, m, d, h, min);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // 2026-10-20 09:00 IST: 12 local dates left in October.
  final now = istMs(2026, 10, 20, 9);
  late AppDatabase db;
  late MutableClock clock;
  late StreamController<void> timeChanges;
  late ProviderContainer container;
  late Map<String, String> ids;

  setUp(() async {
    db = openTestDatabase();
    clock = MutableClock(now, offsetAt: fixedZone(ist));
    timeChanges = StreamController<void>.broadcast();
    container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        clockProvider.overrideWithValue(clock),
        timeChangeProvider.overrideWithValue(timeChanges.stream),
      ],
    );
    await container.read(categoryRepositoryProvider).seedIfEmpty();
    await container.read(settingsProvider.notifier).load();
    ids = {for (final c in await db.select(db.categories).get()) c.slug: c.id};
  });

  tearDown(() async {
    container.dispose();
    await timeChanges.close();
    await db.close();
  });

  /// The first data value of [provider] that passes [where].
  Future<T> first<T>(
    ProviderListenable<AsyncValue<T>> provider, [
    bool Function(T)? where,
  ]) {
    final done = Completer<T>();
    final sub = container.listen<AsyncValue<T>>(provider, (_, next) {
      if (next.hasError && !done.isCompleted) {
        done.completeError(next.error!, next.stackTrace);
      }
      if (!next.hasValue || done.isCompleted) return;
      final value = next.requireValue;
      if (where == null || where(value)) done.complete(value);
    }, fireImmediately: true);
    return done.future
        .timeout(const Duration(seconds: 5))
        .whenComplete(sub.close);
  }

  Future<List<BudgetCardData>> cards([
    bool Function(List<BudgetCardData>)? where,
  ]) => first(budgetCardsProvider, where);

  BudgetsNotifier notifier() => container.read(budgetsProvider.notifier);

  /// When [create] starts budgets: early in October, so spends count.
  final startedAt = istMs(2026, 10, 1, 8);

  /// Creates a budget with the clock at [startedAt], then moves it back.
  Future<void> create(
    String slug,
    String amount, {
    String currency = 'INR',
    bool carry = false,
    int? on,
  }) async {
    final previous = clock.now;
    clock.now = on ?? startedAt;
    try {
      await notifier().create(
        categoryId: ids[slug],
        amountText: amount,
        currency: currency,
        carryPenalty: carry,
      );
    } finally {
      clock.now = previous;
    }
  }

  Future<void> spend(String slug, int amountMinor, {int? on}) => container
      .read(transactionRepositoryProvider)
      .restore(
        Transaction(
          id: 'tx-$slug-$amountMinor-${on ?? 0}',
          direction: TransactionDirection.debit,
          amount: Money(amountMinor, 'INR'),
          merchant: 'Shop',
          categoryId: ids[slug]!,
          occurredAt: on ?? istMs(2026, 10, 20, 8),
          createdAt: on ?? istMs(2026, 10, 20, 8),
          origin: TransactionOrigin.manual,
          status: TransactionStatus.manual,
        ),
      );

  group('BudgetsNotifier.create', () {
    test(
      'creates a budget in the chosen currency from the exact limit',
      () async {
        final budget = await notifier().create(
          categoryId: ids['food'],
          amountText: '8000.50',
          currency: 'INR',
          carryPenalty: true,
        );
        expect(budget.categoryId, ids['food']);
        expect(budget.currency, 'INR');
        expect(budget.carryPenalty, isTrue);
        expect(budget.startedAt, now);
        final limits = await db.select(db.budgetLimits).get();
        expect(limits.single.limitMinor, 800050);
        expect(limits.single.currency, 'INR');
      },
    );

    test('a JPY limit is parsed in yen', () async {
      await create('travel', '5000', currency: 'JPY');
      final limit = (await db.select(db.budgetLimits).get()).single;
      expect((limit.limitMinor, limit.currency), (5000, 'JPY'));
    });

    test(
      'no category and a bad limit are both listed; nothing is written',
      () async {
        await expectLater(
          notifier().create(
            categoryId: null,
            amountText: '',
            currency: 'INR',
            carryPenalty: false,
          ),
          throwsA(
            isA<BudgetInputError>()
                .having((e) => e.categoryMissing, 'categoryMissing', isTrue)
                .having((e) => e.limit, 'limit', isA<InvalidAmountError>()),
          ),
        );
        expect(await db.select(db.budgets).get(), isEmpty);
      },
    );

    for (final text in ['', '0', 'abc', '-5']) {
      test('limit "$text" is InvalidAmountError', () async {
        await expectLater(
          create('food', text),
          throwsA(
            isA<BudgetInputError>()
                .having((e) => e.categoryMissing, 'categoryMissing', isFalse)
                .having((e) => e.limit, 'limit', isA<InvalidAmountError>()),
          ),
        );
        expect(await db.select(db.budgets).get(), isEmpty);
      });
    }

    test('12.345 INR is TooManyDecimalsError', () async {
      await expectLater(
        create('food', '12.345'),
        throwsA(
          isA<BudgetInputError>().having(
            (e) => e.limit,
            'limit',
            isA<TooManyDecimalsError>(),
          ),
        ),
      );
      expect(await db.select(db.budgets).get(), isEmpty);
    });

    test(
      'a second active budget is a DataError of BudgetAlreadyActive',
      () async {
        await create('food', '8000');
        await expectLater(
          create('food', '100'),
          throwsA(
            isA<DataError>().having(
              (e) => e.cause,
              'cause',
              isA<BudgetAlreadyActive>(),
            ),
          ),
        );
        expect(await db.select(db.budgets).get(), hasLength(1));
      },
    );
  });

  group('BudgetsNotifier limit, reset and end', () {
    Future<String> foodBudget() async {
      await create('food', '8000');
      return (await db.select(db.budgets).get()).single.id;
    }

    test('parseLimit parses exactly in the currency', () {
      expect(notifier().parseLimit('9000', 'INR'), Money(900000, 'INR'));
      expect(notifier().parseLimit('900', 'JPY'), Money(900, 'JPY'));
    });

    for (final text in ['0', 'abc', '']) {
      test('parseLimit "$text" is BudgetInputError(InvalidAmountError)', () {
        expect(
          () => notifier().parseLimit(text, 'INR'),
          throwsA(
            isA<BudgetInputError>().having(
              (e) => e.limit,
              'limit',
              isA<InvalidAmountError>(),
            ),
          ),
        );
      });
    }

    test('parseLimit 12.345 INR is TooManyDecimalsError', () {
      expect(
        () => notifier().parseLimit('12.345', 'INR'),
        throwsA(
          isA<BudgetInputError>().having(
            (e) => e.limit,
            'limit',
            isA<TooManyDecimalsError>(),
          ),
        ),
      );
    });

    test('updateLimit inserts a new version from now', () async {
      final id = await foodBudget();
      final version = await notifier().updateLimit(id, Money(900000, 'INR'));
      expect(version.effectiveFrom, now);
      final limits = await db.select(db.budgetLimits).get();
      expect([for (final l in limits) l.limitMinor], [800000, 900000]);
    });

    test('updateLimit of 0 is BudgetInputError and writes nothing', () async {
      final id = await foodBudget();
      await expectLater(
        notifier().updateLimit(id, Money(0, 'INR')),
        throwsA(
          isA<BudgetInputError>().having(
            (e) => e.limit,
            'limit',
            isA<InvalidAmountError>(),
          ),
        ),
      );
      expect(await db.select(db.budgetLimits).get(), hasLength(1));
    });

    test('reset inserts a reset now', () async {
      final id = await foodBudget();
      final reset = await notifier().reset(id);
      expect(reset.at, now);
      final rows = await db.select(db.budgetResets).get();
      expect(rows.single.budgetId, id);
    });

    test(
      'end sets endedAt; later commands are DataError(BudgetEnded)',
      () async {
        final id = await foodBudget();
        final ended = await notifier().end(id);
        expect(ended.endedAt, now);
        expect((await db.select(db.budgets).get()).single.endedAt, now);
        for (final call in <Future<Object?> Function()>[
          () => notifier().reset(id),
          () => notifier().end(id),
          () => notifier().updateLimit(id, Money(100, 'INR')),
        ]) {
          await expectLater(
            call(),
            throwsA(
              isA<DataError>().having(
                (e) => e.cause,
                'cause',
                isA<BudgetEnded>(),
              ),
            ),
          );
        }
      },
    );
  });

  group('budgetableCategoriesProvider', () {
    test('offers unarchived categories without an active budget', () async {
      await create('food', '8000');
      await container
          .read(categoryRepositoryProvider)
          .archive(ids['shopping']!, now);
      final offered = await first<List<Category>>(
        budgetableCategoriesProvider,
        (list) => list.length == 7 && !list.any((c) => c.id == ids['shopping']),
      );
      final slugs = [for (final c in offered) c.slug];
      expect(slugs, isNot(contains('food')));
      expect(slugs, isNot(contains('shopping')));
      expect(slugs, containsAll(['groceries', 'travel', 'transfers']));
    });

    test('an ended budget frees its category again', () async {
      await create('food', '8000');
      await first<List<Category>>(
        budgetableCategoriesProvider,
        (list) => !list.any((c) => c.id == ids['food']),
      );
      final budget = (await db.select(db.budgets).get()).single;
      await container.read(budgetRepositoryProvider).end(budget.id);
      final offered = await first<List<Category>>(
        budgetableCategoriesProvider,
        (list) => list.any((c) => c.id == ids['food']),
      );
      expect(offered, hasLength(9));
    });

    test('is empty when every unarchived category has a budget', () async {
      for (final slug in ids.keys) {
        await create(slug, '100');
      }
      final offered = await first<List<Category>>(
        budgetableCategoriesProvider,
        (list) => list.isEmpty,
      );
      expect(offered, isEmpty);
    });
  });

  group('budgetedCategoryIdsProvider', () {
    test('holds the active budgets\' categories, never an ended one', () async {
      await create('travel', '5000');
      final ended = (await db.select(db.budgets).get()).single;
      await container.read(budgetRepositoryProvider).end(ended.id);
      await create('food', '8000');
      final budgeted = await first<Set<String>>(
        budgetedCategoryIdsProvider,
        (set) => set.contains(ids['food']),
      );
      expect(budgeted, {ids['food']});
    });
  });

  group('budgetCardsProvider', () {
    test(
      'Food 8000 with 4800 spent and Travel 5000 untouched (matrix)',
      () async {
        await create('travel', '5000');
        await create('food', '8000');
        await spend('food', 480000);

        final list = await cards(
          (l) =>
              l.length == 2 &&
              l.any((c) => c.view.netSpend?.amountMinor == 480000),
        );
        // Ordered by category name: "Food & dining" before "Travel".
        expect([for (final c in list) c.category.slug], ['food', 'travel']);

        final food = list[0];
        expect(food.view.hp, Money(320000, 'INR'));
        expect(food.view.maxHp, Money(800000, 'INR'));
        expect(food.view.hpRatio, closeTo(0.4, 1e-9));
        // The band rule puts exactly 0.4 in healthy (ratio >= 0.4).
        expect(food.band, HpBand.healthy);
        expect(food.daysLeft, 12);

        final travel = list[1];
        expect(travel.view.hp, Money(500000, 'INR'));
        expect(travel.band, HpBand.healthy);
        expect(travel.daysLeft, 12);
      },
    );

    test('a spend over 0.6 of the limit is low; over it is debt', () async {
      await create('food', '8000');
      await spend('food', 500000);
      var food = (await cards(
        (l) => l.single.view.netSpend?.amountMinor == 500000,
      )).single;
      expect(food.band, HpBand.low);

      await spend('food', 400000, on: istMs(2026, 10, 19, 8));
      food = (await cards((l) => l.single.view.netSpend?.amountMinor == 900000))
          .single;
      expect(food.view.hp, Money(-100000, 'INR'));
      expect(food.band, HpBand.debt);
    });

    test('a live debit updates the card (matrix: live update)', () async {
      await create('food', '8000');
      await cards((l) => l.single.view.hp == Money(800000, 'INR'));
      await spend('food', 45000);
      final food = (await cards(
        (l) => l.single.view.hp == Money(755000, 'INR'),
      )).single;
      expect(food.view.netSpend, Money(45000, 'INR'));
    });

    test('leaves out ended budgets', () async {
      await create('food', '8000');
      await create('travel', '5000');
      await cards((l) => l.length == 2);
      final food = (await db.select(db.budgets).get()).singleWhere(
        (b) => b.categoryId == ids['food'],
      );
      await container.read(budgetRepositoryProvider).end(food.id);
      final list = await cards((l) => l.length == 1);
      expect(list.single.category.slug, 'travel');
    });

    test('shows "Last day" data on the last local date', () async {
      clock.now = istMs(2026, 10, 31, 22);
      await create('food', '8000');
      final food = (await cards((l) => l.length == 1)).single;
      expect(food.daysLeft, 1);
    });

    test('is empty with no budgets', () async {
      expect(await cards(), isEmpty);
    });

    test(
      'keeps the card of an active budget whose category is archived',
      () async {
        await create('food', '8000');
        // The archive guard now refuses this, so write the legacy state
        // straight to the throwaway in-memory test database.
        await (db.update(db.categories)
              ..where((c) => c.id.equals(ids['food']!)))
            .write(CategoriesCompanion(archivedAt: Value(now)));
        final list = await cards(
          (l) => l.length == 1 && l.single.category.isArchived,
        );
        expect(list.single.category.slug, 'food');
      },
    );

    test('orders by name ignoring case: "coffee" before "Travel"', () async {
      final coffee = await container
          .read(categoryRepositoryProvider)
          .add(name: 'coffee', iconKey: 'coffee', colorToken: 'cat-rose');
      ids['coffee'] = coffee.id;
      await create('travel', '5000');
      await create('coffee', '1000');
      final list = await cards((l) => l.length == 2);
      expect([for (final c in list) c.category.name], ['coffee', 'Travel']);
    });

    test('a carry-on budget overspent last period has a shrunk bar', () async {
      await create('food', '8000', carry: true, on: istMs(2026, 9, 1, 8));
      // September: 9000 spent of 8000, so 1000 carries into October.
      await spend('food', 900000, on: istMs(2026, 9, 15, 12));
      final food = (await cards(
        (l) => l.length == 1 && (l.single.view.carried?.amountMinor ?? 0) > 0,
      )).single;
      expect(food.view.budget.carryPenalty, isTrue);
      expect(food.view.carried, Money(100000, 'INR'));
      expect(food.view.limit, Money(800000, 'INR'));
      expect(food.view.maxHp, Money(700000, 'INR'));
      expect(food.view.maxHp! < food.view.limit!, isTrue);
      expect(food.view.hp, Money(700000, 'INR'));
    });

    test('an erroring source makes the cards an error', () async {
      final failing = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(clock),
          timeChangeProvider.overrideWithValue(timeChanges.stream),
          budgetViewsProvider.overrideWithValue(
            AsyncError<List<BudgetView>>(StateError('boom'), StackTrace.empty),
          ),
        ],
      );
      addTearDown(failing.dispose);
      await failing.read(settingsProvider.notifier).load();
      final done = Completer<Object>();
      final sub = failing.listen<AsyncValue<List<BudgetCardData>>>(
        budgetCardsProvider,
        (_, next) {
          if (next.hasError && !done.isCompleted) done.complete(next.error!);
        },
        fireImmediately: true,
      );
      addTearDown(sub.close);
      expect(
        await done.future.timeout(const Duration(seconds: 5)),
        isA<StateError>(),
      );
    });
  });
}
