import 'package:budgetmane/domain/game/model/game_snapshot.dart';
import 'package:budgetmane/domain/game/model/xp_header_data.dart';
import 'package:budgetmane/domain/game/model/you_progress_data.dart';
import 'package:budgetmane/state/game/total_xp_provider.dart';
import 'package:budgetmane/state/game/xp_header_provider.dart';
import 'package:budgetmane/state/game_snapshot_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fixed_clock.dart';
import 'xp_header_provider_test.dart' show istMs, snapshotOf;

void main() {
  final now = istMs(2026, 10, 22, 12);
  final clock = FixedClock(now, offsetAt: fixedZone(ist));

  ProviderContainer containerOf(AsyncValue<GameSnapshot> snapshot) {
    final container = ProviderContainer(
      overrides: [gameSnapshotProvider.overrideWithValue(snapshot)],
    );
    addTearDown(container.dispose);
    return container;
  }

  test('3200 XP total with a 12-day streak', () {
    final s = snapshotOf(loggedDays: 320, streak: 12, now: now, clock: clock);
    final c = containerOf(AsyncData(s));
    expect(c.read(totalXpProvider).requireValue, 3200);
    expect(
      c.read(youProgressProvider).requireValue,
      const YouProgressData(
        header: XpHeaderData(
          level: 8,
          xpIntoLevel: 400,
          xpForNextLevel: 800,
          logStreak: 12,
        ),
        totalXp: 3200,
      ),
    );
  });

  test('a fresh user has 0 XP', () {
    final s = snapshotOf(loggedDays: 0, streak: 0, now: now, clock: clock);
    final c = containerOf(AsyncData(s));
    expect(c.read(totalXpProvider).requireValue, 0);
    expect(c.read(youProgressProvider).requireValue.totalXp, 0);
  });

  test('loading passes through', () {
    final c = containerOf(const AsyncLoading());
    expect(c.read(totalXpProvider).isLoading, isTrue);
    expect(c.read(totalXpProvider).hasValue, isFalse);
    expect(c.read(youProgressProvider).isLoading, isTrue);
  });

  test('an error passes through', () {
    final c = containerOf(AsyncError(StateError('boom'), StackTrace.empty));
    expect(c.read(totalXpProvider).error, isA<StateError>());
    expect(c.read(youProgressProvider).error, isA<StateError>());
  });

  test('YouProgressData has value equality', () {
    const h = XpHeaderData(
      level: 1,
      xpIntoLevel: 0,
      xpForNextLevel: 100,
      logStreak: 0,
    );
    expect(
      const YouProgressData(header: h, totalXp: 5),
      const YouProgressData(header: h, totalXp: 5),
    );
    expect(
      const YouProgressData(header: h, totalXp: 5).hashCode,
      const YouProgressData(header: h, totalXp: 5).hashCode,
    );
    expect(
      const YouProgressData(header: h, totalXp: 5),
      isNot(const YouProgressData(header: h, totalXp: 6)),
    );
  });
}
