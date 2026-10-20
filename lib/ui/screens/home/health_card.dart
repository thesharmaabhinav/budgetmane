import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/budget/model/budget_card_data.dart';
import '../../../domain/budget/model/home_health_data.dart';
import '../../../domain/budget/model/hp_band.dart';
import '../../../l10n/app_localizations.dart';
import '../../../state/budget/budgets_provider.dart';
import '../../../state/budget/home_health_provider.dart';
import '../../shell/registrations.dart';
import '../../shell/shell_navigation.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_tokens.dart';
import '../../theme/app_typography.dart';
import '../../widgets/buttons/secondary_button.dart';
import '../../widgets/health_bar.dart';
import '../budget_sheet/budget_sheet.dart';

/// Home's `healthCard` slot: a `surface-raised` card with the "OVERALL
/// HEALTH" label, the overall percent in `display` colored by band with a
/// text band label beside it, then every active [HealthBar]. Tapping a bar
/// opens the Budgets tab.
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
      children = data.overall == null
          ? _empty(context, ref)
          : _budgets(context, data);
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

  List<Widget> _budgets(BuildContext context, HomeHealthData data) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final band = data.band!;
    final percent = data.percent!;
    final bandColor = switch (band) {
      HpBand.healthy => colors.hpHealthy,
      HpBand.low => colors.hpLow,
      HpBand.debt => colors.hpDebt,
    };
    return [
      Semantics(
        container: true,
        header: true,
        excludeSemantics: true,
        label: l10n.budgetOverallSemantics(percent, l10n.budgetBand(band.name)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.budgetOverallTitle.toUpperCase(),
              style: AppTypography.labelCaps.copyWith(
                color: colors.inkSecondary,
              ),
            ),
            const SizedBox(height: AppSpacing.s2),
            Wrap(
              spacing: AppSpacing.s3,
              runSpacing: AppSpacing.s1,
              crossAxisAlignment: WrapCrossAlignment.end,
              children: [
                Text(
                  l10n.budgetOverallPercent(percent),
                  key: percentKey,
                  style: AppTypography.display.copyWith(color: bandColor),
                ),
                Text(
                  l10n.budgetBandLabel(band.name),
                  key: bandKey,
                  style: AppTypography.headline.copyWith(
                    color: colors.inkSecondary,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      for (final BudgetCardData bar in data.bars) ...[
        const SizedBox(height: AppSpacing.s4),
        _TappableBar(key: barKey(bar.view.budget.id), data: bar),
      ],
    ];
  }
}

/// A [HealthBar] that opens the Budgets tab when tapped. Story 2.8
/// retargets [_open] to Budget detail.
class _TappableBar extends StatelessWidget {
  const _TappableBar({super.key, required this.data});

  final BudgetCardData data;

  void _open(BuildContext context) =>
      ShellNavigation.maybeOf(context)?.selectTab(TabId.budgets);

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
