import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/budget/model/budget_card_data.dart';
import '../../../l10n/app_localizations.dart';
import '../../../state/budget/budgets_provider.dart';
import '../../shell/shell_insets.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_tokens.dart';
import '../../theme/app_typography.dart';
import '../../widgets/budget_card.dart';
import '../../widgets/buttons/secondary_button.dart';
import '../budget_detail/budget_detail_screen.dart';
import '../budget_sheet/budget_sheet.dart';

/// The Budgets tab: one [BudgetCard] per active budget, ordered by category
/// name, then "New budget", which opens the Budget sheet. Tapping a card
/// pushes its Budget detail onto the Budgets tab.
///
/// With no active budgets, `budgetEmpty` shows above the button. When every
/// unarchived category already has an active budget the button is disabled
/// with `budgetAllBudgeted` beneath it. Ended budgets are not shown here.
class BudgetsScreen extends ConsumerWidget {
  const BudgetsScreen({super.key});

  /// Keys, for tests.
  static const Key emptyKey = ValueKey('budgetsEmpty');
  static const Key errorKey = ValueKey('budgetsError');
  static const Key newKey = ValueKey('budgetsNew');
  static const Key allBudgetedKey = ValueKey('budgetsAllBudgeted');
  static Key cardKey(String budgetId) => ValueKey('budgetCard$budgetId');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final cards = ref.watch(budgetCardsProvider);
    final free = ref.watch(budgetableCategoriesProvider).value;
    final list = cards.value;
    final canCreate = free != null && free.isNotEmpty;
    final allBudgeted = free != null && free.isEmpty;
    final message = AppTypography.body.copyWith(color: colors.inkSecondary);

    return ListView(
      padding: ShellInsets.scroll(context),
      children: [
        const SizedBox(height: AppSpacing.s4),
        Semantics(
          header: true,
          child: Text(
            l10n.budgetTitle,
            style: AppTypography.title.copyWith(color: colors.inkPrimary),
          ),
        ),
        const SizedBox(height: AppSpacing.s5),
        if (cards.hasError)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.s4),
            child: Text(l10n.budgetLoadFailed, key: errorKey, style: message),
          )
        else if (list != null && list.isEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.s4),
            child: Text(l10n.budgetEmpty, key: emptyKey, style: message),
          )
        else if (list != null)
          for (final BudgetCardData card in list)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.s3),
              child: BudgetCard(
                key: cardKey(card.view.budget.id),
                data: card,
                onTap: () =>
                    Navigator.of(context)
                        .push(BudgetDetailScreen.route(card.view.budget.id)),
              ),
            ),
        SecondaryButton(
          key: newKey,
          label: l10n.budgetNew,
          onPressed: canCreate ? () => showBudgetSheet(context) : null,
        ),
        if (allBudgeted) ...[
          const SizedBox(height: AppSpacing.s2),
          Text(
            l10n.budgetAllBudgeted,
            key: allBudgetedKey,
            style: AppTypography.meta.copyWith(color: colors.inkSecondary),
          ),
        ],
      ],
    );
  }
}
