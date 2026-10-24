import '../../money/model/money.dart';
import '../../time/model/time_range.dart';
import '../model/category.dart';
import '../model/category_breakdown.dart';
import '../model/transaction.dart';
import '../model/transaction_direction.dart';
import 'counted.dart';

/// The counted totals of [ledger] over [range] per category, one
/// [CategoryBreakdown] per direction and currency.
///
/// A row counts iff [isCounted] and [range] contains its `occurredAt`
/// (half-open), and its `categoryId` is in [categories] (archived ones
/// included; unknown ids are skipped). Each row adds its original `amount`,
/// never `converted`, with `Money.+` only, so currencies and directions never
/// mix (AD-4).
///
/// Breakdowns come debits first, then credits; within a direction
/// [leadingCurrency] first, then the other currencies by ISO code. Within a
/// breakdown totals are descending, then by category name, then by id. Zero
/// totals and empty breakdowns are left out.
///
/// Throws `MoneyOverflowError` when a total does not fit in 64 bits.
List<CategoryBreakdown> categoryTotals(
  Iterable<Transaction> ledger,
  TimeRange range, {
  required Map<String, Category> categories,
  required String leadingCurrency,
}) {
  // direction -> currency -> categoryId -> total
  final sums = <TransactionDirection, Map<String, Map<String, Money>>>{};
  for (final t in ledger) {
    if (!isCounted(t) || !range.contains(t.occurredAt)) continue;
    if (!categories.containsKey(t.categoryId)) continue;
    final byCategory = sums
        .putIfAbsent(t.direction, () => {})
        .putIfAbsent(t.amount.currency, () => {});
    final sum = byCategory[t.categoryId];
    byCategory[t.categoryId] = sum == null ? t.amount : sum + t.amount;
  }

  final result = <CategoryBreakdown>[];
  for (final direction in const [
    TransactionDirection.debit,
    TransactionDirection.credit,
  ]) {
    final byCurrency = sums[direction];
    if (byCurrency == null) continue;
    final codes = byCurrency.keys.toList()
      ..sort((a, b) {
        if (a == b) return 0;
        if (a == leadingCurrency) return -1;
        if (b == leadingCurrency) return 1;
        return a.compareTo(b);
      });
    for (final code in codes) {
      final totals = [
        for (final e in byCurrency[code]!.entries)
          if (e.value.amountMinor != 0)
            CategoryTotal(categories[e.key]!, e.value),
      ]..sort(_byTotalThenName);
      if (totals.isEmpty) continue;
      result.add(CategoryBreakdown(direction, code, totals));
    }
  }
  return result;
}

int _byTotalThenName(CategoryTotal a, CategoryTotal b) {
  final byTotal = b.total.amountMinor.compareTo(a.total.amountMinor);
  if (byTotal != 0) return byTotal;
  final byName = a.category.name.compareTo(b.category.name);
  if (byName != 0) return byName;
  return a.category.id.compareTo(b.category.id);
}
