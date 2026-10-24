import 'package:budgetmane/data/db/app_database.dart';
import 'package:budgetmane/domain/budget/model/budget.dart';
import 'package:budgetmane/domain/ledger/model/ledger_query.dart';
import 'package:budgetmane/domain/ledger/model/transaction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_direction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_origin.dart';
import 'package:budgetmane/domain/ledger/model/transaction_status.dart';
import 'package:budgetmane/domain/money/model/money.dart';
import 'package:budgetmane/domain/time/model/range_kind.dart';
import 'package:budgetmane/l10n/app_localizations.dart';
import 'package:budgetmane/main.dart';
import 'package:budgetmane/state/budget/budget_repository_provider.dart';
import 'package:budgetmane/state/budget/home_health_provider.dart';
import 'package:budgetmane/state/categories/categories_provider.dart';
import 'package:budgetmane/state/clock_provider.dart';
import 'package:budgetmane/state/database_provider.dart';
import 'package:budgetmane/state/insights/insights_provider.dart';
import 'package:budgetmane/state/settings/settings_provider.dart';
import 'package:budgetmane/state/sms/sms_capture_available_provider.dart';
import 'package:budgetmane/state/transactions/transactions_provider.dart';
import 'package:budgetmane/ui/screens/all_transactions/all_transactions_screen.dart';
import 'package:budgetmane/ui/screens/home/health_card.dart';
import 'package:budgetmane/ui/screens/insights/category_chart.dart';
import 'package:budgetmane/ui/screens/insights/insights_screen.dart';
import 'package:budgetmane/ui/screens/transaction_sheet/transaction_sheet.dart';
import 'package:budgetmane/ui/shell/nav_pill.dart';
import 'package:budgetmane/ui/shell/registrations.dart';
import 'package:budgetmane/ui/theme/app_colors.dart';
import 'package:budgetmane/ui/theme/app_theme.dart';
import 'package:budgetmane/ui/theme/app_tokens.dart';
import 'package:budgetmane/ui/theme/app_typography.dart';
import 'package:budgetmane/ui/theme/category_palette.dart';
import 'package:budgetmane/ui/widgets/headers/back_header.dart';
import 'package:budgetmane/ui/widgets/transaction_row.dart';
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
  late MutableClock clock;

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
          clock = MutableClock(now ?? oct18, offsetAt: fixedZone(ist)),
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
    String slug = 'food',
    String? txId,
  }) async {
    final id = txId ?? 'tx${n++}';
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
              categoryId: ids[slug]!,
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

  group('category breakdown', () {
    const debit = TransactionDirection.debit;
    const credit = TransactionDirection.credit;

    void useTallView(WidgetTester tester) {
      tester.view.devicePixelRatio = 2;
      tester.view.physicalSize = const Size(400 * 2, 2400 * 2);
      addTearDown(tester.view.reset);
    }

    /// Food & dining ₹4,850, Travel ₹4,850 and Bills ₹9,000 (two rows), all
    /// counted INR debits this Month.
    Future<void> putThree(WidgetTester tester) async {
      await put(tester, Money(485000, 'INR'), txId: 'food1');
      await put(tester, Money(485000, 'INR'), slug: 'travel', day: 16);
      await put(tester, Money(500000, 'INR'), slug: 'bills', day: 16);
      await put(tester, Money(400000, 'INR'), slug: 'bills', day: 17);
    }

    Finder inChart(TransactionDirection d, String currency, String text) =>
        find.descendant(
          of: find.byKey(CategoryChart.chartKey(d, currency)),
          matching: find.text(text),
        );

    Finder bar(TransactionDirection d, String currency, String slug) =>
        find.byKey(CategoryChart.barKey(d, currency, ids[slug]!));

    String summary(WidgetTester tester, TransactionDirection d, String c) =>
        tester.widget<Text>(find.byKey(CategoryChart.summaryKey(d, c))).data!;

    testWidgets('one directly labeled bar per category, largest first, with '
        'a summary, category color on the bar and icon only', (tester) async {
      final handle = tester.ensureSemantics();
      useTallView(tester);
      await tester.runAsync(boot);
      await putThree(tester);
      await openInsights(tester);

      expect(find.byType(CategoryChart), findsOneWidget);
      expect(inChart(debit, 'INR', 'Spent by category'), findsOneWidget);
      expect(
        tester.getSemantics(inChart(debit, 'INR', 'Spent by category')),
        isSemantics(isHeader: true),
      );
      expect(
        summary(tester, debit, 'INR'),
        'Bills is your biggest spend this month, ₹9,000',
      );
      // The summary sits above the bars.
      expect(
        tester
            .getTopLeft(find.byKey(CategoryChart.summaryKey(debit, 'INR')))
            .dy,
        lessThan(tester.getTopLeft(bar(debit, 'INR', 'bills')).dy),
      );

      // Bills, Food & dining, Travel: descending, ties by name.
      final order = ['bills', 'food', 'travel'];
      final tops = [
        for (final s in order) tester.getTopLeft(bar(debit, 'INR', s)).dy,
      ];
      expect(tops, orderedEquals([...tops]..sort()));

      final rows = {
        'bills': ('Bills', '₹9,000', 'cat-bills'),
        'food': ('Food & dining', '₹4,850', 'cat-food'),
        'travel': ('Travel', '₹4,850', 'cat-travel'),
      };
      for (final MapEntry(key: slug, value: (name, amount, token))
          in rows.entries) {
        final row = bar(debit, 'INR', slug);
        Finder inRow(Finder f) => find.descendant(of: row, matching: f);
        final tint = CategoryPalette.resolve(token).resolve(Brightness.light);

        final nameText = tester.widget<Text>(inRow(find.text(name)));
        expect(nameText.style!.color, colors.inkPrimary);
        final amountText = tester.widget<Text>(inRow(find.text(amount)));
        expect(amountText.style!.color, colors.inkPrimary);
        expect(amountText.style!.fontSize, AppTypography.moneyRow.fontSize);
        expect(amountText.style!.fontWeight, AppTypography.moneyRow.fontWeight);
        expect(tester.widget<Icon>(inRow(find.byType(Icon))).color, tint);

        final fill = tester.widget<Container>(
          find.byKey(CategoryChart.barFillKey(debit, 'INR', ids[slug]!)),
        );
        final decoration = fill.decoration! as BoxDecoration;
        expect(decoration.color, tint);
        expect(decoration.borderRadius, BorderRadius.circular(AppRadius.xs));

        expect(tester.getSize(row).height, greaterThanOrEqualTo(48));
        expect(
          tester.getSemantics(row),
          isSemantics(
            label: '$name, $amount',
            isButton: true,
            hasTapAction: true,
          ),
        );
      }

      // Width is proportional to the largest total.
      double width(String slug) => tester
          .getSize(
            find.byKey(CategoryChart.barFillKey(debit, 'INR', ids[slug]!)),
          )
          .width;
      expect(width('food') / width('bills'), closeTo(4850 / 9000, 0.01));
      expect(width('travel'), width('food'));

      // One currency: no ISO code in the heading; no credits chart.
      expect(find.textContaining('·'), findsNothing);
      expect(find.text('Received by category'), findsNothing);
      handle.dispose();
    });

    testWidgets('the summary names the range: this week, this year', (
      tester,
    ) async {
      useTallView(tester);
      await tester.runAsync(boot);
      await putThree(tester);
      await openInsights(tester);
      await tapKey(tester, InsightsScreen.switchKey(RangeKind.week));
      expect(
        summary(tester, debit, 'INR'),
        'Bills is your biggest spend this week, ₹9,000',
      );
      await tapKey(tester, InsightsScreen.switchKey(RangeKind.year));
      expect(
        summary(tester, debit, 'INR'),
        'Bills is your biggest spend this year, ₹9,000',
      );
    });

    testWidgets('INR and USD debits with INR credits give three charts, '
        'each with its own summary', (tester) async {
      useTallView(tester);
      await tester.runAsync(boot);
      await put(tester, Money(485000, 'INR'));
      await put(tester, Money(1299, 'USD'), slug: 'travel');
      await put(
        tester,
        Money(5000000, 'INR'),
        slug: 'shopping',
        direction: credit,
      );
      await openInsights(tester);

      final keys = [
        CategoryChart.chartKey(debit, 'INR'),
        CategoryChart.chartKey(debit, 'USD'),
        CategoryChart.chartKey(credit, 'INR'),
      ];
      expect(find.byType(CategoryChart), findsNWidgets(3));
      final tops = [for (final k in keys) tester.getTopLeft(find.byKey(k)).dy];
      expect(tops, orderedEquals([...tops]..sort()));
      // Charts sit under the totals.
      expect(
        tester.getTopLeft(find.byKey(InsightsScreen.creditsKey)).dy,
        lessThan(tops.first),
      );

      expect(inChart(debit, 'INR', 'Spent by category · INR'), findsOne);
      expect(inChart(debit, 'USD', 'Spent by category · USD'), findsOne);
      expect(inChart(credit, 'INR', 'Received by category'), findsOne);
      expect(
        summary(tester, debit, 'INR'),
        'Food & dining is your biggest spend this month, ₹4,850',
      );
      expect(
        summary(tester, debit, 'USD'),
        'Travel is your biggest spend this month, \$12.99',
      );
      expect(
        summary(tester, credit, 'INR'),
        'Shopping is your biggest income this month, ₹50,000',
      );
    });

    testWidgets('only credits: no Spent chart at all', (tester) async {
      useTallView(tester);
      await tester.runAsync(boot);
      await put(tester, Money(5000000, 'INR'), direction: credit);
      await openInsights(tester);
      expect(find.byType(CategoryChart), findsOneWidget);
      expect(find.byKey(CategoryChart.chartKey(debit, 'INR')), findsNothing);
      expect(find.text('Spent by category'), findsNothing);
      expect(find.textContaining('biggest spend'), findsNothing);
      expect(find.byKey(CategoryChart.chartKey(credit, 'INR')), findsOne);
    });

    testWidgets('nothing counted: no chart, only the empty state', (
      tester,
    ) async {
      useTallView(tester);
      await tester.runAsync(boot);
      await put(tester, Money(999, 'INR'), status: TransactionStatus.review);
      await openInsights(tester);
      expect(find.byKey(InsightsScreen.emptyKey), findsOneWidget);
      expect(find.byType(CategoryChart), findsNothing);
    });

    testWidgets('tapping the Food bar opens its counted rows in the Month', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      useTallView(tester);
      await tester.runAsync(boot);
      await putThree(tester);
      await put(tester, Money(100, 'INR'), txId: 'food2', day: 20);
      await put(
        tester,
        Money(999, 'INR'),
        txId: 'foodReview',
        status: TransactionStatus.review,
      );
      await put(tester, Money(777, 'INR'), txId: 'foodBefore', day: 14);
      await openInsights(tester);
      expect(
        tester.getSemantics(bar(debit, 'INR', 'food')),
        isSemantics(label: 'Food & dining, ₹4,851'),
      );

      await tapKey(tester, CategoryChart.barKey(debit, 'INR', ids['food']!));
      expect(find.byType(AllTransactionsScreen), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(BackHeader),
          matching: find.text('Food & dining'),
        ),
        findsOneWidget,
      );
      expect(
        tester
            .widget<Text>(find.byKey(AllTransactionsScreen.rangeLabelKey))
            .data,
        'Oct 15 – Nov 14 · Spent · INR',
      );
      expect(
        tester
            .getSemantics(
              find.byKey(
                AllTransactionsScreen.filterKey(LedgerStatusFilter.counted),
              ),
            )
            .flagsCollection
            .isSelected
            .toBoolOrNull(),
        isTrue,
      );
      final shown = tester
          .widgetList<TransactionTile>(find.byType(TransactionTile))
          .map((t) => t.transaction)
          .toList();
      expect(shown.map((t) => t.id).toSet(), {'food1', 'food2'});
      expect(
        shown.map((t) => t.amount).reduce((a, b) => a + b),
        Money(485100, 'INR'),
      );
      handle.dispose();
    });

    testWidgets('a mixed Food category: each bar drills into exactly the rows '
        'that add up to it, and its label names the scope', (tester) async {
      final handle = tester.ensureSemantics();
      useTallView(tester);
      await tester.runAsync(boot);
      // Food this Month: INR debits ₹4,850, an INR refund ₹500, a USD debit
      // $10 and a review INR debit.
      await put(tester, Money(400000, 'INR'), txId: 'inr1', day: 16);
      await put(tester, Money(85000, 'INR'), txId: 'inr2', day: 17);
      await put(tester, Money(50000, 'INR'), txId: 'refund', direction: credit);
      await put(tester, Money(1000, 'USD'), txId: 'usd');
      await put(
        tester,
        Money(999, 'INR'),
        txId: 'review',
        status: TransactionStatus.review,
      );
      await openInsights(tester);
      expect(
        tester.getSemantics(bar(debit, 'INR', 'food')),
        isSemantics(label: 'Food & dining, ₹4,850'),
      );
      expect(
        tester.getSemantics(bar(credit, 'INR', 'food')),
        isSemantics(label: 'Food & dining, ₹500'),
      );

      Future<List<Transaction>> drill(
        TransactionDirection d,
        String currency,
        String label,
      ) async {
        await tapKey(tester, CategoryChart.barKey(d, currency, ids['food']!));
        expect(find.byType(AllTransactionsScreen), findsOneWidget);
        expect(
          tester
              .widget<Text>(find.byKey(AllTransactionsScreen.rangeLabelKey))
              .data,
          label,
        );
        expect(
          tester
              .getSemantics(
                find.byKey(
                  AllTransactionsScreen.filterKey(LedgerStatusFilter.counted),
                ),
              )
              .flagsCollection
              .isSelected
              .toBoolOrNull(),
          isTrue,
        );
        final shown = tester
            .widgetList<TransactionTile>(find.byType(TransactionTile))
            .map((t) => t.transaction)
            .toList();
        Navigator.of(tester.element(find.byType(AllTransactionsScreen))).pop();
        await tester.pumpAndSettle();
        expect(find.byType(AllTransactionsScreen), findsNothing);
        return shown;
      }

      final spentInr = await drill(
        debit,
        'INR',
        'Oct 15 – Nov 14 · Spent · INR',
      );
      expect(spentInr.map((t) => t.id).toSet(), {'inr1', 'inr2'});
      expect(
        spentInr.map((t) => t.amount).reduce((a, b) => a + b),
        Money(485000, 'INR'),
      );

      final received = await drill(
        credit,
        'INR',
        'Oct 15 – Nov 14 · Received · INR',
      );
      expect(received.map((t) => t.id), ['refund']);
      expect(received.single.amount, Money(50000, 'INR'));

      final spentUsd = await drill(
        debit,
        'USD',
        'Oct 15 – Nov 14 · Spent · USD',
      );
      expect(spentUsd.map((t) => t.id), ['usd']);
      expect(spentUsd.single.amount, Money(1000, 'USD'));
      handle.dispose();
    });

    testWidgets('passes tap-target guidelines at a text scale of 2.0 on a '
        '360dp phone with three charts, with no overflow', (tester) async {
      final handle = tester.ensureSemantics();
      tester.view.devicePixelRatio = 3;
      tester.view.physicalSize = const Size(360 * 3, 740 * 3);
      addTearDown(tester.view.reset);
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.runAsync(boot);
      await put(tester, Money(123456789, 'INR'));
      await put(tester, Money(500000, 'INR'), slug: 'entertainment');
      await put(tester, Money(1299, 'USD'), slug: 'travel');
      await put(
        tester,
        Money(987654321, 'INR'),
        slug: 'shopping',
        direction: credit,
      );
      await openInsights(tester);
      // The list builds lazily: scroll to each chart's last bar in turn.
      for (final target in [
        bar(debit, 'INR', 'entertainment'),
        bar(debit, 'USD', 'travel'),
        bar(credit, 'INR', 'shopping'),
      ]) {
        await tester.scrollUntilVisible(
          target,
          200,
          scrollable: find
              .descendant(
                of: find.byType(InsightsScreen),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      }
      handle.dispose();
    });
  });

  group('overall health', () {
    /// Starts a budget on [slug] on 15 Oct, so the Month's rows count.
    Future<Budget> budget(
      WidgetTester tester,
      int limitRupees, {
      String slug = 'food',
    }) => tester
        .runAsync(() async {
          final previous = clock.now;
          clock.now = localMs(ist, 2026, 10, 15, 8);
          try {
            return await container
                .read(budgetRepositoryProvider)
                .create(
                  categoryId: ids[slug]!,
                  limit: Money(limitRupees * 100, 'INR'),
                  carryPenalty: false,
                );
          } finally {
            clock.now = previous;
          }
        })
        .then((b) => b!);

    /// Lets drift's watch streams deliver, then settles.
    Future<void> settle(WidgetTester tester) async {
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pumpAndSettle();
    }

    Finder card() => find.byKey(InsightsScreen.healthKey);

    Text inCard(WidgetTester tester, String text) => tester.widget<Text>(
      find.descendant(of: card(), matching: find.text(text)),
    );

    /// Opens Home and returns its health card's percent and band texts.
    Future<(Text, Text)> home(WidgetTester tester) async {
      await tester.tap(
        find.descendant(
          of: find.byType(NavPill),
          matching: find.text(l10n.appTabHome),
        ),
      );
      await tester.pumpAndSettle();
      return (
        tester.widget<Text>(find.byKey(HealthCard.percentKey)),
        tester.widget<Text>(find.byKey(HealthCard.bandKey)),
      );
    }

    /// Insights' percent and band match Home's, text and color.
    Future<void> expectMatchesHome(
      WidgetTester tester,
      String percent,
      String band,
    ) async {
      final p = inCard(tester, percent);
      final b = inCard(tester, band);
      final (homeP, homeB) = await home(tester);
      expect(homeP.data, p.data);
      expect(homeP.style!.color, p.style!.color);
      expect(homeB.data, b.data);
      expect(homeB.style!.color, b.style!.color);
    }

    for (final (spent, percent, band, label, color) in [
      (380, 62, 'healthy', 'Healthy', colors.hpHealthy),
      (750, 25, 'low', 'Low', colors.hpLow),
      (1500, 0, 'in debt', 'Debt', colors.hpDebt),
    ]) {
      testWidgets('₹$spent of ₹1,000: $percent% $label above the switch, '
          'the same as Home', (tester) async {
        final handle = tester.ensureSemantics();
        await tester.runAsync(boot);
        await budget(tester, 1000);
        await put(tester, Money(spent * 100, 'INR'));
        await openInsights(tester);

        expect(card(), findsOneWidget);
        final p = inCard(tester, '$percent%');
        expect(p.style!.color, color);
        expect(p.style!.fontSize, AppTypography.display.fontSize);
        expect(inCard(tester, label).style!.color, colors.inkSecondary);
        expect(
          find.descendant(
            of: card(),
            matching: find.text(l10n.budgetOverallTitle.toUpperCase()),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: card(),
            matching: find.bySemanticsLabel(
              'Overall health, $percent percent, $band',
            ),
          ),
          findsOneWidget,
        );
        expect(
          tester.getBottomLeft(card()).dy,
          lessThanOrEqualTo(
            tester
                .getTopLeft(
                  find.byKey(InsightsScreen.switchKey(RangeKind.period)),
                )
                .dy,
          ),
        );
        expect(find.byKey(InsightsScreen.debitsKey), findsOneWidget);
        await expectMatchesHome(tester, '$percent%', label);
        handle.dispose();
      });
    }

    testWidgets('no budgets: no health card or label', (tester) async {
      await tester.runAsync(boot);
      await put(tester, Money(50000, 'INR'));
      await openInsights(tester);
      expect(card(), findsNothing);
      expect(
        find.descendant(
          of: find.byType(InsightsScreen),
          matching: find.text(l10n.budgetOverallTitle.toUpperCase()),
        ),
        findsNothing,
      );
      expect(find.byKey(InsightsScreen.debitsKey), findsOneWidget);
    });

    testWidgets('an ended budget: no health card', (tester) async {
      await tester.runAsync(boot);
      final b = await budget(tester, 1000);
      await tester.runAsync(
        () => container.read(budgetRepositoryProvider).end(b.id),
      );
      await openInsights(tester);
      expect(card(), findsNothing);
      expect(find.byKey(InsightsScreen.emptyKey), findsOneWidget);
    });

    testWidgets("a new counted debit updates the percent to Home's value", (
      tester,
    ) async {
      await tester.runAsync(boot);
      await budget(tester, 1000);
      await put(tester, Money(38000, 'INR'));
      await openInsights(tester);
      expect(inCard(tester, '62%').style!.color, colors.hpHealthy);

      await put(tester, Money(13000, 'INR'));
      await settle(tester);
      expect(
        find.descendant(of: card(), matching: find.text('62%')),
        findsNothing,
      );
      expect(inCard(tester, '49%').style!.color, colors.hpHealthy);
      await expectMatchesHome(tester, '49%', 'Healthy');
    });

    testWidgets('with Insights open, a first budget shows the card, matching '
        'Home, and ending it hides the card', (tester) async {
      await tester.runAsync(boot);
      await put(tester, Money(38000, 'INR'));
      await openInsights(tester);
      expect(card(), findsNothing);

      final b = await budget(tester, 1000);
      await settle(tester);
      expect(card(), findsOneWidget);
      final p = inCard(tester, '62%');
      expect(p.style!.color, colors.hpHealthy);
      // Home's card renders this same value; check it without leaving.
      final home = container.read(homeHealthProvider).requireValue;
      expect(l10n.budgetOverallPercent(home.percent!), p.data);
      expect(
        l10n.budgetBandLabel(home.band!.name),
        inCard(tester, 'Healthy').data,
      );

      await tester.runAsync(
        () => container.read(budgetRepositoryProvider).end(b.id),
      );
      await settle(tester);
      expect(find.byType(InsightsScreen), findsOneWidget);
      expect(card(), findsNothing);
      expect(find.byKey(InsightsScreen.debitsKey), findsOneWidget);
    });

    testWidgets('Week and Year leave the card unchanged', (tester) async {
      await tester.runAsync(boot);
      await budget(tester, 1000);
      await put(tester, Money(38000, 'INR'));
      await openInsights(tester);
      expect(inCard(tester, '62%').data, '62%');
      for (final k in [RangeKind.week, RangeKind.year]) {
        await tapKey(tester, InsightsScreen.switchKey(k));
        expect(selected(tester, k), isTrue);
        expect(inCard(tester, '62%').style!.color, colors.hpHealthy);
        expect(inCard(tester, 'Healthy').data, 'Healthy');
      }
    });

    testWidgets('a failed totals load still shows the card', (tester) async {
      await tester.runAsync(
        () => boot(
          extra: [
            insightsTotalsProvider.overrideWith(
              (ref, kind) => Stream.error(Exception('read failed')),
            ),
          ],
        ),
      );
      await budget(tester, 1000);
      await openInsights(tester);
      expect(card(), findsOneWidget);
      expect(find.byKey(InsightsScreen.errorKey), findsOneWidget);
      expect(inCard(tester, '100%').style!.color, colors.hpHealthy);
    });

    testWidgets('an empty range shows the card above the empty state', (
      tester,
    ) async {
      await tester.runAsync(boot);
      await budget(tester, 1000);
      await openInsights(tester);
      expect(card(), findsOneWidget);
      expect(inCard(tester, '100%').style!.color, colors.hpHealthy);
      expect(find.byKey(InsightsScreen.emptyKey), findsOneWidget);
      expect(
        tester.getBottomLeft(card()).dy,
        lessThan(tester.getTopLeft(find.byKey(InsightsScreen.emptyKey)).dy),
      );
    });

    testWidgets('a homeHealthProvider error hides the card; the rest '
        'renders', (tester) async {
      await tester.runAsync(
        () => boot(
          extra: [
            homeHealthProvider.overrideWith(
              (ref) => AsyncError(Exception('read failed'), StackTrace.empty),
            ),
          ],
        ),
      );
      await put(tester, Money(50000, 'INR'));
      await openInsights(tester);
      expect(card(), findsNothing);
      expect(
        find.byKey(InsightsScreen.switchKey(RangeKind.period)),
        findsOneWidget,
      );
      expect(find.byKey(InsightsScreen.debitsKey), findsOneWidget);
      expect(find.byKey(InsightsScreen.errorKey), findsNothing);
    });

    testWidgets('passes tap-target guidelines at a text scale of 2.0 on a '
        '360dp phone with no overflow', (tester) async {
      final handle = tester.ensureSemantics();
      tester.view.devicePixelRatio = 3;
      tester.view.physicalSize = const Size(360 * 3, 740 * 3);
      addTearDown(tester.view.reset);
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.runAsync(boot);
      await budget(tester, 1000);
      await put(tester, Money(38000, 'INR'));
      await openInsights(tester);
      expect(tester.takeException(), isNull);
      expect(card(), findsOneWidget);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      handle.dispose();
    });
  });
}
