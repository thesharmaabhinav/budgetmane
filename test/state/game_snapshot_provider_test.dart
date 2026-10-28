import 'dart:async';

import 'package:budgetmane/data/db/app_database.dart';
import 'package:budgetmane/data/repositories/budget_repository.dart';
import 'package:budgetmane/domain/budget/model/budget.dart';
import 'package:budgetmane/domain/budget/model/budget_limit.dart';
import 'package:budgetmane/domain/budget/model/budget_reset.dart';
import 'package:budgetmane/domain/budget/model/budget_view.dart';
import 'package:budgetmane/domain/game/model/game_snapshot.dart';
import 'package:budgetmane/domain/ledger/model/transaction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_direction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_origin.dart';
import 'package:budgetmane/domain/ledger/model/transaction_status.dart';
import 'package:budgetmane/domain/money/model/money.dart';
import 'package:budgetmane/domain/settings/model/app_settings.dart';
import 'package:budgetmane/domain/time/model/clock.dart';
import 'package:budgetmane/domain/time/model/time_range.dart';
import 'package:budgetmane/state/budget/budget_detail_provider.dart';
import 'package:budgetmane/state/budget/budget_repository_provider.dart';
import 'package:budgetmane/state/budget/budget_views_provider.dart';
import 'package:budgetmane/state/categories/categories_provider.dart';
import 'package:budgetmane/state/clock_provider.dart';
import 'package:budgetmane/state/database_provider.dart';
import 'package:budgetmane/state/game_snapshot_provider.dart';
import 'package:budgetmane/state/settings/settings_provider.dart';
import 'package:budgetmane/state/time_change_provider.dart';
import 'package:budgetmane/state/transactions/transactions_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:flutter_test/flutter_test.dart';
import 'package:uuid/uuid.dart';

import '../support/fixed_clock.dart';
import '../support/lifecycle.dart';
import '../support/test_database.dart';

