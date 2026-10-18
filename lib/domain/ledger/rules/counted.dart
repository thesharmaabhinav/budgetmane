import '../model/transaction.dart';
import '../model/transaction_status.dart';

/// Whether [t] counts toward totals and the Counted filter (AD-5): true iff
/// its status is [TransactionStatus.auto] or [TransactionStatus.manual].
/// Review and ignored rows are never counted.
bool isCounted(Transaction t) => switch (t.status) {
  TransactionStatus.auto || TransactionStatus.manual => true,
  TransactionStatus.review || TransactionStatus.ignored => false,
};
