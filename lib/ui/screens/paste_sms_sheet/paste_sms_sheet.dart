import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/app_localizations.dart';
import '../../../state/sms/paste_sms_command.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_tokens.dart';
import '../../theme/app_typography.dart';
import '../../widgets/buttons/primary_button.dart';
import '../../widgets/sheets/app_sheet.dart';
import '../settings/settings_sheet_parts.dart';
import '../transaction_sheet/transaction_sheet_parts.dart';

/// Reads the clipboard, then opens the Paste SMS sheet with its text in the
/// message field. Completes with [PasteOutcome.added] when the message was
/// added, or `null` when dismissed.
Future<PasteOutcome?> showPasteSmsSheet(BuildContext context) async {
  String? clipboard;
  try {
    clipboard = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
  } on Exception {
    clipboard = null;
  }
  if (!context.mounted) return null;
  return showAppSheet<PasteOutcome>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => PasteSmsSheet(initialMessage: clipboard),
  );
}

/// A sender field, a multiline message field and "Add to Inbox".
///
/// [initialMessage] prefills the message; without it the message field is
/// focused. An empty message shows an inline error. A message that can't be
/// read, one already stored, or a storage failure shows its message under
/// the fields and keeps the sheet open; an added one closes it with
/// [PasteOutcome.added].
class PasteSmsSheet extends ConsumerStatefulWidget {
  const PasteSmsSheet({super.key, this.initialMessage});

  /// The clipboard text, if it held any.
  final String? initialMessage;

  /// Keys, for tests.
  static const Key senderFieldKey = ValueKey('pasteSmsSender');
  static const Key messageFieldKey = ValueKey('pasteSmsMessage');
  static const Key failureKey = ValueKey('pasteSmsFailure');
  static const Key submitKey = ValueKey('pasteSmsSubmit');

  @override
  ConsumerState<PasteSmsSheet> createState() => _PasteSmsSheetState();
}

class _PasteSmsSheetState extends ConsumerState<PasteSmsSheet> {
  final _sender = TextEditingController();
  // Whitespace-only clipboard text counts as none.
  late final _message = TextEditingController(
    text: (widget.initialMessage?.trim().isNotEmpty ?? false)
        ? widget.initialMessage
        : null,
  );
  late final bool _prefilled = _message.text.isNotEmpty;

  String? _messageError;
  String? _failure;
  bool _busy = false;

  @override
  void dispose() {
    _sender.dispose();
    _message.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final l10n = AppLocalizations.of(context);
    if (_message.text.trim().isEmpty) {
      setState(() {
        _messageError = l10n.smsPasteMessageEmpty;
        _failure = null;
      });
      return;
    }
    setState(() {
      _busy = true;
      _messageError = null;
      _failure = null;
    });
    String? failure;
    try {
      final outcome = await ref
          .read(pasteSmsCommandProvider.notifier)
          .paste(sender: _sender.text, body: _message.text);
      failure = switch (outcome) {
        PasteOutcome.added => null,
        PasteOutcome.alreadyInInbox => l10n.smsPasteAlreadyInInbox,
        PasteOutcome.alreadyImported => l10n.smsPasteAlreadyImported,
        PasteOutcome.unreadable => l10n.smsPasteUnreadable,
      };
    } on Object {
      // A DataError, or any other failure: the sheet must never stay busy.
      failure = l10n.smsPasteFailed;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (!mounted) return;
    if (failure == null) {
      Navigator.of(context).pop(PasteOutcome.added);
      return;
    }
    setState(() => _failure = failure);
  }

  /// Clears the inline messages once the user edits a field.
  void _clearMessages(String _) {
    if (_failure == null && _messageError == null) return;
    setState(() {
      _failure = null;
      _messageError = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final failure = _failure;
    final fieldStyle = AppTypography.body.copyWith(color: colors.inkPrimary);

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: settingsSheetPadding(context),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SettingsSheetTitle(l10n.smsPasteTitle),
            const SizedBox(height: AppSpacing.s4),
            TextField(
              key: PasteSmsSheet.senderFieldKey,
              controller: _sender,
              textCapitalization: TextCapitalization.characters,
              textInputAction: TextInputAction.next,
              autocorrect: false,
              onChanged: _clearMessages,
              style: fieldStyle,
              decoration: transactionFieldDecoration(
                context,
                label: l10n.smsPasteSender,
              ).copyWith(hintText: l10n.smsPasteSenderHint),
            ),
            const SizedBox(height: AppSpacing.s3),
            TextField(
              key: PasteSmsSheet.messageFieldKey,
              controller: _message,
              autofocus: !_prefilled,
              keyboardType: TextInputType.multiline,
              textInputAction: TextInputAction.newline,
              minLines: 4,
              maxLines: 10,
              onChanged: _clearMessages,
              style: fieldStyle,
              decoration: transactionFieldDecoration(
                context,
                label: l10n.smsPasteMessage,
                error: _messageError,
              ).copyWith(alignLabelWithHint: true),
            ),
            if (failure != null)
              TransactionFailure(failure, key: PasteSmsSheet.failureKey),
            const SizedBox(height: AppSpacing.s6),
            PrimaryButton(
              key: PasteSmsSheet.submitKey,
              label: l10n.smsPasteSubmit,
              onPressed: _busy ? null : _submit,
            ),
          ],
        ),
      ),
    );
  }
}
