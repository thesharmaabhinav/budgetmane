import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/budget/rules/net_spend.dart';
import '../../domain/ledger/model/transaction.dart';
import '../game_snapshot_provider.dart';

/// The currency of the active budget on the transaction's category when the
/// transaction [needsRate] for it, else null: what a "Needs rate" chip
/// names. It ignores the transaction's status, and is null while the
/// snapshot is loading or failed. Derived, never stored.
final needsRateCurrencyProvider = Provider.autoDispose
    .family<String?, Transaction>((ref, t) {
      final budget = ref.watch(
        gameSnapshotProvider.select(
          (s) => s.value?.budgets
              .where((b) => b.isActive && b.categoryId == t.categoryId)
              .firstOrNull,
        ),
      );
      if (budget == null || !needsRate(t, budget)) return null;
      return budget.currency;
    });