int istMs(int y, int m, int d, [int h = 0, int min = 0]) =>
    localMs(ist, y, m, d, h, min);

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();

  // 2026-10-18 14:35 IST.
  final now = istMs(2026, 10, 18, 14, 35);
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

  /// The first value of [provider] that is data and passes [where].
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

  Future<GameSnapshot> snapshot([bool Function(GameSnapshot)? where]) =>
      first(gameSnapshotProvider, where);

  Future<List<BudgetView>> views([bool Function(List<BudgetView>)? where]) =>
      first(budgetViewsProvider, where);

  /// Runs [write] with the clock at [utcMs], then moves it back.
  Future<T> at<T>(int utcMs, Future<T> Function() write) async {
    final previous = clock.now;
    clock.now = utcMs;
    try {
      return await write();
    } finally {
      clock.now = previous;
    }
  }

  Future<Budget> createBudget(
    String slug, {
    required int on,
    int limit = 800000,
    bool carry = false,
  }) => at(
    on,
    () => container
        .read(budgetRepositoryProvider)
        .create(
          categoryId: ids[slug]!,
          limit: Money(limit, 'INR'),
          carryPenalty: carry,
        ),
  );

  Transaction row(
    String id, {
    String slug = 'food',
    int amount = 1000,
    int? occurredAt,
    int? createdAt,
    TransactionOrigin origin = TransactionOrigin.manual,
    TransactionStatus status = TransactionStatus.manual,
    TransactionDirection direction = TransactionDirection.debit,
    Money? converted,
  }) => Transaction(
    id: id,
    direction: direction,
    amount: Money(amount, 'INR'),
    converted: converted,
    merchant: 'Shop $id',
    categoryId: ids[slug]!,
    occurredAt: occurredAt ?? istMs(2026, 10, 16, 9),
    createdAt: createdAt ?? istMs(2026, 10, 16, 9, 5),
    origin: origin,
    status: status,
  );

  Future<void> put(Transaction t) =>
      container.read(transactionRepositoryProvider).restore(t);

  BudgetView viewOf(List<BudgetView> views, Budget budget) =>
      views.singleWhere((v) => v.budget.id == budget.id);

  test('holds every field, counted rows only (matrix: fields)', () async {
    final food = await createBudget('food', on: istMs(2026, 10, 1, 8));
    final limit = await at(
      istMs(2026, 10, 2, 8),
      () => container
          .read(budgetRepositoryProvider)
          .updateLimit(food.id, Money(900000, 'INR')),
    );
    final reset = await at(
      istMs(2026, 10, 3, 8),
      () => container.read(budgetRepositoryProvider).reset(food.id),
    );
    final travel = await createBudget('travel', on: istMs(2026, 9, 1, 8));
    final ended = await at(
      istMs(2026, 10, 4, 8),
      () => container.read(budgetRepositoryProvider).end(travel.id),
    );
    final sms = Transaction(
      id: 'sms',
      direction: TransactionDirection.debit,
      amount: Money(5000, 'USD'),
      converted: Money(420000, 'INR'),
      merchant: 'Cafe',
      categoryId: ids['food']!,
      occurredAt: istMs(2026, 10, 10, 9),
      createdAt: istMs(2026, 10, 10, 9, 1),
      capturedAt: istMs(2026, 10, 10, 9),
      origin: TransactionOrigin.sms,
      status: TransactionStatus.auto,
      sourceHash: 'hash',
      rawBody: 'Spent USD 50.00 at Cafe',
      sender: 'AX-BANK',
      senderKey: 'bank',
    );
    final manual = row('manual', slug: 'groceries');
    final review = row(
      'review',
      origin: TransactionOrigin.sms,
      status: TransactionStatus.review,
    );
    for (final t in [sms, manual, review]) {
      await put(t);
    }
    final settings = AppSettings(periodStartDay: 5, defaultCurrency: 'USD');
    container.read(settingsProvider.notifier).adopt(settings);

    final s = await snapshot(
      (s) => s.transactions.length == 2 && s.settings == settings,
    );

    expect(s.transactions, unorderedEquals([sms, manual]));
    final storedSms = s.transactions.singleWhere((t) => t.id == 'sms');
    expect(storedSms.createdAt, sms.createdAt);
    expect(storedSms.capturedAt, sms.capturedAt);
    expect(storedSms.origin, TransactionOrigin.sms);
    expect(storedSms.status, TransactionStatus.auto);
    expect(storedSms.occurredAt, sms.occurredAt);
    expect(storedSms.amount, Money(5000, 'USD'));
    expect(storedSms.converted, Money(420000, 'INR'));
    expect(storedSms.categoryId, ids['food']);
    expect(s.budgets, unorderedEquals([food, ended]));
    expect(s.limits.where((l) => l.budgetId == food.id).last, limit);
    expect(s.limits, hasLength(3));
    expect(s.resets, [reset]);
    // Oct 5 – Nov 5 by periodStartDay 5: the Oct 3 reset is before that
    // boundary, so the boundary starts the period. Travel has ended.
    expect(s.periods, {
      food.id: TimeRange(istMs(2026, 10, 5), istMs(2026, 11, 5)),
    });
    expect(s.settings, settings);
    expect(s.nowUtcMs, now);
    expect(s.clock, same(clock));

    expect(() => s.transactions.add(manual), throwsUnsupportedError);
    expect(() => s.budgets.clear(), throwsUnsupportedError);
    expect(() => s.limits.clear(), throwsUnsupportedError);
    expect(() => s.resets.clear(), throwsUnsupportedError);
    expect(() => s.periods.clear(), throwsUnsupportedError);
  });

  test('a ledger change re-emits and the hp drops (matrix)', () async {
    final food = await createBudget('food', on: istMs(2026, 10, 1, 8));
    final before = viewOf(await views(), food);
    expect(before.hp, Money(800000, 'INR'));

    await put(row('lunch', amount: 45000));

    final after = viewOf(
      await views((v) => viewOf(v, food).netSpend!.amountMinor > 0),
      food,
    );
    expect(after.netSpend, Money(45000, 'INR'));
    expect(after.hp, Money(800000 - 45000, 'INR'));
    expect(after.hpRatio, closeTo(755 / 800, 1e-9));
  });

  group('a budget write after the tick', () {
    // The tick was read at [now]; the clock then runs on without a resume,
    // a midnight or a time change.
    final later = now + const Duration(hours: 1).inMilliseconds;
    final minute = const Duration(minutes: 1).inMilliseconds;

    Future<Transaction> debit(int amount, int occurredAt) {
      clock.now = occurredAt;
      return container
          .read(transactionRepositoryProvider)
          .addManual(
            direction: TransactionDirection.debit,
            amount: Money(amount, 'INR'),
            merchant: 'Shop',
            categoryId: ids['food']!,
            occurredAt: occurredAt,
            createdAtUtcMs: occurredAt,
          );
    }

    test('a reset takes effect at once, and a debit after it moves the bar, '
        'the overall health and the detail (CAP-1, CAP-3)', () async {
      final food = await createBudget('food', on: istMs(2026, 10, 1, 8));
      await put(row('before', amount: 100000));
      expect(viewOf(await views(), food).hp, Money(700000, 'INR'));

      clock.now = later;
      final reset = await container
          .read(budgetRepositoryProvider)
          .reset(food.id);
      final afterReset = await snapshot((s) => s.resets.isNotEmpty);
      expect(afterReset.nowUtcMs, reset.at);
      expect(afterReset.periods[food.id]!.startUtcMs, reset.at);
      expect(viewOf(await views(), food).hp, Money(800000, 'INR'));

      final lunch = await debit(45000, later + minute);
      var v = viewOf(
        await views((v) => viewOf(v, food).netSpend!.amountMinor > 0),
        food,
      );
      expect(v.hp, Money(800000 - 45000, 'INR'));
      expect(await first(overallHealthProvider, (h) => h != null), v.hpRatio);
      final detail = await first(
        budgetDetailProvider(food.id),
        (d) => d != null,
      );
      expect(detail!.card.view.hp, v.hp);
      expect(
        (await snapshot((s) => s.transactions.length == 2)).nowUtcMs,
        reset.at,
        reason: 'a transaction write does not move now',
      );

      await container
          .read(transactionRepositoryProvider)
          .updateManual(
            lunch.id,
            direction: TransactionDirection.debit,
            amount: Money(20000, 'INR'),
            merchant: 'Shop',
            categoryId: ids['food']!,
            occurredAt: lunch.occurredAt,
          );
      v = viewOf(
        await views((v) => viewOf(v, food).netSpend!.amountMinor == 20000),
        food,
      );
      expect(v.hp, Money(800000 - 20000, 'INR'));

      await container.read(transactionRepositoryProvider).delete(lunch.id);
      v = viewOf(
        await views((v) => viewOf(v, food).netSpend!.amountMinor == 0),
        food,
      );
      expect(v.hp, Money(800000, 'INR'));
    });

    test('a new budget gets its bar at full hp at once, and a debit after it '
        'lowers the bar (CAP-2)', () async {
      expect(await views(), isEmpty);

      clock.now = later;
      final food = await createBudget('food', on: later);
      // A budget's limit row can arrive after its budget row.
      var v = viewOf(
        await views((v) => v.isNotEmpty && v.single.period != null),
        food,
      );
      expect(v.period!.startUtcMs, food.startedAt);
      expect(v.hp, Money(800000, 'INR'));
      expect(await first(overallHealthProvider, (h) => h != null), 1.0);

      await debit(45000, later + minute);
      v = viewOf(
        await views((v) => viewOf(v, food).netSpend!.amountMinor > 0),
        food,
      );
      expect(v.hp, Money(800000 - 45000, 'INR'));
    });
  });

  group('snapshotNowUtcMs', () {
    Budget budget(int startedAt, {int? endedAt}) => Budget(
      id: 'b',
      categoryId: 'c',
      currency: 'INR',
      carryPenalty: false,
      startedAt: startedAt,
      endedAt: endedAt,
    );

    test('is the tick when no write is later', () {
      expect(
        snapshotNowUtcMs(
          100,
          500,
          budgets: [budget(50, endedAt: 90)],
          limits: const [],
          resets: [BudgetReset(budgetId: 'b', at: 80)],
        ),
        100,
      );
    });

    test('moves up to the latest write at or before the clock', () {
      expect(
        snapshotNowUtcMs(
          100,
          500,
          budgets: [budget(200)],
          limits: [
            BudgetLimit(
              budgetId: 'b',
              limit: Money(1, 'INR'),
              effectiveFrom: 300,
              budgetCurrency: 'INR',
            ),
          ],
          resets: [BudgetReset(budgetId: 'b', at: 500)],
        ),
        500,
      );
    });

    test('ignores a write stamped after the clock', () {
      expect(
        snapshotNowUtcMs(
          100,
          500,
          budgets: [budget(200, endedAt: 9000)],
          limits: const [],
          resets: [BudgetReset(budgetId: 'b', at: 501)],
        ),
        200,
      );
    });
  });

  test('budget-table writes re-emit (matrix: budget-table change)', () async {
    final repository = container.read(budgetRepositoryProvider);
    final food = await createBudget('food', on: istMs(2026, 9, 20, 8));
    // A September debt and an October debit, to see carry turn on.
    await put(
      row(
        'sept',
        amount: 900000,
        occurredAt: istMs(2026, 9, 25, 9),
        createdAt: istMs(2026, 9, 25, 9),
      ),
    );
    await put(row('oct', amount: 10000));
    expect(viewOf(await views(), food).limit, Money(800000, 'INR'));

    await at(
      istMs(2026, 10, 17, 8),
      () => repository.updateLimit(food.id, Money(700000, 'INR')),
    );
    var view = viewOf(
      await views((v) => viewOf(v, food).limit == Money(700000, 'INR')),
      food,
    );
    expect(view.maxHp, Money(700000, 'INR'));
    expect(view.carried, Money(0, 'INR'));

    await repository.setCarryPenalty(food.id, true);
    view = viewOf(
      await views((v) => viewOf(v, food).budget.carryPenalty),
      food,
    );
    // September: limit ₹8,000 (the ₹7,000 version starts Oct 17), spent
    // ₹9,000, so ₹1,000 of debt carries into October.
    expect(view.carried, Money(100000, 'INR'));
    expect(view.maxHp, Money(600000, 'INR'));

    final reset = await at(
      istMs(2026, 10, 18, 9),
      () => repository.reset(food.id),
    );
    view = viewOf(
      await views((v) => viewOf(v, food).period?.startUtcMs == reset.at),
      food,
    );
    expect(view.period, TimeRange(reset.at, istMs(2026, 11, 1)));
    expect(view.carried, Money(0, 'INR'));
    expect(view.netSpend, Money(0, 'INR'));

    await at(istMs(2026, 10, 18, 10), () => repository.end(food.id));
    view = viewOf(await views((v) => !viewOf(v, food).budget.isActive), food);
    expect(view.period, isNull);
    expect(view.hp, isNull);
    expect(view.hpRatio, isNull);
    expect(view.periodStreak, 0);
  });

  test('a periodStartDay change re-emits with new periods and a new tick '
      '(matrix: settings change)', () async {
    final food = await createBudget('food', on: istMs(2026, 9, 1, 8));
    expect(
      (await snapshot()).periods[food.id],
      TimeRange(istMs(2026, 10, 1), istMs(2026, 11, 1)),
    );

    // The tick rebuilds on the change, so it reads the moved clock.
    final later = now + const Duration(hours: 1).inMilliseconds;
    clock.now = later;
    await container.read(settingsProvider.notifier).setPeriodStartDay(15);

    final s = await snapshot((s) => s.settings.periodStartDay == 15);
    expect(
      s.periods[food.id],
      TimeRange(istMs(2026, 10, 15), istMs(2026, 11, 15)),
    );
    expect(s.nowUtcMs, later);
  });

  test('a time-change event re-emits with the new now (matrix)', () async {
    await createBudget('food', on: istMs(2026, 9, 1, 8));
    expect((await snapshot()).nowUtcMs, now);

    final jumped = istMs(2026, 11, 2, 7);
    clock.now = jumped;
    timeChanges.add(null);

    final s = await snapshot((s) => s.nowUtcMs == jumped);
    expect(
      s.periods.values.single,
      TimeRange(istMs(2026, 11, 1), istMs(2026, 12, 1)),
    );
  });

  test('resume after a boundary moves now and the period (matrix)', () async {
    // Built on Mar 31 23:59, paused, resumed on Apr 2.
    clock.now = istMs(2026, 3, 31, 23, 59);
    final food = await createBudget('food', on: istMs(2026, 3, 10, 8));
    final before = viewOf(await views(), food);
    expect(before.period, TimeRange(food.startedAt, istMs(2026, 4, 1)));

    final apr2 = istMs(2026, 4, 2, 9);
    pauseAndResume(binding, () => clock.now = apr2);

    final s = await snapshot((s) => s.nowUtcMs == apr2);
    expect(s.periods[food.id], TimeRange(istMs(2026, 4, 1), istMs(2026, 5, 1)));
    final after = viewOf(
      await views((v) => viewOf(v, food).period != before.period),
      food,
    );
    expect(after.period, TimeRange(istMs(2026, 4, 1), istMs(2026, 5, 1)));
  });

  test('a row created after now still counts by occurredAt (matrix: clock '
      'set back)', () async {
    final food = await createBudget('food', on: istMs(2026, 10, 1, 8));
    await put(
      row(
        'future',
        amount: 30000,
        occurredAt: istMs(2026, 10, 17, 9),
        createdAt: now + const Duration(days: 2).inMilliseconds,
      ),
    );
    final view = viewOf(
      await views((v) => viewOf(v, food).netSpend!.amountMinor > 0),
      food,
    );
    expect(view.netSpend, Money(30000, 'INR'));
    expect(view.hp, Money(770000, 'INR'));
  });

  test('overall health is the mean of the active budgets (matrix)', () async {
    final food = await createBudget('food', on: istMs(2026, 10, 1, 8));
    final travel = await createBudget(
      'travel',
      on: istMs(2026, 10, 1, 9),
      limit: 100000,
    );
    final bills = await createBudget('bills', on: istMs(2026, 10, 1, 10));
    await put(row('food-1', amount: 200000));
    await put(row('travel-1', slug: 'travel', amount: 150000));
    await put(row('bills-1', slug: 'bills', amount: 800000));
    await at(
      istMs(2026, 10, 2, 8),
      () => container.read(budgetRepositoryProvider).end(bills.id),
    );

    final v = await views(
      (v) =>
          v.length == 3 &&
          !viewOf(v, bills).budget.isActive &&
          viewOf(v, travel).netSpend!.amountMinor > 0 &&
          viewOf(v, food).netSpend!.amountMinor > 0,
    );
    // Food 6,000 / 8,000 = 0.75; travel −500 / 1,000 = −0.5.
    expect(viewOf(v, food).hpRatio, 0.75);
    expect(viewOf(v, travel).hpRatio, -0.5);
    expect(viewOf(v, bills).hpRatio, isNull);

    final overall = await first(overallHealthProvider, (h) => h != null);
    expect(overall, closeTo((0.75 + -0.5) / 2, 1e-9));
  });

  test('no budgets: no views and no overall health (matrix)', () async {
    expect(await views(), isEmpty);
    final overall = await first<double?>(overallHealthProvider);
    expect(overall, isNull);
    expect((await snapshot()).periods, isEmpty);
  });

  test(
    'the default time-change stream stays quiet without the channel',
    () async {
      final stream = platformTimeChanges();
      final events = <void>[];
      final sub = stream.listen(events.add);
      await pumpEventQueue();
      await sub.cancel();
      expect(events, isEmpty);
    },
  );

  test('a failing repository stream is an error, not loading', () async {
    final failing = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        clockProvider.overrideWithValue(clock),
        timeChangeProvider.overrideWithValue(timeChanges.stream),
        budgetRepositoryProvider.overrideWithValue(_FailingBudgets(db, clock)),
      ],
    );
    addTearDown(failing.dispose);
    final snapshots = failing.listen(gameSnapshotProvider, (_, _) {});
    final views = failing.listen(budgetViewsProvider, (_, _) {});
    addTearDown(snapshots.close);
    addTearDown(views.close);

    await pumpEventQueue();
    expect(failing.read(gameSnapshotProvider), isA<AsyncError<GameSnapshot>>());
    expect(
      failing.read(budgetViewsProvider),
      isA<AsyncError<List<BudgetView>>>(),
    );

    await pumpEventQueue();
    expect(failing.read(gameSnapshotProvider).hasError, isTrue);
    expect(failing.read(gameSnapshotProvider).isLoading, isFalse);
    expect(failing.read(budgetViewsProvider).hasError, isTrue);
  });

  test('a budget whose limit has not arrived yet has no period', () {
    // The budgets stream can emit before the limits stream after `create`.
    final budget = Budget(
      id: 'b',
      categoryId: 'food',
      currency: 'INR',
      carryPenalty: true,
      startedAt: istMs(2026, 1, 10),
    );
    final snapshot = GameSnapshot(
      transactions: [row('t', slug: 'food')],
      budgets: [budget],
      limits: const [],
      resets: const [],
      periods: {budget.id: TimeRange(istMs(2026, 10, 1), istMs(2026, 11, 1))},
      settings: AppSettings(),
      nowUtcMs: now,
      clock: clock,
    );

    final views = deriveBudgetViews(snapshot);
    expect(views, [BudgetView(budget: budget, periodStreak: 0)]);
    expect(deriveOverallHealth(snapshot), isNull);
  });

  test('after the database is swapped in its slot and invalidated, no '
      'loaded snapshot holds pre-swap rows (AD-11)', () async {
    final before = openTestDatabase();
    final after = openTestDatabase();
    addTearDown(() async {
      await before.close();
      await after.close();
    });
    final slot = DatabaseSlot(before, open: () => after);
    final swapped = ProviderContainer(
      overrides: [
        ...databaseSlotOverrides(slot),
        clockProvider.overrideWithValue(clock),
        timeChangeProvider.overrideWithValue(timeChanges.stream),
      ],
    );
    addTearDown(swapped.dispose);
    for (final db in [before, after]) {
      final c = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(clock),
        ],
      );
      await c.read(categoryRepositoryProvider).seedIfEmpty();
      c.dispose();
    }
    Future<void> add(AppDatabase db, String id) async {
      final food = (await (db.select(
        db.categories,
      )..where((c) => c.slug.equals('food'))).getSingle()).id;
      await db
          .into(db.transactions)
          .insert(
            TransactionsCompanion.insert(
              id: id,
              direction: 'debit',
              amountMinor: 100,
              currency: 'INR',
              merchant: id,
              categoryId: food,
              occurredAt: now - 1000,
              createdAt: now - 1000,
              origin: 'manual',
              status: 'manual',
            ),
          );
    }

    await add(before, 'pre-swap');
    await add(after, 'post-swap');

    final loaded = <Set<String>>[];
    swapped.listen<AsyncValue<GameSnapshot>>(gameSnapshotProvider, (_, next) {
      if (next case AsyncData(:final value)) {
        loaded.add({for (final t in value.transactions) t.id});
      }
    }, fireImmediately: true);
    for (var i = 0; i < 10; i++) {
      await pumpEventQueue();
    }
    expect(loaded.last, {'pre-swap'});

    loaded.clear();
    await before.close();
    slot.current = slot.open();
    swapped.invalidate(databaseProvider);
    expect(swapped.read(gameSnapshotProvider).isLoading, isTrue);
    for (var i = 0; i < 10; i++) {
      await pumpEventQueue();
    }
    expect(loaded, isNotEmpty);
    expect(loaded, everyElement({'post-swap'}));
  });
}

/// A [BudgetRepository] whose budgets stream fails.
class _FailingBudgets extends BudgetRepository {
  _FailingBudgets(AppDatabase db, Clock clock) : super(db, const Uuid(), clock);

  @override
  Stream<List<Budget>> watchBudgets() =>
      Stream.error(StateError('budgets read failed'));
}
