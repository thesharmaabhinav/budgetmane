import '../../ledger/model/category.dart';
import 'budget_view.dart';
import 'hp_band.dart';

/// What a Budget card shows for one active budget with a current period:
/// its [view], its [category], the local dates left in the period and the
/// health band. Derived in memory and never stored (AD-2).
final class BudgetCardData {
  const BudgetCardData({
    required this.view,
    required this.category,
    required this.daysLeft,
    required this.band,
  });

  /// The budget's derived values; its period fields are always filled.
  final BudgetView view;

  final Category category;

  /// The local dates from today through the period's last local date; 1 is
  /// the last day.
  final int daysLeft;

  final HpBand band;

  @override
  bool operator ==(Object other) =>
      other is BudgetCardData &&
      other.view == view &&
      other.category == category &&
      other.daysLeft == daysLeft &&
      other.band == band;

  @override
  int get hashCode => Object.hash(view, category, daysLeft, band);

  @override
  String toString() =>
      'BudgetCardData(${category.name}, $view, $daysLeft days left, $band)';
}
