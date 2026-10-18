import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/ledger/model/category.dart';
import '../../../l10n/app_localizations.dart';
import '../../../state/categories/categories_provider.dart';
import '../../../state/transactions/transactions_provider.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_tokens.dart';
import '../../theme/app_typography.dart';
import '../../widgets/transaction_row.dart';

/// Home's `recent` slot: a "RECENT" label over the latest transactions, or
/// the empty-ledger message.
class RecentSlot extends ConsumerWidget {
  const RecentSlot({super.key});

  /// Keys, for tests.
  static const Key emptyKey = ValueKey('recentEmpty');
  static Key rowKey(String id) => ValueKey('recentRow$id');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final recent = ref.watch(recentTransactionsProvider);
    final categories = {
      for (final Category c in ref.watch(categoriesProvider).value ?? const [])
        c.id: c,
    };
    final items = recent.value;

    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.s6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            container: true,
            header: true,
            child: Text(
              l10n.ledgerRecent.toUpperCase(),
              style: AppTypography.labelCaps.copyWith(
                color: colors.inkSecondary,
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.s2),
          if (items != null && items.isEmpty)
            Text(
              l10n.ledgerRecentEmpty,
              key: emptyKey,
              style: AppTypography.body.copyWith(color: colors.inkSecondary),
            )
          else if (items != null)
            for (final item in items)
              TransactionTile(
                key: rowKey(item.transaction.id),
                transaction: item.transaction,
                localDate: item.localOccurredAt,
                category: categories[item.transaction.categoryId],
              ),
        ],
      ),
    );
  }
}
