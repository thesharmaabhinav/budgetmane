import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/ledger/model/ledger_query.dart';
import '../../domain/ledger/rules/ledger_filter.dart';
import '../../domain/time/rules/local_time.dart';
import '../clock_provider.dart';
import '../transactions/transactions_provider.dart';

/// The whole ledger, newest first, each row with its local wall clock.
///
/// A failed read is not retried: a local database that failed once is not
/// expected to recover, so the error reaches the UI at once.
final allTransactionsProvider =
    StreamProvider.autoDispose<List<TransactionListItem>>(
      retry: (_, _) => null,
      (ref) {
        final clock = ref.watch(clockProvider);
        return ref
            .watch(transactionRepositoryProvider)
            .watchAll()
            .map(
              (list) => [
                for (final t in list)
                  TransactionListItem(t, localWallClock(t.occurredAt, clock)),
              ],
            );
      },
    );

/// [allTransactionsProvider] narrowed to the rows that pass a
/// [LedgerQuery], in the same order. Loading and errors pass through.
final filteredTransactionsProvider = Provider.autoDispose
    .family<AsyncValue<List<TransactionListItem>>, LedgerQuery>(
      (ref, query) => ref
          .watch(allTransactionsProvider)
          .whenData(
            (items) => filterLedger(items, query, (i) => i.transaction),
          ),
    );
