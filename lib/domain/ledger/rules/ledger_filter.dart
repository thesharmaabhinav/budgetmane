import '../model/ledger_query.dart';
import '../model/transaction.dart';
import '../model/transaction_status.dart';
import 'counted.dart';

/// [s] case-folded for search: upper-cased then lower-cased, so final sigma
/// and sigma fold alike, then `ß` becomes `ss`, which Dart does not do.
String foldCase(String s) =>
    s.toUpperCase().toLowerCase().replaceAll('ß', 'ss');

/// Whether [t] passes [query]: its status filter, its category when one is
/// given, its `occurredAt` inside the range when one is given (half-open),
/// its direction and its `amount.currency` (never `converted`) when given,
/// and a folded merchant containing the folded, trimmed search text.
/// Blank text matches every merchant.
bool matchesLedgerQuery(Transaction t, LedgerQuery query) {
  final statusOk = switch (query.status) {
    LedgerStatusFilter.all => true,
    LedgerStatusFilter.counted => isCounted(t),
    LedgerStatusFilter.review => t.status == TransactionStatus.review,
    LedgerStatusFilter.ignored => t.status == TransactionStatus.ignored,
  };
  if (!statusOk) return false;
  final categoryId = query.categoryId;
  if (categoryId != null && t.categoryId != categoryId) return false;
  final range = query.range;
  if (range != null && !range.contains(t.occurredAt)) return false;
  final direction = query.direction;
  if (direction != null && t.direction != direction) return false;
  final currency = query.currency;
  if (currency != null && t.amount.currency != currency) return false;
  final text = query.text.trim();
  if (text.isEmpty) return true;
  return foldCase(t.merchant).contains(foldCase(text));
}

/// The [items] whose transaction (read by [transactionOf]) passes [query],
/// in their given order.
List<T> filterLedger<T>(
  Iterable<T> items,
  LedgerQuery query,
  Transaction Function(T item) transactionOf,
) => [
  for (final item in items)
    if (matchesLedgerQuery(transactionOf(item), query)) item,
];
