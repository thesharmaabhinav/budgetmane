import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/ledger/model/ledger_query.dart';
import '../../domain/ledger/model/period_totals.dart';
import '../../domain/ledger/rules/ledger_filter.dart';
import '../../domain/ledger/rules/totals.dart';
import '../../domain/time/model/range_kind.dart';
import '../../domain/time/rules/local_time.dart';
import '../../domain/time/rules/ranges.dart';
import '../clock_provider.dart';
import '../settings/settings_provider.dart';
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

/// This period's counted debit and credit totals per currency, or `null`
/// while the ledger is empty.
///
/// The period comes from `periodStartDay` and the clock's "now", recomputed
/// on every ledger emission and whenever `periodStartDay` or
/// `defaultCurrency` (the leading currency) changes. Nothing is stored.
/// A failed read or an overflowing total is not retried, so the error
/// reaches the UI at once.
final periodTotalsProvider = StreamProvider<PeriodTotals?>(
  retry: (_, _) => null,
  (ref) {
    final clock = ref.watch(clockProvider);
    final periodStartDay = ref.watch(
      settingsProvider.select((s) => s.periodStartDay),
    );
    final leadingCurrency = ref.watch(
      settingsProvider.select((s) => s.defaultCurrency),
    );
    return ref.watch(transactionRepositoryProvider).watchAll().map((ledger) {
      if (ledger.isEmpty) return null;
      final range = rangeFor(
        RangeKind.period,
        clock.nowUtcMs(),
        periodStartDay: periodStartDay,
        clock: clock,
      );
      return totalsFor(ledger, range, leadingCurrency: leadingCurrency);
    });
  },
);
