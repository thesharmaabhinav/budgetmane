import 'dart:async';

import 'package:budgetmane/data/repositories/budget_repository.dart';
import 'package:budgetmane/data/repositories/transaction_repository.dart';
import 'package:budgetmane/domain/budget/model/budget.dart';
import 'package:budgetmane/domain/budget/model/budget_limit.dart';
import 'package:budgetmane/domain/budget/model/budget_reset.dart';
import 'package:budgetmane/domain/budget/model/budget_view.dart';
import 'package:budgetmane/domain/ledger/model/transaction.dart';
import 'package:budgetmane/domain/money/model/money.dart';
import 'package:budgetmane/domain/settings/model/app_settings.dart';
import 'package:budgetmane/domain/time/model/time_range.dart';
import 'package:budgetmane/state/budget/budget_repository_provider.dart';
import 'package:budgetmane/state/budget/budget_views_provider.dart';
import 'package:budgetmane/state/clock_provider.dart';
import 'package:budgetmane/state/clock_tick_provider.dart';
import 'package:budgetmane/state/settings/settings_provider.dart';
import 'package:budgetmane/state/time_change_provider.dart';
import 'package:budgetmane/state/transactions/transactions_provider.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fixed_clock.dart';
import '../support/lifecycle.dart';

int istMs(int y, int m, int d, [int h = 0, int min = 0]) =>
    localMs(ist, y, m, d, h, min);

/// Budget tables as fixed streams, so a test runs on fake time without a
/// database.
class _FakeBudgets implements BudgetRepository {
  _FakeBudgets(this.budgets, this.limits);

  final List<Budget> budgets;
  final List<BudgetLimit> limits;

  @override
  Stream<List<Budget>> watchBudgets() => Stream.value(budgets);

  @override
  Stream<List<BudgetLimit>> watchLimits() => Stream.value(limits);

