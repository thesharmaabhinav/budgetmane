import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../domain/ledger/model/category.dart';
import '../../../domain/ledger/model/merchant_rule.dart';
import '../../../l10n/app_localizations.dart';
import '../../../state/categories/categories_provider.dart';
import '../../../state/merchant_rules/merchant_rules_provider.dart';
import '../../shell/shell_insets.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_tokens.dart';
import '../../theme/app_typography.dart';
import '../../widgets/headers/back_header.dart';
import '../../widgets/rows/pref_row.dart';

/// Merchant rules, pushed from the You tab: what the importer learned from
/// the category chip on review cards. Each rule shows its merchant and
/// category, with a Remove button that asks first. Removing a rule leaves
/// existing transactions as they are.
class MerchantRulesScreen extends ConsumerWidget {
  const MerchantRulesScreen({super.key});

  /// Keys, for tests.
  static const Key emptyKey = ValueKey('merchantRulesEmpty');
  static const Key errorKey = ValueKey('merchantRulesError');
  static const Key cancelKey = ValueKey('merchantRuleRemoveCancel');
  static const Key confirmKey = ValueKey('merchantRuleRemoveConfirm');

  /// The key of the row for [merchantKey], for tests.
  static Key rowKey(String merchantKey) => ValueKey('merchantRule$merchantKey');

  /// The key of the Remove button for [merchantKey], for tests.
  static Key removeKey(String merchantKey) =>
      ValueKey('merchantRuleRemove$merchantKey');

  static EdgeInsets _snackMargin(BuildContext context) => EdgeInsets.fromLTRB(
    AppSpacing.marginMobile,
    0,
    AppSpacing.marginMobile,
    ShellInsets.scrollBottom(context),
  );

  /// Asks to remove [rule] (in [categoryName]); on confirm removes it, and a
  /// failure shows `merchantRuleRemoveFailed`.
  Future<void> _remove(
    BuildContext context,
    WidgetRef ref,
    MerchantRule rule,
    String categoryName,
  ) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final margin = _snackMargin(context);
    final command = ref.read(merchantRulesCommandProvider.notifier);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        content: Text(
          l10n.merchantRuleRemoveConfirm(rule.merchant, categoryName),
        ),
        actions: [
          TextButton(
            key: cancelKey,
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
          ),
          TextButton(
            key: confirmKey,
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.merchantRuleRemove),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await command.remove(rule.merchantKey);
    } on Object {
      // Any failure, Exception or Error, shows merchantRuleRemoveFailed.
      messenger.showSnackBar(
        SnackBar(
          content: Text(l10n.merchantRuleRemoveFailed),
          behavior: SnackBarBehavior.floating,
          margin: margin,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final rules = ref.watch(merchantRulesProvider);
    final categories = {
      for (final Category c in ref.watch(categoriesProvider).value ?? const [])
        c.id: c,
    };
    final list = rules.value;
    final message = AppTypography.body.copyWith(color: colors.inkSecondary);

    return Scaffold(
      backgroundColor: colors.pageBg,
      body: Builder(
        // Below the Scaffold, so the snackbars show on it.
        builder: (context) => ListView(
          padding: ShellInsets.scroll(context),
          children: [
            BackHeader(title: l10n.merchantRulesTitle),
            const SizedBox(height: AppSpacing.s4),
            Text(l10n.merchantRulesIntro, style: message),
            if (rules.hasError) ...[
              const SizedBox(height: AppSpacing.s6),
              Semantics(
                liveRegion: true,
                child: Text(
                  l10n.merchantRulesLoadFailed,
                  key: errorKey,
                  style: message,
                ),
              ),
            ] else if (list != null && list.isEmpty) ...[
              const SizedBox(height: AppSpacing.s6),
              Semantics(
                liveRegion: true,
                child: Text(
                  l10n.merchantRulesEmpty,
                  key: emptyKey,
                  style: message,
                ),
              ),
            ] else if (list != null) ...[
              const SizedBox(height: AppSpacing.s6),
              PrefGroup(
                children: [
                  for (final rule in list)
                    if (categories[rule.categoryId] case final category?)
                      MerchantRuleTile(
                        key: rowKey(rule.merchantKey),
                        rule: rule,
                        categoryName: category.name,
                        removeKey: removeKey(rule.merchantKey),
                        onRemove: () =>
                            _remove(context, ref, rule, category.name),
                      ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// One merchant rule: the merchant, the category name under it, and a
/// Remove button at least 48dp square. TalkBack reads the text as one node
/// ("Groww, Investments") and the button as "Remove the rule for Groww".
class MerchantRuleTile extends StatelessWidget {
  const MerchantRuleTile({
    super.key,
    required this.rule,
    required this.categoryName,
    required this.onRemove,
    this.removeKey,
  });

  /// The smallest Remove button side.
  static const double minTarget = 48;

  final MerchantRule rule;
  final String categoryName;
  final VoidCallback onRemove;

  /// The Remove button's key, for tests.
  final Key? removeKey;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: PrefRow.minHeight),
      child: Padding(
        padding: const EdgeInsets.only(
          left: AppSpacing.s4,
          right: AppSpacing.s2,
          top: AppSpacing.s1,
          bottom: AppSpacing.s1,
        ),
        child: Row(
          children: [
            Expanded(
              child: Semantics(
                container: true,
                label: l10n.merchantRuleRowSemantics(
                  rule.merchant,
                  categoryName,
                ),
                excludeSemantics: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      rule.merchant,
                      style: AppTypography.body.copyWith(
                        color: colors.inkPrimary,
                      ),
                    ),
                    Text(
                      categoryName,
                      style: AppTypography.meta.copyWith(
                        color: colors.inkSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.s2),
            Semantics(
              button: true,
              label: l10n.merchantRuleRemoveSemantics(rule.merchant),
              excludeSemantics: true,
              onTap: onRemove,
              child: IconButton(
                key: removeKey,
                onPressed: onRemove,
                constraints: const BoxConstraints(
                  minWidth: minTarget,
                  minHeight: minTarget,
                ),
                style: IconButton.styleFrom(
                  minimumSize: const Size.square(minTarget),
                ),
                icon: Icon(
                  PhosphorIconsRegular.minusCircle,
                  size: AppIconSize.small.value,
                  color: colors.inkSecondary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
