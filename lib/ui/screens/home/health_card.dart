import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/budget/model/budget_card_data.dart';
import '../../../domain/budget/model/home_health_data.dart';
import '../../../l10n/app_localizations.dart';
import '../../../state/budget/budgets_provider.dart';
import '../../../state/budget/home_health_provider.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_tokens.dart';
import '../../theme/app_typography.dart';
import '../../widgets/buttons/secondary_button.dart';
import '../../widgets/health_bar.dart';
import '../../widgets/overall_health_header.dart';
import '../budget_detail/budget_detail_screen.dart';
import '../budget_sheet/budget_sheet.dart';

/// Home's `healthCard` slot: a `surface-raised` card with the "OVERALL
/// HEALTH" label, the overall percent in `display` colored by band with a
/// text band label beside it, then every active [HealthBar]. Tapping a bar
/// pushes its Budget detail onto the Home tab.
///
/// With no active budgets it shows `budgetEmpty` and "New budget", which
/// opens the Budget sheet (disabled while no category is free). A load
/// failure shows `budgetLoadFailed`; while loading it shows nothing.
/// TalkBack reads the header as one node, "Overall health, 62 percent,
/// healthy".
class HealthCard extends ConsumerWidget {
  const HealthCard({super.key});

  /// Keys, for tests.
  static const Key emptyKey = ValueKey('healthCardEmpty');
  static const Key errorKey = ValueKey('healthCardError');
  static const Key newKey = ValueKey('healthCardNew');
  static const Key percentKey = ValueKey('healthCardPercent');
  static const Key bandKey = ValueKey('healthCardBand');
  static Key barKey(String budgetId) => ValueKey('healthCardBar$budgetId');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final health = ref.watch(homeHealthProvider);
    final message = AppTypography.body.copyWith(color: colors.inkSecondary);

    final List<Widget> children;
    if (health.hasError) {
      children = [Text(l10n.budgetLoadFailed, key: errorKey, style: message)];
    } else if (health.value case final HomeHealthData data) {
      children = data.overall == null ? _empty(context, ref) : _budgets(data);
    } else {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.s4),
      child: Material(
        color: colors.surfaceRaised,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.s5),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      ),
    );
  }

  List<Widget> _empty(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final free = ref.watch(budgetableCategoriesProvider).value;
    final canCreate = free != null && free.isNotEmpty;
    return [
      Text(
        l10n.budgetEmpty,
        key: emptyKey,
        style: AppTypography.body.copyWith(color: colors.inkSecondary),
      ),
      const SizedBox(height: AppSpacing.s4),
      SecondaryButton(
        key: newKey,
        label: l10n.budgetNew,
        onPressed: canCreate ? () => showBudgetSheet(context) : null,
      ),
    ];
  }

  List<Widget> _budgets(HomeHealthData data) {
    return [
      OverallHealthHeader(
        percent: data.percent!,
        band: data.band!,
        percentKey: percentKey,
        bandKey: bandKey,
      ),
      for (final BudgetCardData bar in data.bars) ...[
        const SizedBox(height: AppSpacing.s4),
        _TappableBar(key: barKey(bar.view.budget.id), data: bar),
      ],
    ];
  }
}

/// A [HealthBar] that pushes its Budget detail onto the current tab when
/// tapped.
class _TappableBar extends StatelessWidget {
  const _TappableBar({super.key, required this.data});

  final BudgetCardData data;

  void _open(BuildContext context) =>
      Navigator.of(context).push(BudgetDetailScreen.route(data.view.budget.id));

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppRadius.md);
    // One TalkBack node: the bar's sentence, as a button.
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: InkWell(
          borderRadius: radius,
          onTap: () => _open(context),
          child: HealthBar(data: data),
        ),
      ),
    );
  }
}
