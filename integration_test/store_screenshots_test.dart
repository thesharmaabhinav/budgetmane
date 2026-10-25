// Story 6.3: captures the F-Droid store screenshots from the real app over
// seeded demo data (no personal data) in a throwaway `store_screenshots`
// database, never the real `budgetmane` ledger. It lives outside test/, so a
// plain `flutter test` never runs it. Run it in profile mode (no debug
// banner) on the Pixel_5 AVD:
//
//   flutter drive --profile -d <Pixel_5 emulator> \
//     --driver=test_driver/screenshot_driver.dart \
//     --target=integration_test/store_screenshots_test.dart
//
// The driver writes 1.png (Home), 2.png (Budget detail), 3.png (Inbox) and
// 4.png (Awards) to fastlane/metadata/android/en-US/images/phoneScreenshots/.
import 'dart:io';

import 'package:budgetmane/data/db/app_database.dart';
import 'package:budgetmane/domain/budget/model/budget.dart';
import 'package:budgetmane/domain/game/model/catalog.dart';
import 'package:budgetmane/domain/ledger/model/transaction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_direction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_origin.dart';
import 'package:budgetmane/domain/ledger/model/transaction_status.dart';
import 'package:budgetmane/domain/money/model/money.dart';
import 'package:budgetmane/domain/time/model/clock.dart';
import 'package:budgetmane/l10n/app_localizations.dart';
import 'package:budgetmane/main.dart';
import 'package:budgetmane/state/award_evaluator.dart';
import 'package:budgetmane/state/budget/budget_repository_provider.dart';
import 'package:budgetmane/state/clock_provider.dart';
import 'package:budgetmane/state/game/award_repository_provider.dart';
import 'package:budgetmane/state/settings/settings_provider.dart';
import 'package:budgetmane/state/sms/paste_sms_command.dart';
import 'package:budgetmane/state/transactions/transactions_provider.dart';
import 'package:budgetmane/ui/screens/awards/awards_preview_section.dart';
import 'package:budgetmane/ui/screens/awards/awards_screen.dart';
import 'package:budgetmane/ui/screens/budget_detail/budget_detail_screen.dart';
import 'package:budgetmane/ui/screens/budgets/budgets_screen.dart';
import 'package:budgetmane/ui/screens/inbox/inbox_screen.dart';
import 'package:budgetmane/ui/shell/nav_pill.dart';
import 'package:budgetmane/ui/shell/registrations.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';

/// The throwaway database's name (`<documents>/store_screenshots.sqlite`).
const _dbName = 'store_screenshots';

/// India Standard Time, UTC+05:30 all year.
const _ist = Duration(hours: 5, minutes: 30);

/// The UTC epoch milliseconds of a wall-clock time in IST.
int _istMs(int y, int m, int d, [int h = 0, int min = 0]) =>
    DateTime.utc(y, m, d, h, min).millisecondsSinceEpoch - _ist.inMilliseconds;

/// "Now" for the whole run: Saturday 2026-10-24, 19:30 IST.
final _now = _istMs(2026, 10, 24, 19, 30);

/// A clock whose "now" the seeding moves back in time, in IST.
class _DemoClock implements Clock {
  int now = _now;

  @override
  int nowUtcMs() => now;

  @override
  Duration localOffsetAt(int utcMs) => _ist;
}

/// Two bank alerts waiting in the Inbox (made-up accounts and references).
const _pending = [
  (
    sender: 'VM-HDFCBK-T',
    body:
        'Rs.380.00 debited from A/c XX4521 on 24-10-26 to VPA swiggy@icici. '
        'UPI Ref 629712340001.',
  ),
  (
    sender: 'VM-HDFCBK-T',
    body: 'INR 1,240.00 spent on Debit Card XX5566 at DMART on 24-10-26.',
  ),
];

