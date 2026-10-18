import '../../money/model/money.dart';
import '../../time/model/time_range.dart';
import '../model/period_totals.dart';
import '../model/transaction.dart';
import '../model/transaction_direction.dart';
import 'counted.dart';

/// The debit and credit totals of [ledger] over [range], per currency.
///
/// A row counts iff [isCounted] and [range] contains its `occurredAt`
/// (half-open). Each row adds its original `amount`, never `converted`, to
/// the total of that amount's currency, with `Money.+` only, so currencies
/// never mix (AD-4). In each list [leadingCurrency] comes first, then the
/// other currencies by ISO code; zero totals are left out.
///
/// Throws `MoneyOverflowError` when a total does not fit in 64 bits.
PeriodTotals totalsFor(
  Iterable<Transaction> ledger,
  TimeRange range, {
  required String leadingCurrency,
}) {
  final debits = <String, Money>{};
  final credits = <String, Money>{};
  for (final t in ledger) {
    if (!isCounted(t) || !range.contains(t.occurredAt)) continue;
    final sums = switch (t.direction) {
      TransactionDirection.debit => debits,
      TransactionDirection.credit => credits,
    };
    final currency = t.amount.currency;
    final sum = sums[currency];
    sums[currency] = sum == null ? t.amount : sum + t.amount;
  }
  return PeriodTotals(
    debits: _ordered(debits, leadingCurrency),
    credits: _ordered(credits, leadingCurrency),
  );
}

List<Money> _ordered(Map<String, Money> sums, String leadingCurrency) {
  final codes =
      [
        for (final e in sums.entries)
          if (e.value.amountMinor != 0) e.key,
      ]..sort((a, b) {
        if (a == b) return 0;
        if (a == leadingCurrency) return -1;
        if (b == leadingCurrency) return 1;
        return a.compareTo(b);
      });
  return [for (final c in codes) sums[c]!];
}
