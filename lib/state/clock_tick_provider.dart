import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/time/model/clock.dart';
import '../domain/time/rules/local_time.dart';
import 'clock_provider.dart';
import 'settings/settings_provider.dart';
import 'time_change_provider.dart';

/// The first local midnight strictly after [nowUtcMs], in UTC epoch ms, in
/// [clock]'s zone.
///
/// Every calendar boundary and grace end is a local midnight, so one tick at
/// this instant re-derives all of them. A midnight skipped by DST resolves to
/// the first valid local instant after it, as in [localMidnightUtcMs].
int nextLocalMidnightUtcMs(int nowUtcMs, Clock clock) {
  final today = localWallClock(nowUtcMs, clock);
  for (var days = 1; ; days++) {
    final midnight = localMidnightUtcMs(
      today.year,
      today.month,
      today.day + days,
      clock,
    );
    if (midnight > nowUtcMs) return midnight;
  }
}

/// "Now" for every derived game and budget value, in UTC epoch ms.
///
/// It reads [clockProvider] when built and again when it ticks: at the next
/// local midnight (one [Timer], rescheduled after each tick), when the app
/// resumes, and on each event of [timeChangeProvider]. It rebuilds, and so
/// reschedules, when `periodStartDay` changes. Never persisted (AD-2).
final clockTickProvider = NotifierProvider<ClockTickNotifier, int>(
  ClockTickNotifier.new,
);

class ClockTickNotifier extends Notifier<int> {
  Timer? _timer;

  @override
  int build() {
    final clock = ref.watch(clockProvider);
    ref.watch(settingsProvider.select((s) => s.periodStartDay));
    final lifecycle = AppLifecycleListener(onResume: refresh);
    final timeChanges = ref.watch(timeChangeProvider).listen((_) => refresh());
    ref.onDispose(() {
      _timer?.cancel();
      _timer = null;
      lifecycle.dispose();
      timeChanges.cancel();
    });
    final now = clock.nowUtcMs();
    _schedule(now, clock);
    return now;
  }

  /// Reads the clock now and reschedules the midnight timer.
  void refresh() {
    if (!ref.mounted) return;
    final clock = ref.read(clockProvider);
    final now = clock.nowUtcMs();
    _schedule(now, clock);
    state = now;
  }

  void _schedule(int nowUtcMs, Clock clock) {
    _timer?.cancel();
    final delay = nextLocalMidnightUtcMs(nowUtcMs, clock) - nowUtcMs;
    _timer = Timer(Duration(milliseconds: delay), refresh);
  }
}
