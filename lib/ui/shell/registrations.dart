import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../screens/about/register_about.dart';
import '../screens/awards/register_awards.dart';
import '../screens/backup/register_backup.dart';
import '../screens/backup/register_restore_onboarding.dart';
import '../screens/budgets/register_budgets.dart';
import '../screens/categories/register_categories.dart';
import '../screens/home/home_screen.dart';
import '../screens/home/register_health_card.dart';
import '../screens/home/register_transactions.dart';
import '../screens/home/register_xp_header.dart';
import '../screens/inbox/register_inbox.dart';
import '../screens/insights/register_insights.dart';
import '../screens/merchant_rules/register_merchant_rules.dart';
import '../screens/onboarding/register_onboarding.dart';
import '../screens/onboarding/register_sms_onboarding.dart';
import '../screens/senders/register_senders.dart';
import '../screens/settings/register_settings.dart';
import '../screens/you/you_screen.dart';
import 'shell_entries.dart';

/// Nav pill positions. Gaps of ten leave room between tabs.
abstract final class TabOrder {
  static const int home = 0;
  static const int budgets = 10;
  static const int inbox = 20;
  static const int insights = 30;
  static const int you = 40;
}

/// You tab section positions. Gaps of ten leave room between sections.
abstract final class YouOrder {
  static const int progress = 0;
  static const int awards = 10;
  static const int categories = 20;
  static const int senders = 30;
  static const int merchantRules = 35;
  static const int settings = 40;
  static const int backup = 50;
  static const int about = 60;

  /// Story 3.8's debug-only SMS capture trigger; Story 3.10 removes it.
  static const int smsDebug = 70;
}

/// Onboarding step positions. Gaps of ten leave room between steps. `sms`
/// is registered only on notify flavors; `restore` (Story 6.5) is the first
/// step in every flavor, and `autoAdd` stays unused (the SMS step holds the
/// auto-add toggle).
abstract final class OnboardingOrder {
  static const int restore = 0;
  static const int periodStartDay = 10;
  static const int defaultCurrency = 20;
  static const int sms = 30;
  static const int autoAdd = 40;
  static const int theme = 50;
}

/// Stable tab ids.
abstract final class TabId {
  static const String home = 'home';
  static const String budgets = 'budgets';
  static const String inbox = 'inbox';
  static const String insights = 'insights';
  static const String you = 'you';
}

/// The composition root: the only place tabs, Home slots, You sections and
/// onboarding steps are registered.
///
/// Later epics add one `registerX(r)` call here (for example
/// `registerInbox(r)`), defined in their own files, and never edit the
/// shell itself.
///
/// [smsCapture] is the build's flavor flag (`BuildConfig.HAS_NOTIFY`, read
/// by `bootstrap`): only then is the SMS onboarding step registered.
AppRegistrations buildRegistrations({bool smsCapture = false}) {
  final r = AppRegistrations();
  registerHome(r);
  registerBudgets(r);
  registerInbox(r);
  registerInsights(r);
  registerYou(r);
  registerAwards(r);
  registerCategories(r);
  registerSenders(r);
  registerMerchantRules(r);
  registerSettings(r);
  registerBackup(r);
  registerAbout(r);
  registerTransactions(r);
  registerXpHeader(r);
  registerHealthCard(r);
  registerOnboarding(r);
  registerRestoreOnboarding(r);
  if (smsCapture) registerSmsOnboarding(r);
  return r;
}

/// The Home tab, rendering [AppRegistrations.homeSlots].
void registerHome(AppRegistrations r) => r.addTab(
  TabOrder.home,
  TabEntry(
    id: TabId.home,
    label: (l10n) => l10n.appTabHome,
    regular: PhosphorIconsRegular.house,
    fill: PhosphorIconsFill.house,
    root: (_) => HomeScreen(slots: r.homeSlots),
  ),
);

/// The You tab, rendering [AppRegistrations.youSections].
void registerYou(AppRegistrations r) => r.addTab(
  TabOrder.you,
  TabEntry(
    id: TabId.you,
    label: (l10n) => l10n.appTabYou,
    regular: PhosphorIconsRegular.user,
    fill: PhosphorIconsFill.user,
    root: (_) => YouScreen(sections: r.youSections),
  ),
);