Future<void> _deleteDatabaseFiles() async {
  final dir = await getApplicationDocumentsDirectory();
  for (final suffix in ['', '-wal', '-shm', '-journal']) {
    final file = File('${dir.path}/$_dbName.sqlite$suffix');
    if (file.existsSync()) file.deleteSync();
  }
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('store screenshots', (tester) async {
    await _deleteDatabaseFiles();
    final clock = _DemoClock();
    final db = AppDatabase(driftDatabase(name: _dbName));
    final (:container, :smsCapture) = await bootstrap(
      db,
      overrides: [clockProvider.overrideWithValue(clock)],
    );
    addTearDown(() async {
      container.dispose();
      await db.close();
      await _deleteDatabaseFiles();
    });

    final budgets = await _seed(container, db, clock);

    await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    final l10n = await AppLocalizations.delegate.load(const Locale('en'));

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: BudgetManeApp(
          registrations: buildRegistrations(smsCapture: smsCapture),
        ),
      ),
    );
    await binding.convertFlutterSurfaceToImage();
    await _settle(tester);

    Finder tab(String label) =>
        find.descendant(of: find.byType(NavPill), matching: find.text(label));

    // 1: Home.
    await _settle(tester);
    await binding.takeScreenshot('1');

    // 2: Budget detail of the hurt budget, from its Budgets card.
    await tester.tap(tab(l10n.budgetTab));
    await _settle(tester);
    await tester.tap(
      find.byKey(BudgetsScreen.cardKey(budgets['groceries']!.id)),
    );
    await _settle(tester);
    expect(find.byType(BudgetDetailScreen), findsOneWidget);
    await binding.takeScreenshot('2');

    // 3: Inbox with the two pending SMS.
    await tester.tap(tab(l10n.smsTab));
    await _settle(tester);
    expect(find.byType(InboxScreen), findsOneWidget);
    await binding.takeScreenshot('3');

    // 4: Awards, from the preview on the You tab.
    await tester.tap(tab(l10n.appTabYou));
    await _settle(tester);
    await tester.scrollUntilVisible(
      find.byKey(AwardsPreviewSection.cardKey),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byKey(AwardsPreviewSection.cardKey));
    await _settle(tester);
    expect(find.byType(AwardsScreen), findsOneWidget);
    await binding.takeScreenshot('4');
  });
}

