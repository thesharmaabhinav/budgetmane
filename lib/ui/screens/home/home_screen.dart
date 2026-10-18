import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';
import '../../../state/registries/ordered_registry.dart';
import '../../shell/shell_insets.dart';
import '../../shell/shell_entries.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/buttons/add_fab.dart';
import '../transaction_sheet/transaction_sheet.dart';

/// The Home tab: each filled [HomeSlot] in enum order (empty slots add
/// nothing), with the add FAB bottom-right above the nav pill.
///
/// A transparent [Scaffold] hosts the ledger snackbars (Undo after a
/// delete); it never resizes for the keyboard.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.slots});

  final SlotRegistry<HomeSlot, WidgetBuilder> slots;

  /// The FAB's gap from the right edge.
  static const double fabRight = AppSpacing.s6;

  /// Key of the add FAB, for tests.
  static const Key fabKey = ValueKey('homeAddFab');

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.viewPaddingOf(context).bottom;
    return Scaffold(
      backgroundColor: Colors.transparent,
      resizeToAvoidBottomInset: false,
      body: Stack(
        children: [
          Positioned.fill(
            child: ListView(
              padding: ShellInsets.scroll(context)
                  .copyWith(bottom: AppSpacing.fabClearance + inset),
              children: [
                for (final slot in HomeSlot.values)
                  if (slots[slot] case final builder?) builder(context),
              ],
            ),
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
