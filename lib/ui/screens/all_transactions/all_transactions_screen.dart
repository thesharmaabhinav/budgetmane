import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../domain/ledger/model/category.dart';
import '../../../domain/ledger/model/ledger_query.dart';
import '../../../domain/ledger/model/transaction_direction.dart';
import '../../../domain/ledger/model/transaction_origin.dart';
import '../../../domain/time/model/time_range.dart';
import '../../../l10n/app_localizations.dart';
import '../../../state/budget/needs_rate_provider.dart';
import '../../../state/categories/categories_provider.dart';
import '../../../state/ledger/ledger_provider.dart';
import '../../../state/transactions/transactions_provider.dart';
import '../../shell/shell_insets.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_tokens.dart';
import '../../theme/app_typography.dart';
import '../../widgets/headers/back_header.dart';
import '../../widgets/swipe_reveal.dart';
import '../../widgets/transaction_row.dart';
import '../transaction_sheet/deleted_snackbar.dart';
import '../transaction_sheet/transaction_sheet.dart';
import '../transaction_sheet/transaction_sheet_parts.dart';

/// The whole ledger, newest first, pushed from Home's "See all": a merchant
/// search that narrows as the user types, status filter chips (All /
/// Counted / Review / Ignored), then the matching rows.
///
/// With [categoryId] only that category's rows show and the header names
/// the category. With [range] only rows whose `occurredAt` falls in it show;
/// with [direction] and [currency] only rows of that direction whose
/// `amount.currency` matches. [rangeLabel], when given, sits under the
/// header and names every such filter. [initialStatus]
/// preselects a status chip; the user can still change it. Rows act as on
/// Home: a tap opens the edit sheet and a manual row's swipe reveals Delete
/// with Undo. There is no add button and no swipe hint here.
class AllTransactionsScreen extends ConsumerStatefulWidget {
  const AllTransactionsScreen({
    super.key,
    this.categoryId,
    this.range,
    this.direction,
    this.currency,
    this.rangeLabel,
    this.initialStatus = LedgerStatusFilter.all,
  });

  /// Limits the list to this category's rows.
  final String? categoryId;

  /// Limits the list to rows in this half-open range.
  final TimeRange? range;

  /// Limits the list to rows of this direction.
  final TransactionDirection? direction;

  /// Limits the list to rows whose `amount` (never `converted`) is in this
  /// currency.
  final String? currency;

  /// The scope of the list (dates, direction, currency), shown in `meta`
  /// under the header.
  final String? rangeLabel;

  /// The status chip selected when the screen opens.
  final LedgerStatusFilter initialStatus;

  /// Keys, for tests.
  static const Key rangeLabelKey = ValueKey('ledgerRangeLabel');
  static const Key searchKey = ValueKey('ledgerSearch');
  static const Key emptyKey = ValueKey('ledgerAllEmpty');
  static const Key errorKey = ValueKey('ledgerAllLoadFailed');
  static Key filterKey(LedgerStatusFilter filter) =>
      ValueKey('ledgerFilter${filter.name}');
  static Key rowKey(String id) => ValueKey('ledgerRow$id');
  static Key swipeKey(String id) => ValueKey('ledgerSwipe$id');
  static Key deleteKey(String id) => ValueKey('ledgerDelete$id');

  @override
  ConsumerState<AllTransactionsScreen> createState() =>
      _AllTransactionsScreenState();
}

class _AllTransactionsScreenState extends ConsumerState<AllTransactionsScreen> {
  final TextEditingController _search = TextEditingController();
  late LedgerStatusFilter _status = widget.initialStatus;

  /// Ids whose delete is in flight; taps on them are ignored.
  final Set<String> _deleting = {};

  @override
  void initState() {
    super.initState();
    _search.addListener(_onSearchChanged);
  }

  @override
  void dispose() {
    _search
      ..removeListener(_onSearchChanged)
      ..dispose();
    super.dispose();
  }

  void _onSearchChanged() => setState(() {});

  Future<void> _edit(TransactionListItem item) async {
    if (_deleting.contains(item.transaction.id)) return;
    final outcome = await showTransactionSheet(context, editing: item);
    if (outcome is TransactionDeleted && mounted) {
      showDeletedSnackbar(context, ref, outcome.transaction);
    }
  }

