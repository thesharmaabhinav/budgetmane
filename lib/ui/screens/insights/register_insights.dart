import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../shell/registrations.dart';
import '../../shell/shell_entries.dart';
import 'insights_screen.dart';

/// The Insights tab, between Inbox and You, rooted at [InsightsScreen].
void registerInsights(AppRegistrations r) => r.addTab(
  TabOrder.insights,
  TabEntry(
    id: TabId.insights,
    label: (l10n) => l10n.insightsTab,
    regular: PhosphorIconsRegular.chartBar,
    fill: PhosphorIconsFill.chartBar,
    root: (_) => const InsightsScreen(),
  ),
);
