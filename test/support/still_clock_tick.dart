import 'package:budgetmane/state/clock_provider.dart';
import 'package:budgetmane/state/clock_tick_provider.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

/// A `clockTickProvider` that reads `clockProvider` once and never schedules
/// its midnight timer.
///
/// For widget tests whose `ProviderContainer` outlives the widget tree: the
/// Budgets tab watches the game snapshot, and the real tick's pending timer
/// would fail the test. Tests of the tick itself use the real provider.
Override stillClockTickOverride() =>
    clockTickProvider.overrideWith(_StillClockTick.new);

class _StillClockTick extends ClockTickNotifier {
  @override
  int build() => ref.watch(clockProvider).nowUtcMs();
}
