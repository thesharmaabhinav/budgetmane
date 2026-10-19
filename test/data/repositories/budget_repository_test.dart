import 'package:budgetmane/data/db/app_database.dart';
import 'package:budgetmane/data/errors/budget_errors.dart';
import 'package:budgetmane/data/errors/category_errors.dart';
import 'package:budgetmane/data/errors/data_error.dart';
import 'package:budgetmane/data/repositories/budget_repository.dart';
import 'package:budgetmane/domain/budget/model/budget.dart';
import 'package:budgetmane/domain/budget/model/budget_limit.dart';
import 'package:budgetmane/domain/budget/model/budget_reset.dart';
import 'package:budgetmane/domain/errors/model/currency_mismatch_error.dart';
import 'package:budgetmane/domain/errors/model/invalid_amount_error.dart';
import 'package:budgetmane/domain/money/model/money.dart';
import 'package:budgetmane/domain/time/model/clock.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart' show SqliteException;
import 'package:flutter_test/flutter_test.dart';
import 'package:uuid/data.dart';
import 'package:uuid/uuid.dart';

import '../../support/test_database.dart';

/// A [Clock] whose "now" a test can move.
class _MutableClock implements Clock {
  _MutableClock(this.now);

  int now;

  @override
  int nowUtcMs() => now;

  @override
  Duration localOffsetAt(int utcMs) => Duration.zero;
}

/// A [Uuid] whose `v4` hands out [ids] in order, so a test controls how
/// budget ids sort against insertion order.
class _QueuedUuid extends Uuid {
  _QueuedUuid(this.ids);

  final List<String> ids;

  @override
  String v4({Map<String, dynamic>? options, V4Options? config}) =>
      ids.removeAt(0);
}

/// Makes every insert on [table] fail, to simulate a storage failure. Fault
/// injection on the in-memory test database only.
Future<void> failInserts(AppDatabase db, String table) => db.customStatement(
  'CREATE TEMP TRIGGER fail_${table}_insert BEFORE INSERT ON $table '
  "BEGIN SELECT RAISE(ABORT, 'write refused'); END;",
);

Matcher dataError<T>() =>
    throwsA(isA<DataError>().having((e) => e.cause, 'cause', isA<T>()));

const t0 = 1_000_000;
const t1 = 2_000_000;
const t2 = 3_000_000;

