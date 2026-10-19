import '../../errors/model/currency_mismatch_error.dart';
import '../../errors/model/invalid_amount_error.dart';
import '../../money/model/money.dart';

/// One version of a budget's limit (the `budget_limits` table).
///
/// Versions are insert-only; a version applies from [effectiveFrom] (UTC
/// epoch ms) until the next one.
final class BudgetLimit {
  /// [budgetCurrency] is the owning budget's currency; it is checked, not
  /// stored.
  ///
  /// Throws [CurrencyMismatchError] when [limit] is in another currency, and
  /// [InvalidAmountError] when it is not above 0.
  BudgetLimit({
    required this.budgetId,
    required this.limit,
    required this.effectiveFrom,
    required String budgetCurrency,
  }) {
    if (limit.currency != budgetCurrency) {
      throw CurrencyMismatchError(budgetCurrency, limit.currency);
    }
    if (limit.amountMinor <= 0) {
      throw InvalidAmountError('${limit.amountMinor}');
    }
  }

  final String budgetId;
  final Money limit;
  final int effectiveFrom;

  @override
  bool operator ==(Object other) =>
      other is BudgetLimit &&
      other.budgetId == budgetId &&
      other.limit == limit &&
      other.effectiveFrom == effectiveFrom;

  @override
  int get hashCode => Object.hash(budgetId, limit, effectiveFrom);

  @override
  String toString() => 'BudgetLimit($budgetId, $limit, from $effectiveFrom)';
}
