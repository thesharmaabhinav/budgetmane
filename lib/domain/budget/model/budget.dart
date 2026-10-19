import '../../errors/model/invalid_currency_error.dart';
import '../../money/model/iso4217.dart';

/// A budget on one category in one currency (the `budgets` table).
///
/// [categoryId] and [currency] never change; [currency] comes from the first
/// limit. "Delete" sets [endedAt]. [startedAt] and [endedAt] are UTC epoch ms.
final class Budget {
  /// Throws [InvalidCurrencyError] when [currency] is not an ISO-4217 code.
  Budget({
    required this.id,
    required this.categoryId,
    required this.currency,
    required this.carryPenalty,
    required this.startedAt,
    this.endedAt,
  }) {
    if (!Iso4217.isValid(currency)) throw InvalidCurrencyError(currency);
  }

  final String id;
  final String categoryId;
  final String currency;

  /// Whether overspending in one period shrinks the next period's bar.
  final bool carryPenalty;
  final int startedAt;
  final int? endedAt;

  /// Whether this budget has not been ended.
  bool get isActive => endedAt == null;

  @override
  bool operator ==(Object other) =>
      other is Budget &&
      other.id == id &&
      other.categoryId == categoryId &&
      other.currency == currency &&
      other.carryPenalty == carryPenalty &&
      other.startedAt == startedAt &&
      other.endedAt == endedAt;

  @override
  int get hashCode =>
      Object.hash(id, categoryId, currency, carryPenalty, startedAt, endedAt);

  @override
  String toString() =>
      'Budget($id, category $categoryId, $currency, '
      'carry $carryPenalty, started $startedAt'
      '${isActive ? '' : ', ended $endedAt'})';
}
