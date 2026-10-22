import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/app_localizations.dart';
import '../../../state/sms/senders_provider.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_tokens.dart';
import '../../theme/app_typography.dart';
import '../../widgets/buttons/primary_button.dart';
import '../../widgets/sheets/app_sheet.dart';
import '../settings/settings_sheet_parts.dart';
import '../transaction_sheet/transaction_sheet_parts.dart';

/// Opens the Add sender sheet. Completes with the added (or re-enabled)
/// sender key, or `null` when dismissed.
Future<String?> showAddSenderSheet(BuildContext context) =>
    showAppSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const AddSenderSheet(),
    );

/// An autofocused "Sender ID" field and "Add".
///
/// An invalid ID, an already active sender or a storage failure shows its
/// message under the field and keeps the sheet open; an added or re-enabled
/// sender closes it with its key.
class AddSenderSheet extends ConsumerStatefulWidget {
  const AddSenderSheet({super.key});

  /// Keys, for tests.
  static const Key fieldKey = ValueKey('addSenderField');
  static const Key messageKey = ValueKey('addSenderMessage');
  static const Key submitKey = ValueKey('addSenderSubmit');

  @override
  ConsumerState<AddSenderSheet> createState() => _AddSenderSheetState();
}

class _AddSenderSheetState extends ConsumerState<AddSenderSheet> {
  final _field = TextEditingController();

  String? _message;
  bool _busy = false;

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final l10n = AppLocalizations.of(context);
    setState(() {
      _busy = true;
      _message = null;
    });
    String? message;
    String? added;
    try {
      final result = await ref
          .read(sendersCommandProvider.notifier)
          .add(_field.text);
      switch (result.outcome) {
        case SenderAddOutcome.added:
        case SenderAddOutcome.reEnabled:
          added = result.senderKey;
        case SenderAddOutcome.alreadyAdded:
          message = l10n.smsSenderAddAlready(result.senderKey ?? _field.text);
        case SenderAddOutcome.invalid:
          message = l10n.smsSenderAddInvalid;
      }
    } on Object {
      // A DataError, or any other failure: the sheet must never stay busy.
      message = l10n.smsSenderAddFailed;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (!mounted) return;
    if (added != null) {
      Navigator.of(context).pop(added);
      return;
    }
    setState(() => _message = message);
  }

  /// Clears the inline message once the user edits the field.
  void _clearMessage(String _) {
    if (_message == null) return;
    setState(() => _message = null);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final message = _message;

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: settingsSheetPadding(context),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SettingsSheetTitle(l10n.smsSenderAddTitle),
            const SizedBox(height: AppSpacing.s4),
            TextField(
              key: AddSenderSheet.fieldKey,
              controller: _field,
              autofocus: true,
              textCapitalization: TextCapitalization.characters,
              textInputAction: TextInputAction.done,
              autocorrect: false,
              enableSuggestions: false,
              onChanged: _clearMessage,
              onSubmitted: (_) => _submit(),
              style: AppTypography.body.copyWith(color: colors.inkPrimary),
              decoration: transactionFieldDecoration(
                context,
                label: l10n.smsSenderAddField,
              ).copyWith(hintText: l10n.smsSenderAddHint),
            ),
            if (message != null)
              TransactionFailure(message, key: AddSenderSheet.messageKey),
            const SizedBox(height: AppSpacing.s6),
            PrimaryButton(
              key: AddSenderSheet.submitKey,
              label: l10n.smsSenderAddSubmit,
              onPressed: _busy ? null : _submit,
            ),
          ],
        ),
      ),
    );
  }
}
