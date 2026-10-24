import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/ledger/model/period_totals.dart';
import '../../domain/ledger/rules/totals.dart';
import '../../domain/time/model/clock.dart';
import '../../domain/time/model/range_kind.dart';
import '../../domain/time/rules/local_time.dart';
import '../../domain/time/rules/ranges.dart';
import '../budget/budget_detail_provider.dart';
import '../clock_provider.dart';
import '../clock_tick_provider.dart';
import '../settings/settings_provider.dart';
import '../transactions/transactions_provider.dart';

/// The range Insights shows: Week, Month (the budget period) or Year.
/// Defaults to Month and lives for the session, so it survives tab switches.
final insightsRangeProvider =
    NotifierProvider<InsightsRangeNotifier, RangeKind>(
      InsightsRangeNotifier.new,
    );

class InsightsRangeNotifier extends Notifier<RangeKind> {
  @override
  RangeKind build() => RangeKind.period;

  /// Shows [kind] from now on.
  void select(RangeKind kind) => state = kind;
}

/// One range's counted totals with its local dates. Derived in memory from
/// the ledger and never stored (AD-2).
final class InsightsTotals {
  const InsightsTotals({
    required this.kind,
    required this.dates,
    required this.crossesYear,
    required this.totals,
  });

  final RangeKind kind;

  /// The range's first and last local dates.
  final LocalDates dates;

  /// Whether [dates] fall in different years, so both show their year.
  final bool crossesYear;

  /// Counted debits and credits per currency, the default currency first.
  final PeriodTotals totals;

  @override
  bool operator ==(Object other) =>
      other is InsightsTotals &&
      other.kind == kind &&
      other.dates == dates &&
      other.crossesYear == crossesYear &&
      other.totals == totals;

  @override
  int get hashCode => Object.hash(kind, dates, crossesYear, totals);

  @override
  String toString() =>
      'InsightsTotals($kind, $dates, crossesYear: $crossesYear, $totals)';
}

/// The [InsightsTotals] of the [RangeKind] range containing "now"
/// ([clockTickProvider], so it rolls at local midnight).
///
/// Month is `RangeKind.period`, driven by `periodStartDay`. Recomputed on
/// every ledger emission and whenever the tick, `periodStartDay` or
/// `defaultCurrency` (the leading currency) changes. Not auto-disposed, so a
/// range already visited keeps its value and switching back does not blank
/// the screen. A failed read or an overflowing total is not retried, so the
/// error reaches the UI at once.
final insightsTotalsProvider = StreamProvider.family<InsightsTotals, RangeKind>(
  retry: (_, _) => null,
  (ref, kind) {
    final clock = ref.watch(clockProvider);
    final now = ref.watch(clockTickProvider);
    final periodStartDay = ref.watch(
      settingsProvider.select((s) => s.periodStartDay),
    );
    final leadingCurrency = ref.watch(
      settingsProvider.select((s) => s.defaultCurrency),
    );
    return ref.watch(transactionRepositoryProvider).watchAll().map((ledger) {
      final range = rangeFor(
        kind,
        now,
        periodStartDay: periodStartDay,
        clock: clock,
      );
      final first = _localDate(range.startUtcMs, clock);
      final last = _localDate(range.endUtcMs - 1, clock);
      return InsightsTotals(
        kind: kind,
        dates: LocalDates(first, last),
        crossesYear: first.year != last.year,
        totals: totalsFor(ledger, range, leadingCurrency: leadingCurrency),
      );
    });
  },
);

/// The local date of [utcMs], as a local [DateTime] at midnight.
DateTime _localDate(int utcMs, Clock clock) {
  final wall = localWallClock(utcMs, clock);
  return DateTime(wall.year, wall.month, wall.day);
}
