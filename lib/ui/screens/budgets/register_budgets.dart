import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../shell/registrations.dart';
import '../../shell/shell_entries.dart';
import 'budgets_screen.dart';

/// The Budgets tab, between Home and You, rooted at [BudgetsScreen].
void registerBudgets(AppRegistrations r) => r.addTab(
  TabOrder.budgets,
  TabEntry(
    id: TabId.budgets,
    label: (l10n) => l10n.budgetTab,
    regular: PhosphorIconsRegular.heart,
    fill: PhosphorIconsFill.heart,
    root: (_) => const BudgetsScreen(),
  ),
);