/// Pumps frames for a while, letting the database streams and the
/// animations finish (the app never settles while a timer is pending).
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 30; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Seeds the demo ledger: onboarding done, three budgets since July (one
/// healthy, one hurt, one near debt this period), a daily log through
/// September, 16 transactions in October, two pending SMS and the award
/// unlocks the history earned, all already celebrated. Returns the budgets by
/// category slug.
Future<Map<String, Budget>> _seed(
  ProviderContainer container,
  AppDatabase db,
  _DemoClock clock,
) async {
  // No evaluation while the clock is moved back for the history.
  final evaluator = container.read(awardEvaluatorProvider.notifier);
  await evaluator.pause();

  await db
      .into(db.settings)
      .insert(
        SettingsCompanion.insert(key: 'onboardingDone', valueJson: 'true'),
      );
  await container.read(settingsProvider.notifier).load();

  final ids = {
    for (final c in await db.select(db.categories).get()) c.slug: c.id,
  };

  // Started the evening before July's period, so every month since counts.
  clock.now = _istMs(2026, 6, 30, 20);
  final budgets = <String, Budget>{};
  for (final (slug, rupees) in [
    ('food', 12000),
    ('groceries', 8000),
    ('shopping', 5000),
  ]) {
    budgets[slug] = await container
        .read(budgetRepositoryProvider)
        .create(
          categoryId: ids[slug]!,
          limit: Money(rupees * 100, 'INR'),
          carryPenalty: false,
        );
  }

  final transactions = container.read(transactionRepositoryProvider);
  var n = 0;
  Future<void> add(
    String slug,
    int rupees,
    String merchant,
    int at, {
    TransactionDirection direction = TransactionDirection.debit,
  }) => transactions.restore(
    Transaction(
      id: 'demo-${n++}',
      direction: direction,
      amount: Money(rupees * 100, 'INR'),
      merchant: merchant,
      categoryId: ids[slug]!,
      occurredAt: at,
      createdAt: at,
      origin: TransactionOrigin.manual,
      status: TransactionStatus.manual,
    ),
  );

  // July to September: one small spend a day, every budget well under.
  const history = [
    ('food', 280, 'Swiggy'),
    ('groceries', 320, 'BigBasket'),
    ('shopping', 190, 'Amazon'),
    ('food', 160, 'Chai Point'),
    ('groceries', 240, 'DMart'),
  ];
  var day = DateTime.utc(2026, 7, 1);
  var i = 0;
  while (day.isBefore(DateTime.utc(2026, 10, 1))) {
    final (slug, rupees, merchant) = history[i++ % history.length];
    await add(slug, rupees, merchant, _istMs(day.year, day.month, day.day, 20));
    day = day.add(const Duration(days: 1));
  }

  // October: food healthy, groceries hurt, shopping near debt.
  final october = [
    (1, 'food', 640, 'Zomato'),
    (1, 'transfers', 85000, 'Salary'),
    (3, 'groceries', 1850, 'BigBasket'),
    (5, 'shopping', 2200, 'Myntra'),
    (7, 'food', 420, 'Swiggy'),
    (9, 'groceries', 1320, 'DMart'),
    (11, 'shopping', 1490, 'Amazon'),
    (13, 'food', 980, 'Barbeque Nation'),
    (15, 'groceries', 760, 'Nature’s Basket'),
    (17, 'shopping', 860, 'Decathlon'),
    (18, 'food', 350, 'Chai Point'),
    (19, 'groceries', 940, 'Zepto'),
    (21, 'food', 560, 'Swiggy'),
    (22, 'shopping', 280, 'Amazon'),
    (23, 'groceries', 410, 'Blinkit'),
    (24, 'food', 240, 'Third Wave Coffee'),
  ];
  for (final (d, slug, rupees, merchant) in october) {
    await add(
      slug,
      rupees,
      merchant,
      _istMs(2026, 10, d, slug == 'transfers' ? 10 : 20),
      direction: slug == 'transfers'
          ? TransactionDirection.credit
          : TransactionDirection.debit,
    );
  }

  // Two bank alerts pasted this afternoon, waiting for review.
  clock.now = _istMs(2026, 10, 24, 15, 10);
  for (final sms in _pending) {
    final outcome = await container
        .read(pasteSmsCommandProvider.notifier)
        .paste(sender: sms.sender, body: sms.body);
    expect(outcome, PasteOutcome.added, reason: sms.body);
  }
  clock.now = _now;

  // The awards the history earned, unlocked when they were earned and
  // already celebrated, so no celebration covers the screenshots.
  final awards = container.read(awardRepositoryProvider);
  for (final (id, at) in [
    ('first-budget', _istMs(2026, 6, 30, 20)),
    ('first-log', _istMs(2026, 7, 1, 20)),
    ('log-streak-7', _istMs(2026, 7, 7, 20)),
    ('survivor', _istMs(2026, 8, 1, 9)),
    ('untouched', _istMs(2026, 8, 1, 9)),
    ('full-house', _istMs(2026, 8, 1, 9)),
    ('log-streak-30', _istMs(2026, 7, 30, 20)),
    ('level-5', _istMs(2026, 8, 24, 20)),
    ('period-streak-3', _istMs(2026, 10, 1, 9)),
  ]) {
    expect(GameCatalog.awardIds, contains(id));
    await awards.unlock([id], at);
    await awards.markSeen([id], at);
  }

  // Let the evaluator catch up on the seeded ledger, then mark whatever it
  // unlocked as seen too.
  evaluator.resume();
  await Future<void>.delayed(const Duration(seconds: 3));
  final unseen = [
    for (final u in await awards.all())
      if (u.seenAt == null && GameCatalog.awardIds.contains(u.awardId))
        u.awardId,
  ];
  if (unseen.isNotEmpty) await awards.markSeen(unseen, _now);
  return budgets;
}
