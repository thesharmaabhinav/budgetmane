import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../l10n/app_localizations.dart';
import '../../../state/commands/restore_command.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_tokens.dart';
import '../../theme/app_typography.dart';

/// The full-screen, non-dismissible "Restoring…" screen (AD-11). It blocks
/// navigation and consumes back while the restore runs. When the
/// pre-restore data could not be put back it turns into the restart
/// message, which has no way out but leaving the app.
class RestoringScreen extends ConsumerWidget {
  const RestoringScreen({super.key});

  /// Keys, for tests.
  static const Key restoringKey = ValueKey('restoringMessage');
  static const Key restartKey = ValueKey('restoringRestartMessage');

  /// An opaque route for the root navigator, faded in.
  static Route<void> route() => PageRouteBuilder<void>(
    opaque: true,
    pageBuilder: (_, _, _) => const RestoringScreen(),
    transitionsBuilder: (_, animation, _, child) =>
        FadeTransition(opacity: animation, child: child),
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final needsRestart =
        ref.watch(backupRestoreProvider) == RestorePhase.needsRestart;
    final style = AppTypography.title.copyWith(color: colors.inkPrimary);

    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: colors.pageBg,
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpacing.marginMobile),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: needsRestart
                    ? [
                        ExcludeSemantics(
                          child: Icon(
                            PhosphorIconsRegular.warning,
                            size: AppIconSize.large.value,
                            color: colors.inkPrimary,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.s4),
                        Semantics(
                          liveRegion: true,
                          child: Text(
                            l10n.backupRestoreRestart,
                            key: restartKey,
                            textAlign: TextAlign.center,
                            style: style,
                          ),
                        ),
                      ]
                    : [
                        ExcludeSemantics(
                          child: CircularProgressIndicator(color: colors.ember),
                        ),
                        const SizedBox(height: AppSpacing.s4),
                        Semantics(
                          liveRegion: true,
                          child: Text(
                            l10n.backupRestoring,
                            key: restoringKey,
                            textAlign: TextAlign.center,
                            style: style,
                          ),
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
