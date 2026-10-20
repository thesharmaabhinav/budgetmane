import 'budget_card_data.dart';
import 'hp_band.dart';

/// What Home's health card shows: the overall health of the active budgets
/// with its band and whole percent, then one bar per active budget. Derived
/// in memory and never stored (AD-2).
///
/// With no active budgets, [overall], [band] and [percent] are null.
final class HomeHealthData {
  const HomeHealthData({
    required this.overall,
    required this.band,
    required this.percent,
    required this.bars,
  });

  /// The mean `hpRatio` over active budgets (`overallHealth`), or null when
  /// there are none. May be below 0.
  final double? overall;

  /// The band of [overall] (`hpBandOf`).
  final HpBand? band;

  /// [overall] as a whole percent from 0 to 100 (`healthPercent`).
  final int? percent;

  /// One bar per active budget, in Budgets-tab order.
  final List<BudgetCardData> bars;

  @override
  bool operator ==(Object other) =>
      other is HomeHealthData &&
      other.overall == overall &&
      other.band == band &&
      other.percent == percent &&
      _sameBars(other.bars, bars);

  @override
  int get hashCode => Object.hash(overall, band, percent, Object.hashAll(bars));

  @override
  String toString() =>
      'HomeHealthData($overall, $band, $percent%, ${bars.length} bars)';
}

bool _sameBars(List<BudgetCardData> a, List<BudgetCardData> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
