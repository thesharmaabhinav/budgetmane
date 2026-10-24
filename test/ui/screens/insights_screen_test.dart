import 'package:budgetmane/data/db/app_database.dart';
import 'package:budgetmane/domain/ledger/model/transaction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_direction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_origin.dart';
import 'package:budgetmane/domain/ledger/model/transaction_status.dart';
import 'package:budgetmane/domain/money/model/money.dart';
import 'package:budgetmane/domain/time/model/range_kind.dart';
import 'package:budgetmane/l10n/app_localizations.dart';
import 'package:budgetmane/main.dart';
import 'package:budgetmane/state/categories/categories_provider.dart';
import 'package:budgetmane/state/clock_provider.dart';
import 'package:budgetmane/state/database_provider.dart';
import 'package:budgetmane/state/insights/insights_provider.dart';
import 'package:budgetmane/state/settings/settings_provider.dart';
import 'package:budgetmane/state/sms/sms_capture_available_provider.dart';
import 'package:budgetmane/state/transactions/transactions_provider.dart';
import 'package:budgetmane/ui/screens/insights/insights_screen.dart';
import 'package:budgetmane/ui/screens/transaction_sheet/transaction_sheet.dart';
import 'package:budgetmane/ui/shell/nav_pill.dart';
import 'package:budgetmane/ui/shell/registrations.dart';
import 'package:budgetmane/ui/theme/app_colors.dart';
import 'package:budgetmane/ui/theme/app_theme.dart';
import 'package:budgetmane/ui/theme/app_typography.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_sms_channels.dart';
import '../../support/fixed_clock.dart';
import '../../support/onboarded.dart';
import '../../support/still_clock_tick.dart';
import '../../support/test_database.dart';
import '../shell/shell_harness.dart' show english;

