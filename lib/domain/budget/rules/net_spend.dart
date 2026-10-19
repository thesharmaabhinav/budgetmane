import '../../ledger/model/transaction.dart';
import '../../ledger/model/transaction_direction.dart';
import '../../ledger/rules/counted.dart';
import '../../money/model/money.dart';
import '../../time/model/time_range.dart';
import '../model/budget.dart';

/// What [t] contributes to [budget] in the budget's currency (AD-5): its
/// `amount` when that is in the budget's currency, otherwise its `converted`
/// when that is, otherwise null.
///
/// Looks only at currency, not at status, category or time.
Money? countedAmount(Transaction t, Budget budget) {
  if (t.amount.currency == budget.currency) return t.amount;
  final converted = t.converted;
  if (converted != null && converted.currency == budget.currency) {
    return converted;
  }
  return null;
}

/// Whether [t] contributes nothing to [budget] for want of an amount in the
/// budget's currency. Derived from currency only and never stored.
bool needsRate(Transaction t, Budget budget) =>
    countedAmount(t, budget) == null;

/// The net counted spend of [budget] over [period] (AD-5), in the budget's
/// currency and floored at 0.
///
/// A row counts iff [isCounted], its category is the budget's, and [period]
/// contains its `occurredAt` (half-open). Debits add and credits subtract
/// their [countedAmount]; rows that [needsRate] add nothing.
///
/// Throws `MoneyOverflowError` when a sum does not fit in 64 bits.
Money netSpend(Budget budget, TimeRange period, Iterable<Transaction> ledger) {
  final zero = Money(0, budget.currency);
  var sum = zero;
  for (final t in ledger) {
    if (!isCounted(t) ||
        t.categoryId != budget.categoryId ||
        !period.contains(t.occurredAt)) {
      continue;
    }
    final amount = countedAmount(t, budget);
    if (amount == null) continue;
    sum = switch (t.direction) {
      TransactionDirection.debit => sum + amount,
      TransactionDirection.credit => sum - amount,
    };
  }
  return sum < zero ? zero : sum;
}