  @override
  Stream<List<BudgetReset>> watchResets() => Stream.value(const []);

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _EmptyLedger implements TransactionRepository {
  @override
  Stream<List<Transaction>> watchAll() => Stream.value(const []);

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('nextLocalMidnightUtcMs', () {
    final istClock = FixedClock(0, offsetAt: fixedZone(ist));

    test('is the next local midnight in IST', () {
      expect(
        nextLocalMidnightUtcMs(istMs(2026, 3, 31, 23, 59), istClock),
        istMs(2026, 4, 1),
      );
      expect(
        nextLocalMidnightUtcMs(istMs(2026, 12, 31, 9), istClock),
        istMs(2027, 1, 1),
      );
    });

    test('is strictly after now, even at midnight', () {
      expect(
        nextLocalMidnightUtcMs(istMs(2026, 4, 1), istClock),
        istMs(2026, 4, 2),
      );
      expect(
        nextLocalMidnightUtcMs(istMs(2026, 4, 1) - 1, istClock),
        istMs(2026, 4, 1),
      );
    });

    test('follows the offset across a DST change', () {
      // Central Europe: +01:00 until 2026-03-29 01:00 UTC, then +02:00.
      final cet = FixedClock(
        0,
        offsetAt: steppedZone(
          transition: DateTime.utc(2026, 3, 29, 1),
          before: const Duration(hours: 1),
          after: const Duration(hours: 2),
        ),
      );
      const plusOne = Duration(hours: 1);
      const plusTwo = Duration(hours: 2);
      expect(
        nextLocalMidnightUtcMs(localMs(plusOne, 2026, 3, 28, 12), cet),
        localMs(plusOne, 2026, 3, 29),
      );
      // The day of the change is 23 hours long.
      expect(
        nextLocalMidnightUtcMs(localMs(plusOne, 2026, 3, 29), cet),
        localMs(plusTwo, 2026, 3, 30),
      );
      expect(
        localMs(plusTwo, 2026, 3, 30) - localMs(plusOne, 2026, 3, 29),
        const Duration(hours: 23).inMilliseconds,
      );
    });

    test('a skipped midnight resolves to the first instant after the gap', () {
      // Clocks jump from 00:00 −04:00 to 01:00 −03:00 on 2026-09-06.
      final transition = DateTime.utc(2026, 9, 6, 4);
      final zone = FixedClock(
        0,
        offsetAt: steppedZone(
          transition: transition,
          before: const Duration(hours: -4),
          after: const Duration(hours: -3),
        ),
      );
      expect(
        nextLocalMidnightUtcMs(
          localMs(const Duration(hours: -4), 2026, 9, 5, 20),
          zone,
        ),
        transition.millisecondsSinceEpoch,
      );
    });
  });

  group('clockTickProvider', () {
    late MutableClock clock;
    late StreamController<void> timeChanges;

    ProviderContainer makeContainer({
      List<Budget> budgets = const [],
      List<BudgetLimit> limits = const [],
      bool fakeTimeChanges = true,
    }) {
      final container = ProviderContainer(
        overrides: [
          clockProvider.overrideWithValue(clock),
          if (fakeTimeChanges)
            timeChangeProvider.overrideWithValue(timeChanges.stream),
          budgetRepositoryProvider.overrideWithValue(
            _FakeBudgets(budgets, limits),
          ),
          transactionRepositoryProvider.overrideWithValue(_EmptyLedger()),
        ],
      );
      addTearDown(container.dispose);
      return container;
    }

    setUp(() {
      clock = MutableClock(
        istMs(2026, 3, 31, 23, 59),
        offsetAt: fixedZone(ist),
      );
      timeChanges = StreamController<void>.broadcast();
    });
    tearDown(() => timeChanges.close());

    testWidgets('fires at local midnight and schedules the next one', (
      tester,
    ) async {
      final container = makeContainer();
      final start = clock.now;
      expect(container.read(clockTickProvider), start);

      clock.now = istMs(2026, 4, 1);
      await tester.pump(const Duration(seconds: 59));
      expect(container.read(clockTickProvider), start, reason: 'not yet');
      await tester.pump(const Duration(seconds: 1));
      expect(container.read(clockTickProvider), istMs(2026, 4, 1));

      clock.now = istMs(2026, 4, 2);
      await tester.pump(const Duration(days: 1));
      expect(container.read(clockTickProvider), istMs(2026, 4, 2));

      container.dispose();
      // Any timer left pending would fail this test.
    });

    testWidgets('the midnight tick moves the view to April (matrix)', (
      tester,
    ) async {
      final food = Budget(
        id: 'food',
        categoryId: 'cat-food',
        currency: 'INR',
        carryPenalty: false,
        startedAt: istMs(2026, 3, 10),
      );
      final container = makeContainer(
        budgets: [food],
        limits: [
          BudgetLimit(
            budgetId: 'food',
            limit: Money(800000, 'INR'),
            effectiveFrom: istMs(2026, 3, 10),
            budgetCurrency: 'INR',
          ),
        ],
      );
      final views = <AsyncValue<List<BudgetView>>>[];
      container.listen(
        budgetViewsProvider,
        (_, next) => views.add(next),
        fireImmediately: true,
      );
      for (var i = 0; i < 20 && !views.last.hasValue; i++) {
        await tester.pump(Duration.zero);
      }
      expect(
        views.last.requireValue.single.period,
        TimeRange(istMs(2026, 3, 10), istMs(2026, 4, 1)),
      );

      clock.now = istMs(2026, 4, 1);
      await tester.pump(const Duration(minutes: 1));
      expect(
        views.last.requireValue.single.period,
        TimeRange(istMs(2026, 4, 1), istMs(2026, 5, 1)),
      );
      container.dispose();
    });

    testWidgets('refreshes on resume (matrix: resume after a boundary)', (
      tester,
    ) async {
      final container = makeContainer();
      expect(container.read(clockTickProvider), istMs(2026, 3, 31, 23, 59));

      pauseAndResume(tester.binding, () => clock.now = istMs(2026, 4, 2, 9));

      expect(container.read(clockTickProvider), istMs(2026, 4, 2, 9));
      container.dispose();
    });

    testWidgets('refreshes on each time-change event (matrix)', (tester) async {
      final container = makeContainer();
      container.read(clockTickProvider);

      clock.now = istMs(2026, 6, 1, 12);
      timeChanges.add(null);
      await tester.pump();
      expect(container.read(clockTickProvider), istMs(2026, 6, 1, 12));

      // The midnight timer was rescheduled from the new now.
      clock.now = istMs(2026, 6, 2);
      await tester.pump(const Duration(hours: 12));
      expect(container.read(clockTickProvider), istMs(2026, 6, 2));
      container.dispose();
    });

    testWidgets('refreshes on an Android time-change broadcast', (
      tester,
    ) async {
      final messenger = tester.binding.defaultBinaryMessenger;
      MockStreamHandlerEventSink? sink;
      messenger.setMockStreamHandler(
        const EventChannel(kTimeChangeChannel),
        MockStreamHandler.inline(
          onListen: (_, events) {
            sink = events;
          },
        ),
      );
      addTearDown(
        () => messenger.setMockStreamHandler(
          const EventChannel(kTimeChangeChannel),
          null,
        ),
      );
      final container = makeContainer(fakeTimeChanges: false);
      container.read(clockTickProvider);
      await tester.pump();
      expect(sink, isNotNull);

      clock.now = istMs(2026, 5, 5, 5);
      sink!.success('android.intent.action.TIME_SET');
      await tester.pump();
      expect(container.read(clockTickProvider), istMs(2026, 5, 5, 5));
      container.dispose();
      await tester.pump();
    });

    testWidgets('rebuilds and reschedules when periodStartDay changes', (
      tester,
    ) async {
      final container = makeContainer();
      container.read(clockTickProvider);

      clock.now = istMs(2026, 3, 31, 23, 59) + 30 * 1000;
      container
          .read(settingsProvider.notifier)
          .adopt(AppSettings(periodStartDay: 15));
      expect(container.read(clockTickProvider), clock.now);

      // The rebuilt tick still fires at midnight, and disposing leaves no
      // timer pending.
      clock.now = istMs(2026, 4, 1);
      await tester.pump(const Duration(seconds: 30));
      expect(container.read(clockTickProvider), istMs(2026, 4, 1));
      container.dispose();
    });

    testWidgets('the default stream reports nothing without the channel', (
      tester,
    ) async {
      final container = makeContainer(fakeTimeChanges: false);
      final start = container.read(clockTickProvider);
      await tester.pump();
      expect(container.read(clockTickProvider), start);
      container.dispose();
      await tester.pump();
    });
  });
}
