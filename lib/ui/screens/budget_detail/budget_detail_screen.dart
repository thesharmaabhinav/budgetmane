import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../domain/budget/model/budget_card_data.dart';
import '../../../l10n/app_localizations.dart';
import '../../../state/budget/budget_detail_provider.dart';
import '../../../state/budget/budgets_provider.dart';
import '../../../state/budget/needs_rate_provider.dart';
import '../../../state/transactions/transactions_provider.dart';
import '../../shell/shell_insets.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_tokens.dart';
import '../../theme/app_typography.dart';
import '../../widgets/headers/back_header.dart';
import '../../widgets/health_bar.dart';
import '../../widgets/status_chip.dart';
import '../../widgets/transaction_row.dart';
import '../transaction_sheet/deleted_snackbar.dart';
import '../transaction_sheet/transaction_sheet.dart';

/// One active budget in full, pushed onto the current tab from a Budgets
/// card or a Home health bar: a [BackHeader] with the category name, then
///
/// 1. the header: period dates, HP in `moneyHero`, the summary line, the
///    band label, the streak and the [HealthBar];
/// 2. carry: the debt carried from the previous period, when any, and the
///    carry switch;
/// 3. past periods, newest first, each with a [StatusChip];
/// 4. "Not counted yet": rows that need a rate, shown only when there are
///    any. A tap opens the edit sheet.
///
/// When the budget is gone, ended or has no current period it shows
/// `budgetDetailUnavailable`; a load failure shows `budgetLoadFailed`.
class BudgetDetailScreen extends ConsumerStatefulWidget {
  const BudgetDetailScreen({super.key, required this.budgetId});

  final String budgetId;

  /// The route that shows the budget [budgetId].
  static Route<void> route(String budgetId) => MaterialPageRoute<void>(
    builder: (_) => BudgetDetailScreen(budgetId: budgetId),
  );

  /// Keys, for tests.
  static const Key periodKey = ValueKey('budgetDetailPeriod');
  static const Key heroKey = ValueKey('budgetDetailHero');
  static const Key summaryKey = ValueKey('budgetDetailSummary');
  static const Key bandKey = ValueKey('budgetDetailBand');
  static const Key streakKey = ValueKey('budgetDetailStreak');
  static const Key carriedKey = ValueKey('budgetDetailCarried');
  static const Key carrySwitchKey = ValueKey('budgetDetailCarrySwitch');
  static const Key carryErrorKey = ValueKey('budgetDetailCarryError');
  static const Key pastEmptyKey = ValueKey('budgetDetailPastEmpty');
  static const Key notCountedKey = ValueKey('budgetDetailNotCounted');
  static const Key unavailableKey = ValueKey('budgetDetailUnavailable');
  static const Key errorKey = ValueKey('budgetDetailError');
  static Key pastRowKey(int startUtcMs) =>
      ValueKey('budgetDetailPast$startUtcMs');
  static Key notCountedRowKey(String id) =>
      ValueKey('budgetDetailNotCounted$id');

  @override
  ConsumerState<BudgetDetailScreen> createState() => _BudgetDetailScreenState();
}

class _BudgetDetailScreenState extends ConsumerState<BudgetDetailScreen> {
  /// The carry value asked for, shown (with the switch disabled) until the
  /// snapshot reports it or the save fails.
  bool? _pendingCarry;

  /// Whether a carry save is in flight.
  bool _saving = false;
  bool _carryFailed = false;

