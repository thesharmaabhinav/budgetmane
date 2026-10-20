import 'dart:async';

import 'package:budgetmane/data/db/app_database.dart';
import 'package:budgetmane/domain/budget/model/budget.dart';
import 'package:budgetmane/domain/budget/model/period_status.dart';
import 'package:budgetmane/domain/game/model/game_snapshot.dart';
import 'package:budgetmane/domain/money/model/money.dart';
import 'package:budgetmane/domain/settings/model/app_settings.dart';
import 'package:budgetmane/domain/time/model/time_range.dart';
import 'package:budgetmane/state/budget/budget_detail_provider.dart';
import 'package:budgetmane/state/budget/budget_repository_provider.dart';
import 'package:budgetmane/state/budget/ended_budgets_provider.dart';
import 'package:budgetmane/state/categories/categories_provider.dart';
import 'package:budgetmane/state/clock_provider.dart';
import 'package:budgetmane/state/database_provider.dart';
import 'package:budgetmane/state/game_snapshot_provider.dart';
import 'package:budgetmane/state/settings/settings_provider.dart';
import 'package:budgetmane/state/time_change_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:flutter_test/flutter_test.dart';

import '../../support/fixed_clock.dart';
import '../../support/test_database.dart';

int istMs(int y, int m, int d, [int h = 0, int min = 0]) =>
    localMs(ist, y, m, d, h, min);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // 2026-10-20 09:00 IST.
  final now = istMs(2026, 10, 20, 9);
  late AppDatabase db;
  late MutableClock clock;
  late StreamController<void> timeChanges;
  late ProviderContainer container;
  late Map<String, String> ids;

  /// A container over the test database, with the snapshot replaced by
  /// [snapshot] when given.
  ProviderContainer containerWith([AsyncValue<GameSnapshot>? snapshot]) =>
      ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(clock),
          timeChangeProvider.overrideWithValue(timeChanges.stream),
          if (snapshot != null)
            gameSnapshotProvider.overrideWithValue(snapshot),
        ],
      );

  setUp(() async {
    db = openTestDatabase();
    clock = MutableClock(now, offsetAt: fixedZone(ist));
    timeChanges = StreamController<void>.broadcast();
    container = containerWith();
    await container.read(categoryRepositoryProvider).seedIfEmpty();
    await container.read(settingsProvider.notifier).load();
    ids = {for (final c in await db.select(db.categories).get()) c.slug: c.id};
  });

  tearDown(() async {
    container.dispose();
    await timeChanges.close();
    await db.close();
  });

  /// The first loaded value of [provider] in [c] that passes [where].
  Future<T> first<T>(
    ProviderListenable<AsyncValue<T>> provider, {
    bool Function(T)? where,
    ProviderContainer? c,
  }) {
    final done = Completer<T>();
    final sub = (c ?? container).listen<AsyncValue<T>>(provider, (_, next) {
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

  /// The first settled (not loading) value of [provider] in [c].
  Future<AsyncValue<T>> settled<T>(
    ProviderContainer c,
    ProviderListenable<AsyncValue<T>> provider,
  ) {
    final done = Completer<AsyncValue<T>>();
    final sub = c.listen<AsyncValue<T>>(provider, (_, next) {
      if (!next.isLoading && !done.isCompleted) done.complete(next);
    }, fireImmediately: true);
    return done.future
        .timeout(const Duration(seconds: 5))
        .whenComplete(sub.close);
  }

  Future<T> at<T>(int utcMs, Future<T> Function() body) async {
    final previous = clock.now;
    clock.now = utcMs;
    try {
      return await body();
    } finally {
      clock.now = previous;
    }
  }

  Future<Budget> create(String slug, {required int on}) => at(
    on,
    () => container
        .read(budgetRepositoryProvider)
        .create(
          categoryId: ids[slug]!,
          limit: Money(800000, 'INR'),
          carryPenalty: false,
        ),
  );

  Future<Budget> end(Budget b, {required int on}) =>
      at(on, () => container.read(budgetRepositoryProvider).end(b.id));

  Future<List<EndedBudgetItem>> ended([
    bool Function(List<EndedBudgetItem>)? where,
  ]) => first(endedBudgetsProvider, where: where);

  /// A snapshot holding only [budget], with no limit versions.
  GameSnapshot snapshotOf(Budget budget) => GameSnapshot(
    transactions: const [],
    budgets: [budget],
    limits: const [],
    resets: const [],
    periods: const {},
    settings: AppSettings(),
    nowUtcMs: now,
    clock: clock,
  );

  test('lists ended budgets newest endedAt first with their life dates; '
      'active budgets are left out', () async {
    final food = await create('food', on: istMs(2026, 9, 1));
    final travel = await create('travel', on: istMs(2026, 10, 1, 8));
    await create('groceries', on: istMs(2026, 10, 1, 8));
    await end(food, on: now);
    await end(travel, on: istMs(2026, 10, 10, 12));

    final list = await ended((l) => l.length == 2);
    expect([for (final i in list) i.budget.id], [food.id, travel.id]);
    expect(list[0].category.slug, 'food');
    expect(
      list[0].life,
      LocalDates(DateTime(2026, 9, 1), DateTime(2026, 10, 20)),
    );
    expect(
      list[1].life,
      LocalDates(DateTime(2026, 10, 1), DateTime(2026, 10, 10)),
    );
  });

  test('budgets ended at the same instant are ordered by id', () async {
    final a = await create('food', on: istMs(2026, 10, 1));
    final b = await create('travel', on: istMs(2026, 10, 1));
    await end(a, on: istMs(2026, 10, 5));
    await end(b, on: istMs(2026, 10, 5));
    final list = await ended((l) => l.length == 2);
    final sorted = [a.id, b.id]..sort();
    expect([for (final i in list) i.budget.id], sorted);
  });

  test('a budget ended at startedAt has a one-day life', () async {
    final start = istMs(2026, 10, 5);
    final food = await create('food', on: start);
    await end(food, on: start);
    final item = (await ended((l) => l.isNotEmpty)).single;
    expect(item.life, LocalDates(DateTime(2026, 10, 5), DateTime(2026, 10, 5)));
  });

  test('is empty with only active budgets', () async {
    await create('food', on: istMs(2026, 10, 1));
    expect(await ended(), isEmpty);
  });

  test(
    'the ended detail lists its final partial period and earlier ones',
    () async {
      final food = await create('food', on: istMs(2026, 9, 1));
      await end(food, on: now);
      final detail = await first(
        endedBudgetDetailProvider(food.id),
        where: (d) => d != null,
      );
      expect(detail!.item.budget.id, food.id);
      expect(
        [for (final p in detail.past) p.period.period],
        [
          TimeRange(istMs(2026, 10, 1), now),
          TimeRange(istMs(2026, 9, 1), istMs(2026, 10, 1)),
        ],
      );
      expect(detail.past.first.period.status, PeriodStatus.inGrace);
      expect(
        [for (final p in detail.past) p.dates],
        [
          LocalDates(DateTime(2026, 10, 1), DateTime(2026, 10, 20)),
          LocalDates(DateTime(2026, 9, 1), DateTime(2026, 9, 30)),
        ],
      );
    },
  );

  test('the ended detail is null for a missing or an active budget', () async {
    expect(await first(endedBudgetDetailProvider('nope')), isNull);
    final food = await create('food', on: istMs(2026, 10, 1));
    await ended();
    expect(await first(endedBudgetDetailProvider(food.id)), isNull);
  });

  test('an unknown category leaves the budget out and makes the detail '
      'null', () async {
    final ghost = Budget(
      id: 'b',
      categoryId: 'ghost',
      currency: 'INR',
      carryPenalty: false,
      startedAt: istMs(2026, 9, 1),
      endedAt: istMs(2026, 10, 1),
    );
    final c = containerWith(AsyncData(snapshotOf(ghost)));
    addTearDown(c.dispose);
    expect(await first(endedBudgetsProvider, c: c), isEmpty);
    expect(await first(endedBudgetDetailProvider('b'), c: c), isNull);
  });

  test('a failing snapshot is an error for both providers', () async {
    final c = containerWith(
      AsyncError<GameSnapshot>(StateError('boom'), StackTrace.empty),
    );
    addTearDown(c.dispose);
    final list = await settled(c, endedBudgetsProvider);
    expect(list.error, isA<StateError>());
    final detail = await settled(c, endedBudgetDetailProvider('any'));
    expect(detail.error, isA<StateError>());
  });

  test(
    'a rule that throws (no limit version) makes the detail an error',
    () async {
      final noLimit = Budget(
        id: 'b',
        categoryId: ids['food']!,
        currency: 'INR',
        carryPenalty: false,
        startedAt: istMs(2026, 9, 1),
        endedAt: istMs(2026, 10, 1),
      );
      final c = containerWith(AsyncData(snapshotOf(noLimit)));
      addTearDown(c.dispose);
      final detail = await settled(c, endedBudgetDetailProvider('b'));
      expect(detail, isA<AsyncError<EndedBudgetDetail?>>());
      expect(detail.error, isA<StateError>());
    },
  );
}