  Future<void> _delete(TransactionListItem item) async {
    final id = item.transaction.id;
    if (!_deleting.add(id)) return;
    final failed = AppLocalizations.of(context).ledgerDeleteFailed;
    try {
      final deleted = await ref.read(transactionsProvider.notifier).delete(id);
      if (mounted) showDeletedSnackbar(context, ref, deleted);
    } on Exception {
      if (mounted) showLedgerFailureSnackbar(context, failed);
    } finally {
      _deleting.remove(id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final categories = {
      for (final Category c in ref.watch(categoriesProvider).value ?? const [])
        c.id: c,
    };
    final categoryId = widget.categoryId;
    final title = categoryId == null
        ? l10n.ledgerAllTitle
        : categories[categoryId]?.name ?? l10n.ledgerAllTitle;
    final query = LedgerQuery(
      status: _status,
      text: _search.text,
      categoryId: categoryId,
      range: widget.range,
      direction: widget.direction,
      currency: widget.currency,
    );
    final rangeLabel = widget.rangeLabel;
    final result = ref.watch(filteredTransactionsProvider(query));
    final items = result.value;
    final padding = ShellInsets.scroll(context);

    Widget row(TransactionListItem item) {
      final t = item.transaction;
      final manual = t.origin == TransactionOrigin.manual;
      final tile = Consumer(
        builder: (context, ref, _) => TransactionTile(
          key: AllTransactionsScreen.rowKey(t.id),
          transaction: t,
          localDate: item.localOccurredAt,
          category: categories[t.categoryId],
          onTap: () => _edit(item),
          onDelete: manual ? () => _delete(item) : null,
          needsRateCurrency: ref.watch(needsRateCurrencyProvider(t)),
        ),
      );
      if (!manual) return tile;
      return SwipeReveal(
        key: AllTransactionsScreen.swipeKey(t.id),
        actions: [
          SwipeRevealAction(
            key: AllTransactionsScreen.deleteKey(t.id),
            label: l10n.ledgerDelete,
            icon: PhosphorIconsRegular.trash,
            onTap: () => _delete(item),
            background: colors.hpDebt,
            foreground: colors.onEmber,
          ),
        ],
        child: tile,
      );
    }

    Widget message(Key key, String text) => SliverToBoxAdapter(
      child: Semantics(
        liveRegion: true,
        child: Text(
          text,
          key: key,
          style: AppTypography.body.copyWith(color: colors.inkSecondary),
        ),
      ),
    );

    return Scaffold(
      backgroundColor: colors.pageBg,
      body: CustomScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        slivers: [
          SliverPadding(
            padding: padding.copyWith(bottom: 0),
            sliver: SliverList.list(
              children: [
                BackHeader(title: title),
                if (rangeLabel != null)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(
                      start: AppSpacing.touchMin + AppSpacing.s1,
                    ),
                    child: Text(
                      rangeLabel,
                      key: AllTransactionsScreen.rangeLabelKey,
                      style: AppTypography.meta.copyWith(
                        color: colors.inkSecondary,
                      ),
                    ),
                  ),
                const SizedBox(height: AppSpacing.s4),
                TextField(
                  key: AllTransactionsScreen.searchKey,
                  controller: _search,
                  textInputAction: TextInputAction.search,
                  style: AppTypography.body.copyWith(color: colors.inkPrimary),
                  decoration: transactionFieldDecoration(
                    context,
                    label: l10n.ledgerSearchHint,
                    prefixIcon: Icon(
                      PhosphorIconsRegular.magnifyingGlass,
                      size: AppIconSize.small.value,
                      color: colors.inkSecondary,
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.s3),
                Wrap(
                  spacing: AppSpacing.s2,
                  runSpacing: AppSpacing.s2,
                  children: [
                    for (final filter in LedgerStatusFilter.values)
                      LedgerFilterChip(
                        key: AllTransactionsScreen.filterKey(filter),
                        label: switch (filter) {
                          LedgerStatusFilter.all => l10n.ledgerFilterAll,
                          LedgerStatusFilter.counted =>
                            l10n.ledgerFilterCounted,
                          LedgerStatusFilter.review => l10n.ledgerFilterReview,
                          LedgerStatusFilter.ignored =>
                            l10n.ledgerFilterIgnored,
                        },
                        selected: _status == filter,
                        onTap: () => setState(() => _status = filter),
                      ),
                  ],
                ),
                const SizedBox(height: AppSpacing.s4),
              ],
            ),
          ),
          SliverPadding(
            padding: padding.copyWith(top: 0),
            sliver: switch (items) {
              null when result.hasError => message(
                AllTransactionsScreen.errorKey,
                l10n.ledgerAllLoadFailed,
              ),
              null => const SliverToBoxAdapter(),
              [] => message(
                AllTransactionsScreen.emptyKey,
                l10n.ledgerAllEmpty,
              ),
              final rows => SliverList.builder(
                itemCount: rows.length,
                itemBuilder: (context, i) => row(rows[i]),
              ),
            },
          ),
        ],
      ),
    );
  }
}

/// One status filter: its label in a stadium at least 48dp tall. The
/// selected one gets an ember ring and bold text, so color is never the only
/// signal.
class LedgerFilterChip extends StatelessWidget {
  const LedgerFilterChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      button: true,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: colors.surfaceRaised2,
        shape: StadiumBorder(
          side: selected
              ? BorderSide(color: colors.ember, width: 2)
              : BorderSide.none,
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: AppSpacing.touchMin,
              minWidth: AppSpacing.touchMin,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.s4,
                vertical: AppSpacing.s2,
              ),
              child: Center(
                widthFactor: 1,
                heightFactor: 1,
                child: Text(
                  label,
                  style: AppTypography.body.copyWith(
                    color: colors.inkPrimary,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
