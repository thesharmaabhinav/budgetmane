import 'package:budgetmane/domain/budget/model/budget.dart';
import 'package:budgetmane/domain/game/model/game_snapshot.dart';
import 'package:budgetmane/domain/game/model/xp_header_data.dart';
import 'package:budgetmane/domain/game/rules/xp.dart';
import 'package:budgetmane/domain/ledger/model/transaction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_direction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_origin.dart';
import 'package:budgetmane/domain/ledger/model/transaction_status.dart';
import 'package:budgetmane/domain/money/model/money.dart';
import 'package:budgetmane/domain/settings/model/app_settings.dart';
import 'package:budgetmane/state/game/xp_header_provider.dart';
import 'package:budgetmane/state/game_snapshot_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fixed_clock.dart';

int istMs(int y, int m, int d, [int h = 0, int min = 0]) =>
    localMs(ist, y, m, d, h, min);

/// A manual debit in [categoryId] created at [createdAt].
Transaction tx(String id, int createdAt, {String categoryId = 'food'}) =>
    Transaction(
      id: id,
      direction: TransactionDirection.debit,
      amount: Money(100, 'INR'),
      merchant: 'Shop',
      categoryId: categoryId,
      occurredAt: createdAt,
      createdAt: createdAt,
      origin: TransactionOrigin.manual,
      status: TransactionStatus.manual,
    );

/// [loggedDays] days logged, the newest [streak] of them consecutive and
/// ending [endDaysAgo] days before today (0 is today), the rest well before,
/// with no budgets: `10 × loggedDays` XP.
GameSnapshot snapshotOf({
  required int loggedDays,
  required int streak,
  required int now,
  required FixedClock clock,
  int endDaysAgo = 0,
}) {
  const day = Duration.millisecondsPerDay;
  final ledger = <Transaction>[
    for (var i = 0; i < streak; i++) tx('s$i', now - (endDaysAgo + i) * day),
    // A gap of a week, then the older days.
    for (var i = 0; i < loggedDays - streak; i++)
      tx('o$i', now - (endDaysAgo + streak + 7 + i) * day),
  ];
  return GameSnapshot(
    transactions: ledger,
    budgets: const [],
    limits: const [],
    resets: const [],
    periods: const {},
    settings: AppSettings(),
    nowUtcMs: now,
    clock: clock,
  );
}

void main() {
  final now = istMs(2026, 10, 22, 12);
  final clock = FixedClock(now, offsetAt: fixedZone(ist));

  AsyncValue<XpHeaderData> read(AsyncValue<GameSnapshot> snapshot) {
    final container = ProviderContainer(
      overrides: [gameSnapshotProvider.overrideWithValue(snapshot)],
    );
    addTearDown(container.dispose);
    return container.read(xpHeaderProvider);
  }

  test('level 8: 3200 XP is 400 / 800 XP, with a 12-day streak', () {
    final s = snapshotOf(loggedDays: 320, streak: 12, now: now, clock: clock);
    expect(totalXp(s, s.nowUtcMs), 3200);
    expect(
      read(AsyncData(s)).requireValue,
      const XpHeaderData(
        level: 8,
        xpIntoLevel: 400,
        xpForNextLevel: 800,
        logStreak: 12,
      ),
    );
  });

  // Expected values from game-catalog.md: 10 XP per logged day, level n at
  // 50 × n × (n − 1) total XP, 100 × n XP from level n to n + 1.
  for (final (name, days, streak, endDaysAgo, expected) in [
    (
      '10 XP, streak 1 ending today',
      1,
      1,
      0,
      const XpHeaderData(
        level: 1,
        xpIntoLevel: 10,
        xpForNextLevel: 100,
        logStreak: 1,
      ),
    ),
    (
      '350 XP is level 3, 50 / 300; today unlogged but yesterday logged '
          'keeps a 5-day streak',
      35,
      5,
      1,
      const XpHeaderData(
        level: 3,
        xpIntoLevel: 50,
        xpForNextLevel: 300,
        logStreak: 5,
      ),
    ),
    (
      'exactly 3600 XP is level 9, 0 / 900; neither today nor yesterday '
          'logged is streak 0',
      360,
      4,
      2,
      const XpHeaderData(
        level: 9,
        xpIntoLevel: 0,
        xpForNextLevel: 900,
        logStreak: 0,
      ),
    ),
    (
      '4600 XP is level 10, 100 / 1000',
      460,
      3,
      0,
      const XpHeaderData(
        level: 10,
        xpIntoLevel: 100,
        xpForNextLevel: 1000,
        logStreak: 3,
      ),
    ),
  ]) {
    test(name, () {
      final s = snapshotOf(
        loggedDays: days,
        streak: streak,
        endDaysAgo: endDaysAgo,
        now: now,
        clock: clock,
      );
      expect(read(AsyncData(s)).requireValue, expected);
    });
  }

  test('a fresh user is level 1, 0 / 100 XP, no streak', () {
    final s = snapshotOf(loggedDays: 0, streak: 0, now: now, clock: clock);
    expect(
      read(AsyncData(s)).requireValue,
      const XpHeaderData(
        level: 1,
        xpIntoLevel: 0,
        xpForNextLevel: 100,
        logStreak: 0,
      ),
    );
  });

  test('loading passes through', () {
    expect(read(const AsyncLoading()).isLoading, isTrue);
    expect(read(const AsyncLoading()).hasValue, isFalse);
  });

  test('an error passes through', () {
    final value = read(AsyncError(StateError('boom'), StackTrace.empty));
    expect(value.hasError, isTrue);
    expect(value.error, isA<StateError>());
  });

  test('a StateError from totalXp (a missing limit) is an error', () {
    // A budget with a debit but no limit row at all: the closed September
    // window needs a limit that does not exist.
    final s = GameSnapshot(
      transactions: [tx('t', istMs(2026, 9, 10, 12))],
      budgets: [
        Budget(
          id: 'b',
          categoryId: 'food',
          currency: 'INR',
          carryPenalty: false,
          startedAt: istMs(2026, 8, 1),
        ),
      ],
      limits: const [],
      resets: const [],
      periods: const {},
      settings: AppSettings(),
      nowUtcMs: now,
      clock: clock,
    );
    expect(() => totalXp(s, s.nowUtcMs), throwsStateError);
    final value = read(AsyncData(s));
    expect(value.hasError, isTrue);
    expect(value.error, isA<StateError>());
  });
}