void main() {
  late AppDatabase db;
  late _MutableClock clock;
  late BudgetRepository repository;
  late String food;

  Future<String> addCategory(String slug, {int? archivedAt}) async {
    final id = const Uuid().v4();
    await db
        .into(db.categories)
        .insert(
          CategoriesCompanion.insert(
            id: id,
            name: slug,
            iconKey: 'house',
            colorToken: 'cat-rose',
            slug: slug,
            archivedAt: Value(archivedAt),
          ),
        );
    return id;
  }

  setUp(() async {
    db = openTestDatabase();
    clock = _MutableClock(t0);
    repository = BudgetRepository(db, const Uuid(), clock);
    food = await addCategory('food');
  });
  tearDown(() => db.close());

  Future<List<BudgetRow>> budgetRows() => db.select(db.budgets).get();
  Future<List<BudgetLimitRow>> limitRows() => db.select(db.budgetLimits).get();
  Future<List<BudgetResetRow>> resetRows() => db.select(db.budgetResets).get();

  Future<Budget> createFood({int amount = 800000, String currency = 'INR'}) =>
      repository.create(
        categoryId: food,
        limit: Money(amount, currency),
        carryPenalty: false,
      );

  group('create', () {
    test(
      'writes the budget and its first limit at now (matrix: create)',
      () async {
        final budget = await createFood();
        expect(budget.categoryId, food);
        expect(budget.currency, 'INR');
        expect(budget.carryPenalty, isFalse);
        expect(budget.startedAt, t0);
        expect(budget.endedAt, isNull);
        expect(Uuid.isValidUUID(fromString: budget.id), isTrue);

        expect(await repository.watchBudgets().first, [budget]);
        expect(await repository.watchLimits().first, [
          BudgetLimit(
            budgetId: budget.id,
            limit: Money(800000, 'INR'),
            effectiveFrom: t0,
            budgetCurrency: 'INR',
          ),
        ]);
        expect(await repository.watchResets().first, isEmpty);
      },
    );

    test('a second active budget is refused (matrix)', () async {
      await createFood();
      clock.now = t1;
      await expectLater(createFood(), dataError<BudgetAlreadyActive>());
      expect(await budgetRows(), hasLength(1));
      expect(await limitRows(), hasLength(1));
    });

    test('an unknown category is refused (matrix)', () async {
      await expectLater(
        repository.create(
          categoryId: 'missing',
          limit: Money(100, 'INR'),
          carryPenalty: false,
        ),
        dataError<CategoryNotFound>(),
      );
      expect(await budgetRows(), isEmpty);
      expect(await limitRows(), isEmpty);
    });

    test('an archived category is refused (matrix)', () async {
      final old = await addCategory('old', archivedAt: 5);
      await expectLater(
        repository.create(
          categoryId: old,
          limit: Money(100, 'INR'),
          carryPenalty: true,
        ),
        dataError<CategoryArchived>(),
      );
      expect(await budgetRows(), isEmpty);
    });

    test('a limit at or below 0 is refused (matrix: invalid limit)', () async {
      await expectLater(
        createFood(amount: 0),
        throwsA(isA<InvalidAmountError>()),
      );
      await expectLater(
        createFood(amount: -1),
        throwsA(isA<InvalidAmountError>()),
      );
      expect(await budgetRows(), isEmpty);
      expect(await limitRows(), isEmpty);
    });

    test('a failed limit insert leaves no budget row (atomicity)', () async {
      await failInserts(db, 'budget_limits');
      await expectLater(createFood(), throwsA(isA<DataError>()));
      expect(await budgetRows(), isEmpty);
      expect(await limitRows(), isEmpty);
    });
  });

  group('updateLimit', () {
    test('adds a version at now and keeps earlier ones (matrix)', () async {
      final budget = await createFood();
      clock.now = t1;
      final version = await repository.updateLimit(
        budget.id,
        Money(500000, 'INR'),
      );
      expect(version.effectiveFrom, t1);
      expect(version.limit, Money(500000, 'INR'));
      final limits = await repository.watchLimits().first;
      expect([for (final l in limits) l.limit.amountMinor], [800000, 500000]);
      expect([for (final l in limits) l.effectiveFrom], [t0, t1]);
    });

    test('a limit at or below 0 is refused (matrix: invalid limit)', () async {
      final budget = await createFood();
      clock.now = t1;
      await expectLater(
        repository.updateLimit(budget.id, Money(0, 'INR')),
        throwsA(isA<InvalidAmountError>()),
      );
      expect(await limitRows(), hasLength(1));
    });

    test('another currency is refused (matrix: wrong currency)', () async {
      final budget = await createFood();
      clock.now = t1;
      await expectLater(
        repository.updateLimit(budget.id, Money(100, 'USD')),
        throwsA(isA<CurrencyMismatchError>()),
      );
      expect(await limitRows(), hasLength(1));
    });

    test('a second version at the same ms keeps the first (matrix)', () async {
      final budget = await createFood();
      clock.now = t1;
      await repository.updateLimit(budget.id, Money(500000, 'INR'));
      await expectLater(
        repository.updateLimit(budget.id, Money(400000, 'INR')),
        dataError<SqliteException>(),
      );
      final limits = await repository.watchLimits().first;
      expect([for (final l in limits) l.limit.amountMinor], [800000, 500000]);
    });
  });

  group('reset', () {
    test('adds one reset row at now and nothing else (matrix)', () async {
      final budget = await createFood();
      clock.now = t1;
      final reset = await repository.reset(budget.id);
      expect(reset, BudgetReset(budgetId: budget.id, at: t1));
      expect(await repository.watchResets().first, [reset]);
      expect(await repository.watchBudgets().first, [budget]);
      expect(await limitRows(), hasLength(1));
    });
  });

  group('end', () {
    test('sets endedAt to now and frees the category (matrix)', () async {
      final budget = await createFood();
      clock.now = t1;
      final ended = await repository.end(budget.id);
      expect(ended.endedAt, t1);
      expect(ended.isActive, isFalse);
      expect(await repository.watchBudgets().first, [ended]);

      clock.now = t2;
      final next = await createFood(amount: 100, currency: 'USD');
      expect(next.currency, 'USD');
      expect(next.startedAt, t2);
      expect(await repository.watchBudgets().first, [ended, next]);
    });
  });

  group('setCarryPenalty', () {
    test('changes only the flag', () async {
      final budget = await createFood();
      clock.now = t1;
      final next = await repository.setCarryPenalty(budget.id, true);
      expect(next.carryPenalty, isTrue);
      expect(next.startedAt, t0);
      expect(next.currency, 'INR');
      expect(await repository.watchBudgets().first, [next]);
    });
  });

  group('an ended budget refuses every mutator (matrix)', () {
    late Budget ended;

    setUp(() async {
      ended = await repository.end((await createFood()).id);
      clock.now = t2;
    });

    final calls = <String, Future<Object> Function(BudgetRepository, String)>{
      'updateLimit': (r, id) => r.updateLimit(id, Money(100, 'INR')),
      'reset': (r, id) => r.reset(id),
      'end': (r, id) => r.end(id),
      'setCarryPenalty': (r, id) => r.setCarryPenalty(id, true),
    };

    for (final MapEntry(key: name, value: call) in calls.entries) {
      test(name, () async {
        await expectLater(call(repository, ended.id), dataError<BudgetEnded>());
        expect(await repository.watchBudgets().first, [ended]);
        expect(await limitRows(), hasLength(1));
        expect(await resetRows(), isEmpty);
      });
    }
  });

  group('an unknown budget id refuses every mutator (matrix)', () {
    final calls = <String, Future<Object> Function(BudgetRepository, String)>{
      'updateLimit': (r, id) => r.updateLimit(id, Money(100, 'INR')),
      'reset': (r, id) => r.reset(id),
      'end': (r, id) => r.end(id),
      'setCarryPenalty': (r, id) => r.setCarryPenalty(id, true),
    };

    for (final MapEntry(key: name, value: call) in calls.entries) {
      test(name, () async {
        await expectLater(
          call(repository, 'missing'),
          dataError<BudgetNotFound>(),
        );
        expect(await budgetRows(), isEmpty);
        expect(await limitRows(), isEmpty);
        expect(await resetRows(), isEmpty);
      });
    }
  });

  group('ordering', () {
    test('a limit and a reset at the same ms are both stored, read stably '
        '(matrix: same-ms tie)', () async {
      final budget = await createFood();
      clock.now = t1;
      await repository.updateLimit(budget.id, Money(500000, 'INR'));
      await repository.reset(budget.id);

      final limits = await repository.watchLimits().first;
      final resets = await repository.watchResets().first;
      expect([for (final l in limits) l.effectiveFrom], [t0, t1]);
      expect(resets, [BudgetReset(budgetId: budget.id, at: t1)]);
      expect(await repository.watchLimits().first, limits);
      expect(await repository.watchResets().first, resets);
    });

    test('rows at the same ms across budgets read in insertion order, '
        'not id order', () async {
      // Test-only indexes that list tied rows by descending budget id, so
      // without the rowid tiebreak SQLite may return ties in that order.
      await db.customStatement(
        'CREATE INDEX test_limits_tie ON budget_limits '
        '(effective_from, budget_id DESC)',
      );
      await db.customStatement(
        'CREATE INDEX test_resets_tie ON budget_resets (at, budget_id DESC)',
      );
      repository = BudgetRepository(
        db,
        _QueuedUuid(['z-rent', 'a-fun', 'm-food']),
        clock,
      );
      final rent = await addCategory('rent');
      final fun = await addCategory('fun');
      await repository.create(
        categoryId: rent,
        limit: Money(1, 'INR'),
        carryPenalty: false,
      );
      await repository.create(
        categoryId: fun,
        limit: Money(2, 'INR'),
        carryPenalty: false,
      );
      await createFood(amount: 3);
      clock.now = t1;
      await repository.reset('m-food');
      await repository.reset('z-rent');
      await repository.reset('a-fun');

      for (var i = 0; i < 2; i++) {
        expect(
          [for (final l in await repository.watchLimits().first) l.budgetId],
          ['z-rent', 'a-fun', 'm-food'],
        );
        expect(
          [for (final r in await repository.watchResets().first) r.budgetId],
          ['m-food', 'z-rent', 'a-fun'],
        );
      }
    });

    test('budgets are ordered by startedAt, then id', () async {
      repository = BudgetRepository(
        db,
        _QueuedUuid(['later', 'earlier', 'z-tie', 'a-tie']),
        clock,
      );
      final rent = await addCategory('rent');
      final fun = await addCategory('fun');
      final gym = await addCategory('gym');
      Future<Budget> make(String categoryId) => repository.create(
        categoryId: categoryId,
        limit: Money(1, 'INR'),
        carryPenalty: false,
      );
      clock.now = t2;
      final later = await createFood();
      clock.now = t0;
      final earlier = await make(rent);
      clock.now = t1;
      final zTie = await make(fun);
      final aTie = await make(gym);
      expect(await repository.watchBudgets().first, [
        earlier,
        aTie,
        zTie,
        later,
      ]);
    });
  });
}
