import '../../money/model/money.dart';
import '../../time/model/time_range.dart';
import 'period_status.dart';

/// One closed period of a budget, as the past-periods list shows it.
/// Derived from the ledger and never stored (AD-2).
final class PastPeriod {
  const PastPeriod({
    required this.period,
    required this.limit,
    required this.netSpend,
    required this.hp,
    required this.status,
  });

  final TimeRange period;

  /// The limit version that applied to [period].
  final Money limit;

  /// Counted debits minus credits in [period], floored at 0.
  final Money netSpend;

  /// Max HP (with any carry) minus [netSpend]; negative in debt.
  final Money hp;

  final PeriodStatus status;

  @override
  bool operator ==(Object other) =>
      other is PastPeriod &&
      other.period == period &&
      other.limit == limit &&
      other.netSpend == netSpend &&
      other.hp == hp &&
      other.status == status;

  @override
  int get hashCode => Object.hash(period, limit, netSpend, hp, status);

  @override
  String toString() =>
      'PastPeriod($period, limit $limit, spent $netSpend, hp $hp, $status)';
}
