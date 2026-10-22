import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/app_localizations.dart';
import '../../../state/registries/ordered_registry.dart';
import '../../../state/sms/sms_import_notifier.dart';
import '../../shell/shell_insets.dart';
import '../../shell/shell_entries.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/buttons/add_fab.dart';
import '../../widgets/sms_import_progress.dart';
import '../transaction_sheet/transaction_sheet.dart';

/// The Home tab: each filled [HomeSlot] in enum order (empty slots add
/// nothing), with the add FAB bottom-right above the nav pill.
///
/// Pulling the list down imports captured SMS (a user-initiated drain); the
/// SMS import progress bar sits at the top, below the status bar.
///
/// A transparent [Scaffold] hosts the ledger snackbars (Undo after a
/// delete); it never resizes for the keyboard.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key, required this.slots});

  final SlotRegistry<HomeSlot, WidgetBuilder> slots;

  /// The FAB's gap from the right edge.
  static const double fabRight = AppSpacing.s6;

  /// Key of the add FAB, for tests.
  static const Key fabKey = ValueKey('homeAddFab');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final inset = MediaQuery.viewPaddingOf(context).bottom;
    final top = MediaQuery.paddingOf(context).top;
    final colors = context.colors;
    return Scaffold(
      backgroundColor: Colors.transparent,
      resizeToAvoidBottomInset: false,
      body: Stack(
        children: [
          Positioned.fill(
            child: RefreshIndicator(
              edgeOffset: top,
              color: colors.ember,
              backgroundColor: colors.surfaceRaised,
              onRefresh: () => ref
                  .read(smsImportNotifierProvider.notifier)
                  .drain(userInitiated: true),
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: ShellInsets.scroll(context)
                    .copyWith(bottom: AppSpacing.fabClearance + inset),
                children: [
                  for (final slot in HomeSlot.values)
                    if (slots[slot] case final builder?) builder(context),
                ],
              ),
            ),
          ),
          Positioned(
            top: top,
            left: 0,
            right: 0,
            child: const SmsImportProgress(),
          ),
          Positioned(
            right: fabRight,
            bottom: AppSpacing.navClearance + inset,
            child: AddFab(
              key: fabKey,
              semanticLabel: AppLocalizations.of(context).ledgerAdd,
              onPressed: () => showTransactionSheet(context),
            ),
          ),
        ],
      ),
    );
  }
}
