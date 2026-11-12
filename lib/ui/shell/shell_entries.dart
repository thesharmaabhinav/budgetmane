import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/app_localizations.dart';
import '../../state/registries/onboarding_step_registry.dart';
import '../../state/registries/ordered_registry.dart';

/// One tab in the nav pill, with its own navigator rooted at [root].
class TabEntry {
  const TabEntry({
    required this.id,
    required this.label,
    required this.regular,
    required this.fill,
    required this.root,
    this.badgeCount,
  });

  final String id;

  /// The tab's `nav-label` text and TalkBack name.
  final String Function(AppLocalizations l10n) label;

  /// Phosphor Regular glyph, shown while inactive.
  final IconData regular;

  /// Phosphor Fill glyph, shown while active.
  final IconData fill;

  /// The first page of the tab's navigator.
  final WidgetBuilder root;

  /// Items waiting on this tab; called once when the shell starts. A count
  /// above zero shows a `nav-badge`.
  final Stream<int> Function(WidgetRef ref)? badgeCount;
}

/// Home's fixed slots, rendered top to bottom in this order.
enum HomeSlot {
  xpHeader,
  healthCard,
  reviewPrompt,
  backupReminder,
  totals,
  recent,
}

/// One section of the You tab.
class YouSection {
  const YouSection({required this.id, required this.builder});

  final String id;
  final WidgetBuilder builder;
}

/// Everything later epics plug into the shell. Built once by
/// `buildRegistrations()`.
class AppRegistrations {
  final OrderedRegistry<TabEntry> tabs = OrderedRegistry();
  final SlotRegistry<HomeSlot, WidgetBuilder> homeSlots = SlotRegistry();
  final OrderedRegistry<YouSection> youSections = OrderedRegistry();
  final OnboardingStepRegistry<WidgetBuilder> onboarding =
      OnboardingStepRegistry();

  /// Adds [tab] at [order] (see `TabOrder`).
  void addTab(int order, TabEntry tab) => tabs.register(tab.id, order, tab);

  /// Adds [section] to the You tab at [order].
  void addYouSection(int order, YouSection section) =>
      youSections.register(section.id, order, section);
}
