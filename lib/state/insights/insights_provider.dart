import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/ledger/model/category.dart';
import '../../domain/ledger/model/category_breakdown.dart';
import '../../domain/ledger/model/period_totals.dart';
import '../../domain/ledger/rules/category_totals.dart';
import '../../domain/ledger/rules/totals.dart';
import '../../domain/time/model/clock.dart';
import '../../domain/time/model/range_kind.dart';
import '../../domain/time/model/time_range.dart';
import '../../domain/time/rules/local_time.dart';
import '../../domain/time/rules/ranges.dart';
import '../budget/budget_detail_provider.dart';
import '../categories/categories_provider.dart';
import '../clock_provider.dart';
import '../game_snapshot_provider.dart';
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

/// One range's counted totals and category breakdowns with its local dates.
/// Derived in memory from the ledger and never stored (AD-2).
final class InsightsTotals {
  InsightsTotals({
    required this.kind,
    required this.range,
    required this.dates,
    required this.crossesYear,
    required this.totals,
    required List<CategoryBreakdown> breakdowns,
  }) : breakdowns = List.unmodifiable(breakdowns);

  final RangeKind kind;

  /// The range itself, half-open, in UTC epoch ms.
  final TimeRange range;

  /// The range's first and last local dates.
  final LocalDates dates;

  /// Whether [dates] fall in different years, so both show their year.
  final bool crossesYear;

  /// Counted debits and credits per currency, the default currency first.
  final PeriodTotals totals;

  /// Counted totals per category, one breakdown per direction and currency:
  /// debits first, the default currency first within a direction.
  final List<CategoryBreakdown> breakdowns;

  @override
  bool operator ==(Object other) {
    if (other is! InsightsTotals ||
        other.kind != kind ||
        other.range != range ||
        other.dates != dates ||
        other.crossesYear != crossesYear ||
        other.totals != totals ||
        other.breakdowns.length != breakdowns.length) {
      return false;
    }
    for (var i = 0; i < breakdowns.length; i++) {
      if (other.breakdowns[i] != breakdowns[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(
    kind,
    range,
    dates,
    crossesYear,
    totals,
    Object.hashAll(breakdowns),
  );

  @override
  String toString() =>
      'InsightsTotals($kind, $range, $dates, crossesYear: $crossesYear, '
      '$totals, $breakdowns)';
}

/// The [InsightsTotals] of the [RangeKind] range containing the game
/// snapshot's "now" (AD-8), so it rolls at local midnight and agrees with the
/// budget bars after a reset.
///
/// Month is `RangeKind.period`, driven by `periodStartDay`. Loading while the
/// snapshot loads, and its error while the snapshot fails. Recomputed on
/// every ledger emission and whenever that "now", `periodStartDay`,
/// `defaultCurrency` (the leading currency) or the categories change. While
/// the categories load the breakdowns are empty; a categories error is this
/// provider's error. Not auto-disposed, so a range already visited keeps its
/// value and switching back does not blank the screen. A failed read or an
/// overflowing total is not retried, so the error reaches the UI at once.
final insightsTotalsProvider = StreamProvider.family<InsightsTotals, RangeKind>(
  retry: (_, _) => null,
  (ref, kind) {
    final clock = ref.watch(clockProvider);
    final snapshotNow = ref.watch(
      gameSnapshotProvider.select((s) => s.whenData((g) => g.nowUtcMs)),
    );
    final periodStartDay = ref.watch(
      settingsProvider.select((s) => s.periodStartDay),
    );
    final leadingCurrency = ref.watch(
      settingsProvider.select((s) => s.defaultCurrency),
    );
    final categoriesValue = ref.watch(categoriesProvider);
    if (snapshotNow.hasError) {
      return Stream.error(snapshotNow.error!, snapshotNow.stackTrace);
    }
    final now = snapshotNow.value;
    if (now == null) return const Stream.empty();
    if (categoriesValue.hasError) {
      return Stream.error(categoriesValue.error!, categoriesValue.stackTrace);
    }
    final categories = <String, Category>{
      for (final c in categoriesValue.value ?? const <Category>[]) c.id: c,
    };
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
        range: range,
        dates: LocalDates(first, last),
        crossesYear: first.year != last.year,
        totals: totalsFor(ledger, range, leadingCurrency: leadingCurrency),
        breakdowns: categoryTotals(
          ledger,
          range,
          categories: categories,
          leadingCurrency: leadingCurrency,
        ),
      );
    });
  },
);

/// The local date of [utcMs], as a local [DateTime] at midnight.
DateTime _localDate(int utcMs, Clock clock) {
  final wall = localWallClock(utcMs, clock);
  return DateTime(wall.year, wall.month, wall.day);
}
