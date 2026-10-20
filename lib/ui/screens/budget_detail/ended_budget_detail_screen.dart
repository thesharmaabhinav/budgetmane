import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../l10n/app_localizations.dart';
import '../../../state/budget/ended_budgets_provider.dart';
import '../../shell/shell_insets.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_tokens.dart';
import '../../theme/app_typography.dart';
import '../../widgets/headers/back_header.dart';
import 'past_periods_section.dart';

/// One ended budget, read-only, pushed from "Ended budgets" on the Budgets
/// tab: a [BackHeader] with the category name, "Ended {date}" and its past
/// periods ([PastPeriodsSection]). It has no actions, carry switch or
/// not-counted list.
///
/// When the budget is gone, active or its category unknown it shows
/// `budgetDetailUnavailable`; a load failure shows `budgetLoadFailed`.
class EndedBudgetDetailScreen extends ConsumerWidget {
  const EndedBudgetDetailScreen({super.key, required this.budgetId});

  final String budgetId;

  /// The route that shows the ended budget [budgetId].
  static Route<void> route(String budgetId) => MaterialPageRoute<void>(
    builder: (_) => EndedBudgetDetailScreen(budgetId: budgetId),
  );

  /// Keys, for tests.
  static const Key endedOnKey = ValueKey('endedBudgetEndedOn');
  static const Key unavailableKey = ValueKey('endedBudgetUnavailable');
  static const Key errorKey = ValueKey('endedBudgetError');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final result = ref.watch(endedBudgetDetailProvider(budgetId));
    final detail = result.value;
    final message = AppTypography.body.copyWith(color: colors.inkSecondary);

    final List<Widget> body;
    if (result.hasError) {
      body = [
        Semantics(
          liveRegion: true,
          child: Text(l10n.budgetLoadFailed, key: errorKey, style: message),
        ),
      ];
    } else if (detail != null) {
      final dates = DateFormat.MMMd(l10n.localeName);
      body = [
        Text(
          l10n.budgetEndedOn(dates.format(detail.item.life.last)),
          key: endedOnKey,
          style: AppTypography.body.copyWith(color: colors.inkSecondary),
        ),
        const SizedBox(height: AppSpacing.s6),
        PastPeriodsSection(past: detail.past),
      ];
    } else if (result.hasValue) {
      body = [
        Semantics(
          liveRegion: true,
          child: Text(
            l10n.budgetDetailUnavailable,
            key: unavailableKey,
            style: message,
          ),
        ),
      ];
    } else {
      body = const [];
    }

    return Scaffold(
      backgroundColor: colors.pageBg,
      body: ListView(
        padding: ShellInsets.scroll(context),
        children: [
          BackHeader(title: detail?.item.category.name ?? l10n.budgetTitle),
          const SizedBox(height: AppSpacing.s4),
          ...body,
        ],
      ),
    );
  }
}
