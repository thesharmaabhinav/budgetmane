import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/app_localizations.dart';
import '../../../state/sms/sms_import_notifier.dart';
import '../transaction_sheet/deleted_snackbar.dart';

/// How long an import snackbar shows (unless TalkBack keeps it).
const Duration kSmsImportSnackBarDuration = Duration(seconds: 4);

/// Reports every finished SMS drain once, whichever tab is showing
/// (UX-DR25, UX-DR41): "4 added · 2 to review" when it imported something,
/// "Nothing new" after a pull-to-refresh that found nothing, "New bank SMS
/// will land here as they arrive." after the post-onboarding drain found
/// nothing (as Home opens), and a one-time
/// note when the store dropped messages, acknowledged once that note has
/// been shown and closed.
///
/// A report already there when it mounts (the start drain can finish before
/// the first frame) is shown after that frame. It sits above the shell; the
/// tabs' transparent scaffolds show the snackbars through the app's root
/// [ScaffoldMessenger].
class SmsImportFeedback extends ConsumerStatefulWidget {
  const SmsImportFeedback({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<SmsImportFeedback> createState() => _SmsImportFeedbackState();
}

class _SmsImportFeedbackState extends ConsumerState<SmsImportFeedback> {
  /// The `seq` of the last report shown.
  int _lastSeq = 0;

  /// The `(epoch, dropped)` of the dropped note on screen or queued, until
  /// it closes and is acknowledged.
  (int, int)? _pendingDropped;

  @override
  void initState() {
    super.initState();
    ref.listenManual(
      smsImportNotifierProvider.select((s) => s.report),
      (_, next) => _handle(next),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _handle(ref.read(smsImportNotifierProvider).report);
    });
  }

  void _handle(DrainReport? report) {
    if (report == null || report.seq <= _lastSeq || !mounted) return;
    _lastSeq = report.seq;
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final margin = ledgerSnackBarMargin(context);
    final persist = MediaQuery.accessibleNavigationOf(context);
    ScaffoldFeatureController<SnackBar, SnackBarClosedReason> show(
      String text, {
      String? semantics,
    }) => messenger.showSnackBar(
      SnackBar(
        content: Text(text, semanticsLabel: semantics),
        duration: kSmsImportSnackBarDuration,
        persist: persist,
        // A persisted snackbar without an action needs a way to close.
        showCloseIcon: persist,
        behavior: SnackBarBehavior.floating,
        margin: margin,
      ),
    );

    final result = report.result;
    final added = result.added;
    final toReview = result.toReview;
    if (added + toReview > 0) {
      show(switch ((added, toReview)) {
        (_, 0) => l10n.smsImportAdded(added),
        (0, _) => l10n.smsImportToReview(toReview),
        _ => l10n.smsImportAddedAndReview(added, toReview),
      }, semantics: l10n.smsImportResultSemantics(added, toReview));
    } else if (report.afterOnboarding) {
      show(l10n.smsImportReady);
    } else if (report.userInitiated) {
      show(l10n.smsImportNothingNew);
    }
    final dropped = (result.epoch, result.dropped);
    if (result.dropped > 0 && dropped != _pendingDropped) {
      _pendingDropped = dropped;
      final importer = ref.read(smsImportNotifierProvider.notifier);
      unawaited(
        show(l10n.smsImportDropped).closed.then((_) async {
          await importer.ackDropped(dropped.$1, dropped.$2);
          if (_pendingDropped == dropped) _pendingDropped = null;
        }),
      );
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
