import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../state/sms/review_count_provider.dart';
import '../../shell/registrations.dart';
import '../../shell/shell_entries.dart';
import '../home/review_prompt.dart';
import 'inbox_screen.dart';

/// The Inbox tab, between Budgets and You, rooted at [InboxScreen], with
/// the review count as its badge; and Home's `reviewPrompt` slot, which
/// shows the same count as [ReviewPrompt].
void registerInbox(AppRegistrations r) {
  r.addTab(
    TabOrder.inbox,
    TabEntry(
      id: TabId.inbox,
      label: (l10n) => l10n.smsTab,
      regular: PhosphorIconsRegular.tray,
      fill: PhosphorIconsFill.tray,
      root: (_) => const InboxScreen(),
      badgeCount: watchReviewCount,
    ),
  );
  r.homeSlots.register(HomeSlot.reviewPrompt, (_) => const ReviewPrompt());
}
