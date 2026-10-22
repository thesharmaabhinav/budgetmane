import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../l10n/app_localizations.dart';
import '../../../state/sms/senders_provider.dart';
import '../../shell/shell_insets.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_tokens.dart';
import '../../theme/app_typography.dart';
import '../../widgets/headers/back_header.dart';
import '../../widgets/rows/pref_row.dart';
import 'add_sender_sheet.dart';

/// Senders, pushed from the You tab: an "Add sender" row, then the active
/// bank senders and the senders the user added, each with a Remove button.
class SendersScreen extends ConsumerWidget {
  const SendersScreen({super.key});

  /// Keys, for tests.
  static const Key addRowKey = ValueKey('sendersAddRow');
  static const Key emptyKey = ValueKey('sendersEmpty');
  static const Key errorKey = ValueKey('sendersError');
  static const Key cancelKey = ValueKey('sendersRemoveCancel');
  static const Key confirmKey = ValueKey('sendersRemoveConfirm');

  /// The key of the row for [senderKey], for tests.
  static Key rowKey(String senderKey) => ValueKey('senderRow$senderKey');

  /// The key of the Remove button for [senderKey], for tests.
  static Key removeKey(String senderKey) => ValueKey('senderRemove$senderKey');

  static EdgeInsets _snackMargin(BuildContext context) => EdgeInsets.fromLTRB(
    AppSpacing.marginMobile,
    0,
    AppSpacing.marginMobile,
    ShellInsets.scrollBottom(context),
  );

  /// Opens the Add sender sheet; an added or re-enabled sender shows the
  /// capture snackbar.
  Future<void> _add(BuildContext context) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final margin = _snackMargin(context);
    final key = await showAddSenderSheet(context);
    if (key == null) return;
    messenger.showSnackBar(
      SnackBar(
        content: Text(l10n.smsSenderAdded(key)),
        behavior: SnackBarBehavior.floating,
        margin: margin,
      ),
    );
  }

  /// Asks to remove [senderKey]; on confirm removes it, and a failure shows
  /// `smsSenderRemoveFailed`.
  Future<void> _remove(
    BuildContext context,
    WidgetRef ref,
    String senderKey,
  ) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final margin = _snackMargin(context);
    final command = ref.read(sendersCommandProvider.notifier);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        content: Text(l10n.smsSenderRemoveConfirm(senderKey)),
        actions: [
          TextButton(
            key: cancelKey,
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
          ),
          TextButton(
            key: confirmKey,
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.smsSenderRemove),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await command.remove(senderKey);
    } on Object {
      // Any failure, Exception or Error, shows smsSenderRemoveFailed.
      messenger.showSnackBar(
        SnackBar(
          content: Text(l10n.smsSenderRemoveFailed),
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
    final senders = ref.watch(sendersProvider);
    final view = senders.value;
    final message = AppTypography.body.copyWith(color: colors.inkSecondary);

    Widget row(SenderListItem item) => SenderRow(
      key: rowKey(item.rule.senderKey),
      item: item,
      removeKey: removeKey(item.rule.senderKey),
      onRemove: () => _remove(context, ref, item.rule.senderKey),
    );

    return Scaffold(
      backgroundColor: colors.pageBg,
      body: Builder(
        // Below the Scaffold, so the snackbars show on it.
        builder: (context) => ListView(
          padding: ShellInsets.scroll(context),
          children: [
            BackHeader(title: l10n.smsSendersTitle),
            const SizedBox(height: AppSpacing.s4),
            PrefGroup(
              children: [
                PrefRow(
                  key: addRowKey,
                  icon: PhosphorIconsRegular.plus,
                  label: l10n.smsSendersAdd,
                  onTap: () => _add(context),
                ),
              ],
            ),
            if (senders.hasError) ...[
              const SizedBox(height: AppSpacing.s6),
              Semantics(
                liveRegion: true,
                child: Text(
                  l10n.smsSendersLoadFailed,
                  key: errorKey,
                  style: message,
                ),
              ),
            ] else if (view != null) ...[
              if (view.seeded.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.s6),
                PrefGroup(
                  label: l10n.smsSendersSeededGroup,
                  children: [for (final item in view.seeded) row(item)],
                ),
              ],
              if (view.user.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.s6),
                PrefGroup(
                  label: l10n.smsSendersUserGroup,
                  children: [for (final item in view.user) row(item)],
                ),
              ],
              if (view.seeded.isEmpty && view.user.isEmpty) ...[
                const SizedBox(height: AppSpacing.s6),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    l10n.smsSendersEmpty,
                    key: emptyKey,
                    style: message,
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

/// One sender: its key, the bank name under it when known, and a Remove
/// button at least 48dp square. TalkBack reads the text as one node
/// ("HDFCBK, HDFC Bank") and the button as "Remove HDFCBK".
class SenderRow extends StatelessWidget {
  const SenderRow({
    super.key,
    required this.item,
    required this.onRemove,
    this.removeKey,
  });

  /// The smallest Remove button side.
  static const double minTarget = 48;

  final SenderListItem item;
  final VoidCallback onRemove;

  /// The Remove button's key, for tests.
  final Key? removeKey;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final senderKey = item.rule.senderKey;
    final bankName = item.bankName;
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
                label: bankName == null
                    ? senderKey
                    : l10n.smsSenderRowSemantics(senderKey, bankName),
                excludeSemantics: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      senderKey,
                      style: AppTypography.body.copyWith(
                        color: colors.inkPrimary,
                      ),
                    ),
                    if (bankName != null)
                      Text(
                        bankName,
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
              label: l10n.smsSenderRemoveSemantics(senderKey),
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
