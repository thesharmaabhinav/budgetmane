import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/app_localizations.dart';
import '../../../state/backup/restore_interrupted_provider.dart';
import '../../shell/shell_insets.dart';
import '../../theme/app_tokens.dart';

/// Wraps the first screen. After its first frame it shows, once, the
/// "restore didn't finish" snackbar when startup recovery put back the
/// data of an interrupted restore (AD-11).
class RestoreInterruptedNotice extends ConsumerStatefulWidget {
  const RestoreInterruptedNotice({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<RestoreInterruptedNotice> createState() =>
      _RestoreInterruptedNoticeState();
}

class _RestoreInterruptedNoticeState
    extends ConsumerState<RestoreInterruptedNotice> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _show());
  }

  void _show() {
    if (!mounted) return;
    if (!ref.read(restoreInterruptedProvider.notifier).consume()) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    messenger.showSnackBar(
      SnackBar(
        content: Text(AppLocalizations.of(context).backupRestoreInterrupted),
        behavior: SnackBarBehavior.floating,
        margin: EdgeInsets.fromLTRB(
          AppSpacing.marginMobile,
          0,
          AppSpacing.marginMobile,
          ShellInsets.scrollBottom(context),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
