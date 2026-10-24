import '../../money/model/money.dart';
import 'category.dart';
import 'transaction_direction.dart';

/// One category's counted [total] over a range, in one currency and one
/// direction.
final class CategoryTotal {
  const CategoryTotal(this.category, this.total);

  final Category category;
  final Money total;

  @override
  bool operator ==(Object other) =>
      other is CategoryTotal &&
      other.category == category &&
      other.total == total;

  @override
  int get hashCode => Object.hash(category, total);

  @override
  String toString() => 'CategoryTotal($category, $total)';
}

/// The counted per-category [totals] of one [direction] in one [currency]
/// over a range, largest first. Derived only, never stored (AD-2), and never
/// summed across currencies or directions (AD-4). [totals] is unmodifiable.
final class CategoryBreakdown {
  CategoryBreakdown(this.direction, this.currency, List<CategoryTotal> totals)
    : totals = List.unmodifiable(totals);

  final TransactionDirection direction;
  final String currency;
  final List<CategoryTotal> totals;

  @override
  bool operator ==(Object other) {
    if (other is! CategoryBreakdown ||
        other.direction != direction ||
        other.currency != currency ||
        other.totals.length != totals.length) {
      return false;
    }
    for (var i = 0; i < totals.length; i++) {
      if (other.totals[i] != totals[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(direction, currency, Object.hashAll(totals));

  @override
  String toString() => 'CategoryBreakdown($direction, $currency, $totals)';
}
