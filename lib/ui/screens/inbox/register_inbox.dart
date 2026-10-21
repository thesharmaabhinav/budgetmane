import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../shell/registrations.dart';
import '../../shell/shell_entries.dart';
import 'inbox_screen.dart';

/// The Inbox tab, between Budgets and You, rooted at [InboxScreen]. Its
/// review badge comes with Story 3.6.
void registerInbox(AppRegistrations r) => r.addTab(
  TabOrder.inbox,
  TabEntry(
    id: TabId.inbox,
    label: (l10n) => l10n.smsTab,
    regular: PhosphorIconsRegular.tray,
    fill: PhosphorIconsFill.tray,
    root: (_) => const InboxScreen(),
  ),
);