  Future<void> _setCarry(bool value) async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _pendingCarry = value;
      _carryFailed = false;
    });
    var failed = true;
    try {
      await ref
          .read(budgetsProvider.notifier)
          .setCarryPenalty(widget.budgetId, value);
      failed = false;
    } on Object {
      // Any failure, Exception or Error, shows budgetCarrySaveFailed.
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
          if (failed) {
            _pendingCarry = null;
            _carryFailed = true;
          }
        });
      }
    }
  }

  Future<void> _edit(TransactionListItem item) async {
    final outcome = await showTransactionSheet(context, editing: item);
    if (outcome is TransactionDeleted && mounted) {
      showDeletedSnackbar(context, ref, outcome.transaction);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final result = ref.watch(budgetDetailProvider(widget.budgetId));
    final detail = result.value;
    final message = AppTypography.body.copyWith(color: colors.inkSecondary);

    final List<Widget> body;
    if (result.hasError) {
      body = [
        Semantics(
          liveRegion: true,
          child: Text(
            l10n.budgetLoadFailed,
            key: BudgetDetailScreen.errorKey,
            style: message,
          ),
        ),
      ];
    } else if (detail != null) {
      body = [
        ..._header(context, detail),
        const SizedBox(height: AppSpacing.s6),
        ..._carry(context, detail),
        const SizedBox(height: AppSpacing.s6),
        ..._past(context, detail),
        if (detail.notCounted.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.s6),
          ..._notCounted(context, detail),
        ],
      ];
    } else if (result.hasValue) {
      body = [
        Semantics(
          liveRegion: true,
          child: Text(
            l10n.budgetDetailUnavailable,
            key: BudgetDetailScreen.unavailableKey,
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
          BackHeader(title: detail?.card.category.name ?? l10n.budgetTitle),
          const SizedBox(height: AppSpacing.s4),
          ...body,
        ],
      ),
    );
  }

  List<Widget> _header(BuildContext context, BudgetDetail detail) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final locale = l10n.localeName;
    final dates = DateFormat.MMMd(locale);
    final BudgetCardData card = detail.card;
    final view = card.view;
    final hp = view.hp!;
    final inDebt = hp.amountMinor < 0;
    final hpText = formatMoney(hp, locale);
    final maxText = formatMoney(view.maxHp!, locale);
    final days = card.daysLeft <= 1
        ? l10n.budgetLastDay
        : l10n.budgetDaysLeft(card.daysLeft);
    final meta = AppTypography.meta.copyWith(color: colors.inkSecondary);

    return [
      Text(
        l10n.budgetDetailPeriod(
          dates.format(detail.periodDates.first),
          dates.format(detail.periodDates.last),
        ),
        key: BudgetDetailScreen.periodKey,
        style: meta,
      ),
      const SizedBox(height: AppSpacing.s1),
      Text(
        inDebt ? l10n.budgetDetailDebtHp(hpText) : hpText,
        key: BudgetDetailScreen.heroKey,
        style: AppTypography.moneyHero.copyWith(color: colors.inkPrimary),
      ),
      const SizedBox(height: AppSpacing.s1),
      Text(
        inDebt
            ? l10n.budgetDetailDebtSummary(maxText, days)
            : l10n.budgetDetailSummary(maxText, days),
        key: BudgetDetailScreen.summaryKey,
        style: AppTypography.body.copyWith(color: colors.inkSecondary),
      ),
      const SizedBox(height: AppSpacing.s2),
      Wrap(
        spacing: AppSpacing.s4,
        runSpacing: AppSpacing.s1,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            l10n.budgetBandLabel(card.band.name),
            key: BudgetDetailScreen.bandKey,
            style: AppTypography.headline.copyWith(color: colors.inkPrimary),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                PhosphorIconsRegular.fire,
                size: AppIconSize.small.value,
                color: colors.inkPrimary,
              ),
              const SizedBox(width: AppSpacing.s1),
              Flexible(
                child: Text(
                  l10n.budgetDetailStreak(view.periodStreak),
                  key: BudgetDetailScreen.streakKey,
                  style: meta,
                ),
              ),
            ],
          ),
        ],
      ),
      const SizedBox(height: AppSpacing.s4),
      HealthBar(data: card),
    ];
  }

  List<Widget> _carry(BuildContext context, BudgetDetail detail) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final view = detail.card.view;
    final carried = view.carried;
    final from = detail.carriedFrom;
    final dates = DateFormat.MMMd(l10n.localeName);
    final stored = view.budget.carryPenalty;
    // The saved value has reached the snapshot: stop showing the request.
    if (!_saving && _pendingCarry == stored) _pendingCarry = null;
    return [
      if (from != null && carried != null && carried.amountMinor > 0) ...[
        Text(
          l10n.budgetCarriedFrom(
            formatMoney(carried, l10n.localeName),
            dates.format(from.first),
            dates.format(from.last),
          ),
          key: BudgetDetailScreen.carriedKey,
          style: AppTypography.body.copyWith(color: colors.inkPrimary),
        ),
        const SizedBox(height: AppSpacing.s2),
      ],
      _CarryToggle(
        value: _pendingCarry ?? stored,
        onChanged: _pendingCarry == null ? _setCarry : null,
      ),
      if (_carryFailed)
        Semantics(
          liveRegion: true,
          child: Text(
            l10n.budgetCarrySaveFailed,
            key: BudgetDetailScreen.carryErrorKey,
            style: AppTypography.meta.copyWith(color: colors.inkPrimary),
          ),
        ),
    ];
  }

  List<Widget> _past(BuildContext context, BudgetDetail detail) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final locale = l10n.localeName;
    final dates = DateFormat.MMMd(locale);
    return [
      _SectionLabel(l10n.budgetPastPeriods),
      const SizedBox(height: AppSpacing.s2),
      if (detail.past.isEmpty)
        Text(
          l10n.budgetPastPeriodsEmpty,
          key: BudgetDetailScreen.pastEmptyKey,
          style: AppTypography.body.copyWith(color: colors.inkSecondary),
        )
      else
        for (final item in detail.past)
          MergeSemantics(
            key: BudgetDetailScreen.pastRowKey(item.period.period.startUtcMs),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.s2),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: AppSpacing.s2,
                    runSpacing: AppSpacing.s1,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        l10n.budgetPeriodRange(
                          dates.format(item.dates.first),
                          dates.format(item.dates.last),
                        ),
                        style: AppTypography.headline.copyWith(
                          color: colors.inkPrimary,
                        ),
                      ),
                      StatusChip(status: item.period.status),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.s1 / 2),
                  Text(
                    l10n.budgetPastPeriodMeta(
                      formatMoney(item.period.limit, locale),
                      formatMoney(item.period.netSpend, locale),
                    ),
                    style: AppTypography.meta.copyWith(
                      color: colors.inkSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
    ];
  }

  List<Widget> _notCounted(BuildContext context, BudgetDetail detail) {
    final l10n = AppLocalizations.of(context);
    return [
      _SectionLabel(
        l10n.budgetNotCounted,
        key: BudgetDetailScreen.notCountedKey,
      ),
      const SizedBox(height: AppSpacing.s2),
      for (final item in detail.notCounted)
        Consumer(
          builder: (context, ref, _) => TransactionTile(
            key: BudgetDetailScreen.notCountedRowKey(item.transaction.id),
            transaction: item.transaction,
            localDate: item.localOccurredAt,
            category: detail.card.category,
            onTap: () => _edit(item),
            needsRateCurrency: ref.watch(
              needsRateCurrencyProvider(item.transaction),
            ),
          ),
        ),
    ];
  }
}

/// A section label in `labelCaps`, read by TalkBack as a header.
class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      container: true,
      header: true,
      child: Text(
        text.toUpperCase(),
        style: AppTypography.labelCaps.copyWith(color: colors.inkSecondary),
      ),
    );
  }
}

/// The carry switch with `budgetCarry` and `budgetCarryHint` beneath, read
/// by TalkBack as one toggle. Disabled while [onChanged] is null.
class _CarryToggle extends StatelessWidget {
  const _CarryToggle({required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final onChanged = this.onChanged;
    return MergeSemantics(
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onChanged == null ? null : () => onChanged(!value),
          borderRadius: BorderRadius.circular(AppRadius.md),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: AppSpacing.touchMin),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.s2),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.budgetCarry,
                          style: AppTypography.body.copyWith(
                            color: colors.inkPrimary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.s1 / 2),
                        Text(
                          l10n.budgetCarryHint,
                          style: AppTypography.meta.copyWith(
                            color: colors.inkSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpacing.s3),
                  Switch(
                    key: BudgetDetailScreen.carrySwitchKey,
                    value: value,
                    onChanged: onChanged,
                    activeThumbColor: colors.onEmber,
                    activeTrackColor: colors.ember,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
