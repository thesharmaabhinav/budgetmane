import '../../money/model/money.dart';
import '../../time/model/time_range.dart';
import 'budget.dart';

/// One budget as the UI shows it, derived from a game snapshot and never
/// stored (AD-2).
///
/// The period fields are filled only for an active budget with a period at
/// the snapshot's "now"; otherwise they are all null. [periodStreak] is
/// always computed.
final class BudgetView {
  const BudgetView({
    required this.budget,
    this.period,
    this.limit,
    this.maxHp,
    this.netSpend,
    this.hp,
    this.hpRatio,
    this.carried,
    required this.periodStreak,
  });

  final Budget budget;

  /// The current period.
  final TimeRange? period;

  /// The limit version that applies to [period].
  final Money? limit;

  /// The bar's size: [limit] with any [carried] debt already taken off,
  /// floored at 0.
  final Money? maxHp;

  /// Counted debits minus credits in [period], floored at 0.
  final Money? netSpend;

  /// [maxHp] minus [netSpend]; negative in debt.
  final Money? hp;

  /// `hp / maxHp` clamped to [-1, 1].
  final double? hpRatio;

  /// The debt carried into [period] from the one before it.
  final Money? carried;

  /// Consecutive survived periods ending at the most recent final one.
  final int periodStreak;

  /// Whether the period fields are filled.
  bool get hasPeriod => period != null;

  @override
  bool operator ==(Object other) =>
      other is BudgetView &&
      other.budget == budget &&
      other.period == period &&
      other.limit == limit &&
      other.maxHp == maxHp &&
      other.netSpend == netSpend &&
      other.hp == hp &&
      other.hpRatio == hpRatio &&
      other.carried == carried &&
      other.periodStreak == periodStreak;

  @override
  int get hashCode => Object.hash(
    budget,
    period,
    limit,
    maxHp,
    netSpend,
    hp,
    hpRatio,
    carried,
    periodStreak,
  );

  @override
  String toString() =>
      'BudgetView(${budget.id}, period $period, hp $hp / $maxHp, '
      'ratio $hpRatio, carried $carried, streak $periodStreak)';
}