void main() {
  // Sunday 2026-10-18 14:35 IST.
  final oct18 = localMs(ist, 2026, 10, 18, 14, 35);
  final colors = AppTheme.light.extension<AppColors>()!;
  late AppLocalizations l10n;
  late AppDatabase db;
  late ProviderContainer container;
  late Map<String, String> ids;
  late FakeSmsChannel sms;

  setUpAll(() async => l10n = await english());

  /// A fresh onboarded app database at [now] with periodStartDay 15 and SMS
  /// capture [captureOn] (off by default).
  Future<void> boot({
    int? now,
    bool captureOn = false,
    List<Override> extra = const [],
  }) async {
    db = openTestDatabase();
    sms = FakeSmsChannel(status: captureStatus(listenerEnabled: captureOn));
    container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        stillClockTickOverride(),
        clockProvider.overrideWithValue(
          FixedClock(now ?? oct18, offsetAt: fixedZone(ist)),
        ),
        ...fakeSmsChannelOverrides(FakePlatformChannel(), sms),
        ...extra,
      ],
    );
    await container.read(categoryRepositoryProvider).seedIfEmpty();
    await markOnboarded(container);
    await container.read(settingsProvider.notifier).setPeriodStartDay(15);
    ids = {for (final c in await db.select(db.categories).get()) c.slug: c.id};
  }

  tearDown(() async {
    container.dispose();
    await db.close();
  });

  var n = 0;
  Future<void> put(
    WidgetTester tester,
    Money amount, {
    int month = 10,
    int day = 18,
    int year = 2026,
    TransactionDirection direction = TransactionDirection.debit,
    TransactionStatus status = TransactionStatus.manual,
  }) async {
    final id = 'tx${n++}';
    final at = localMs(ist, year, month, day, 9);
    await tester.runAsync(
      () => container
          .read(transactionRepositoryProvider)
          .restore(
            Transaction(
              id: id,
              direction: direction,
              amount: amount,
              merchant: 'Shop $id',
              categoryId: ids['food']!,
              occurredAt: at,
              createdAt: at,
              origin: status == TransactionStatus.manual
                  ? TransactionOrigin.manual
                  : TransactionOrigin.sms,
              status: status,
              sourceHash: status == TransactionStatus.manual ? null : id,
            ),
          ),
    );
  }

  /// Pumps the app and opens the Insights tab.
  Future<void> openInsights(WidgetTester tester) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: BudgetManeApp(registrations: buildRegistrations()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(NavPill),
        matching: find.text(l10n.insightsTab),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(InsightsScreen), findsOneWidget);
  }

  Future<void> tapKey(WidgetTester tester, Key key) async {
    await tester.ensureVisible(find.byKey(key));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(key));
    await tester.pumpAndSettle();
  }

  String subtitle(WidgetTester tester) =>
      tester.widget<Text>(find.byKey(InsightsScreen.subtitleKey)).data!;

  bool selected(WidgetTester tester, RangeKind kind) =>
      tester
          .getSemantics(find.byKey(InsightsScreen.switchKey(kind)))
          .flagsCollection
          .isSelected
          .toBoolOrNull() ??
      false;

  Finder inSection(Key section, String text) =>
      find.descendant(of: find.byKey(section), matching: find.text(text));

  testWidgets('the Insights tab sits between Inbox and You and opens with '
      'Week / Month / Year, Month selected', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.runAsync(boot);
    await openInsights(tester);

    Finder inPill(String text) =>
        find.descendant(of: find.byType(NavPill), matching: find.text(text));
    final inbox = tester.getCenter(inPill(l10n.smsTab)).dx;
    final insights = tester.getCenter(inPill(l10n.insightsTab)).dx;
    final you = tester.getCenter(inPill(l10n.appTabYou)).dx;
    expect(inbox, lessThan(insights));
    expect(insights, lessThan(you));

    final title = find.descendant(
      of: find.byType(InsightsScreen),
      matching: find.text(l10n.insightsTitle),
    );
    expect(title, findsOneWidget);
    expect(tester.getSemantics(title), isSemantics(isHeader: true));
    for (final (kind, label) in [
      (RangeKind.week, l10n.insightsWeek),
      (RangeKind.period, l10n.insightsMonth),
      (RangeKind.year, l10n.insightsYear),
    ]) {
      expect(
        find.descendant(
          of: find.byKey(InsightsScreen.switchKey(kind)),
          matching: find.text(label),
        ),
        findsOneWidget,
      );
    }
    expect(selected(tester, RangeKind.period), isTrue);
    expect(selected(tester, RangeKind.week), isFalse);
    expect(selected(tester, RangeKind.year), isFalse);
    expect(subtitle(tester), 'Oct 15 – Nov 14');
    handle.dispose();
  });

  testWidgets('a Month that crosses a year shows both years', (tester) async {
    await tester.runAsync(() => boot(now: localMs(ist, 2026, 12, 20, 10)));
    await openInsights(tester);
    expect(subtitle(tester), 'Dec 15, 2026 – Jan 14, 2027');
  });

  testWidgets('Week and Year switch the subtitle and totals, and the choice '
      'survives a tab switch', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.runAsync(boot);
    await put(tester, Money(10000, 'INR'), day: 12); // Mon, this week
    await put(tester, Money(20000, 'INR'), day: 16); // this week and period
    await put(tester, Money(40000, 'INR'), day: 2); // this year only
    await put(tester, Money(80000, 'INR'), year: 2025, month: 12, day: 31);
    await openInsights(tester);
    expect(inSection(InsightsScreen.debitsKey, '−₹200'), findsOneWidget);

    await tapKey(tester, InsightsScreen.switchKey(RangeKind.week));
    expect(selected(tester, RangeKind.week), isTrue);
    expect(selected(tester, RangeKind.period), isFalse);
    expect(subtitle(tester), 'Oct 12 – Oct 18');
    expect(inSection(InsightsScreen.debitsKey, '−₹300'), findsOneWidget);

    await tapKey(tester, InsightsScreen.switchKey(RangeKind.year));
    expect(selected(tester, RangeKind.year), isTrue);
    expect(subtitle(tester), 'Jan 1 – Dec 31');
    expect(inSection(InsightsScreen.debitsKey, '−₹700'), findsOneWidget);

    // Away to Home and back: Year is still selected.
    await tester.tap(
      find.descendant(
        of: find.byType(NavPill),
        matching: find.text(l10n.appTabHome),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(NavPill),
        matching: find.text(l10n.insightsTab),
      ),
    );
    await tester.pumpAndSettle();
    expect(selected(tester, RangeKind.year), isTrue);
    expect(container.read(insightsRangeProvider), RangeKind.year);
    handle.dispose();
  });

  testWidgets('counted INR and USD rows show per currency in money-hero; '
      'review and ignored rows are left out', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.runAsync(boot);
    await put(tester, Money(45000, 'INR'));
    await put(tester, Money(30000, 'INR'), day: 16);
    await put(tester, Money(1299, 'USD'));
    await put(
      tester,
      Money(200000, 'INR'),
      direction: TransactionDirection.credit,
    );
    await put(tester, Money(999, 'INR'), status: TransactionStatus.review);
    await put(tester, Money(888, 'INR'), status: TransactionStatus.ignored);
    await openInsights(tester);

    expect(inSection(InsightsScreen.debitsKey, l10n.insightsSpent), findsOne);
    expect(inSection(InsightsScreen.debitsKey, '−₹750'), findsOneWidget);
    expect(inSection(InsightsScreen.debitsKey, '−\$12.99'), findsOneWidget);
    expect(
      inSection(InsightsScreen.creditsKey, l10n.insightsReceived),
      findsOneWidget,
    );
    expect(inSection(InsightsScreen.creditsKey, '+₹2,000'), findsOneWidget);
    expect(find.byKey(InsightsScreen.emptyKey), findsNothing);

    // Spent above Received; ₹ above $.
    expect(
      tester.getTopLeft(find.byKey(InsightsScreen.debitsKey)).dy,
      lessThan(tester.getTopLeft(find.byKey(InsightsScreen.creditsKey)).dy),
    );
    expect(
      tester.getTopLeft(inSection(InsightsScreen.debitsKey, '−₹750')).dy,
      lessThan(
        tester.getTopLeft(inSection(InsightsScreen.debitsKey, '−\$12.99')).dy,
      ),
    );

    TextStyle style(Key section, String text) =>
        tester.widget<Text>(inSection(section, text)).style!;
    for (final s in [
      style(InsightsScreen.debitsKey, '−₹750'),
      style(InsightsScreen.debitsKey, '−\$12.99'),
    ]) {
      expect(s.color, colors.debit);
      expect(s.fontSize, AppTypography.moneyHero.fontSize);
      expect(s.fontWeight, AppTypography.moneyHero.fontWeight);
      expect(s.fontFeatures, contains(const FontFeature.tabularFigures()));
    }
    final credit = style(InsightsScreen.creditsKey, '+₹2,000');
    expect(credit.color, colors.credit);
    expect(credit.fontSize, AppTypography.moneyHero.fontSize);

    expect(
      tester.getSemantics(find.byKey(InsightsScreen.debitsKey)),
      isSemantics(label: 'Spent: ₹750, \$12.99'),
    );
    expect(
      tester.getSemantics(find.byKey(InsightsScreen.creditsKey)),
      isSemantics(label: 'Received: ₹2,000'),
    );
    handle.dispose();
  });

  testWidgets('a direction with no amounts is left out', (tester) async {
    await tester.runAsync(boot);
    await put(
      tester,
      Money(200000, 'INR'),
      direction: TransactionDirection.credit,
    );
    await openInsights(tester);
    expect(find.byKey(InsightsScreen.creditsKey), findsOneWidget);
    expect(find.byKey(InsightsScreen.debitsKey), findsNothing);
    expect(find.text(l10n.insightsSpent), findsNothing);
  });

  testWidgets('an empty ledger shows the empty state with Add and, while '
      'capture is off, Turn on SMS capture', (tester) async {
    await tester.runAsync(boot);
    await openInsights(tester);
    expect(find.byKey(InsightsScreen.emptyKey), findsOneWidget);
    expect(
      find.text('Nothing logged yet. Add one, or let your bank SMS land here.'),
      findsOneWidget,
    );
    expect(find.byKey(InsightsScreen.addKey), findsOneWidget);
    expect(find.byKey(InsightsScreen.turnOnKey), findsOneWidget);
    expect(find.byKey(InsightsScreen.debitsKey), findsNothing);
    expect(find.byKey(InsightsScreen.creditsKey), findsNothing);
    // The dates still show.
    expect(subtitle(tester), 'Oct 15 – Nov 14');

    await tapKey(tester, InsightsScreen.turnOnKey);
    expect(sms.calls, contains('openAccessSettings'));
  });

  testWidgets('only review and ignored rows in range show the empty state', (
    tester,
  ) async {
    await tester.runAsync(boot);
    await put(tester, Money(999, 'INR'), status: TransactionStatus.review);
    await put(tester, Money(888, 'INR'), status: TransactionStatus.ignored);
    await put(tester, Money(777, 'INR'), day: 14); // last period
    await openInsights(tester);
    expect(find.byKey(InsightsScreen.emptyKey), findsOneWidget);
    expect(find.byKey(InsightsScreen.debitsKey), findsNothing);
  });

  testWidgets('with capture available, Turn on SMS capture is hidden', (
    tester,
  ) async {
    await tester.runAsync(() => boot(captureOn: true));
    await openInsights(tester);
    expect(find.byKey(InsightsScreen.emptyKey), findsOneWidget);
    expect(find.byKey(InsightsScreen.addKey), findsOneWidget);
    expect(find.byKey(InsightsScreen.turnOnKey), findsNothing);
  });

  testWidgets('with capture in error, Turn on SMS capture is hidden', (
    tester,
  ) async {
    await tester.runAsync(boot);
    sms.errors['status'] = channelError('status');
    await openInsights(tester);
    expect(container.read(smsCaptureAvailableProvider).hasError, isTrue);
    expect(find.byKey(InsightsScreen.emptyKey), findsOneWidget);
    expect(find.byKey(InsightsScreen.turnOnKey), findsNothing);
  });

  testWidgets('Add opens the transaction sheet', (tester) async {
    tester.view.devicePixelRatio = 2;
    tester.view.physicalSize = const Size(400 * 2, 1600 * 2);
    addTearDown(tester.view.reset);
    await tester.runAsync(boot);
    await openInsights(tester);
    await tapKey(tester, InsightsScreen.addKey);
    expect(find.byType(TransactionSheet), findsOneWidget);
  });

  testWidgets('a stream error shows insightsLoadFailed', (tester) async {
    await tester.runAsync(
      () => boot(
        extra: [
          insightsTotalsProvider.overrideWith(
            (ref, kind) => Stream.error(Exception('read failed')),
          ),
        ],
      ),
    );
    await openInsights(tester);
    expect(find.byKey(InsightsScreen.errorKey), findsOneWidget);
    expect(find.text(l10n.insightsLoadFailed), findsOneWidget);
    expect(find.byKey(InsightsScreen.emptyKey), findsNothing);
    expect(find.byKey(InsightsScreen.debitsKey), findsNothing);
  });

  for (final withTotals in [true, false]) {
    testWidgets('passes tap-target guidelines at a text scale of 2.0 on a '
        '360dp phone with no overflow (${withTotals ? 'totals' : 'empty'})', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      tester.view.devicePixelRatio = 3;
      tester.view.physicalSize = const Size(360 * 3, 740 * 3);
      addTearDown(tester.view.reset);
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.runAsync(boot);
      if (withTotals) {
        await put(tester, Money(123456789, 'INR'));
        await put(tester, Money(1299, 'USD'));
        await put(tester, Money(1234500, 'EUR'));
        await put(
          tester,
          Money(987654321, 'INR'),
          direction: TransactionDirection.credit,
        );
      }
      await openInsights(tester);
      expect(tester.takeException(), isNull);
      expect(
        find.byKey(
          withTotals ? InsightsScreen.debitsKey : InsightsScreen.emptyKey,
        ),
        findsOneWidget,
      );
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      handle.dispose();
    });
  }
}
