import 'package:budgetmane/data/db/app_database.dart';
import 'package:budgetmane/domain/ledger/model/transaction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_direction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_origin.dart';
import 'package:budgetmane/domain/ledger/model/transaction_status.dart';
import 'package:budgetmane/domain/money/model/money.dart';
import 'package:budgetmane/l10n/app_localizations.dart';
import 'package:budgetmane/main.dart';
import 'package:budgetmane/state/categories/categories_provider.dart';
import 'package:budgetmane/state/clock_provider.dart';
import 'package:budgetmane/state/database_provider.dart';
import 'package:budgetmane/state/ledger/ledger_provider.dart';
import 'package:budgetmane/state/settings/settings_provider.dart';
import 'package:budgetmane/state/transactions/transactions_provider.dart';
import 'package:budgetmane/ui/screens/home/home_screen.dart';
import 'package:budgetmane/ui/screens/home/recent_slot.dart';
import 'package:budgetmane/ui/screens/home/totals_slot.dart';
import 'package:budgetmane/ui/screens/transaction_sheet/transaction_sheet.dart';
import 'package:budgetmane/ui/shell/registrations.dart';
import 'package:budgetmane/ui/theme/app_colors.dart';
import 'package:budgetmane/ui/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fixed_clock.dart';
import '../../support/onboarded.dart';
import '../../support/still_clock_tick.dart';
import '../../support/test_database.dart';
import '../shell/shell_harness.dart' show english;

void main() {
  // 2026-10-18 14:35 IST.
  final now = localMs(ist, 2026, 10, 18, 14, 35);
  final colors = AppTheme.light.extension<AppColors>()!;
  late AppLocalizations l10n;
  late AppDatabase db;
  late ProviderContainer container;
  late Map<String, String> ids;

  setUpAll(() async => l10n = await english());

  setUp(() async {
    db = openTestDatabase();
    container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        stillClockTickOverride(),
        clockProvider.overrideWithValue(
          FixedClock(now, offsetAt: fixedZone(ist)),
        ),
      ],
    );
    await container.read(categoryRepositoryProvider).seedIfEmpty();
    await markOnboarded(container);
    ids = {for (final c in await db.select(db.categories).get()) c.slug: c.id};
  });

  tearDown(() async {
    container.dispose();
    await db.close();
  });

  var n = 0;
  Future<void> put(
    WidgetTester tester,
    Money amount, {
    TransactionDirection direction = TransactionDirection.debit,
    TransactionStatus status = TransactionStatus.manual,
    int day = 18,
  }) async {
    final id = 'tx${n++}';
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
              occurredAt: localMs(ist, 2026, 10, day, 9),
              createdAt: now,
              origin: status == TransactionStatus.manual
                  ? TransactionOrigin.manual
                  : TransactionOrigin.sms,
              status: status,
              sourceHash: status == TransactionStatus.manual ? null : id,
            ),
          ),
    );
  }

  Future<void> pumpHome(WidgetTester tester, {ProviderContainer? scope}) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: scope ?? container,
        child: BudgetManeApp(registrations: buildRegistrations()),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder inColumn(Key column, String text) =>
      find.descendant(of: find.byKey(column), matching: find.text(text));

  testWidgets('counted INR and USD rows show per currency under Spent and '
      'Received, above RECENT', (tester) async {
    final handle = tester.ensureSemantics();
    await put(tester, Money(45000, 'INR'));
    await put(tester, Money(30000, 'INR'), day: 2);
    await put(tester, Money(1299, 'USD'));
    await put(
      tester,
      Money(200000, 'INR'),
      direction: TransactionDirection.credit,
    );
    await put(tester, Money(999, 'INR'), status: TransactionStatus.review);
    await pumpHome(tester);

    final header = find.text(l10n.ledgerThisPeriod.toUpperCase());
    expect(header, findsOneWidget);
    expect(tester.getSemantics(header), isSemantics(isHeader: true));
    expect(inColumn(TotalsSlot.debitsKey, l10n.ledgerSpent), findsOneWidget);
    expect(inColumn(TotalsSlot.debitsKey, '−₹750'), findsOneWidget);
    expect(inColumn(TotalsSlot.debitsKey, '−\$12.99'), findsOneWidget);
    expect(
      inColumn(TotalsSlot.creditsKey, l10n.ledgerReceived),
      findsOneWidget,
    );
    expect(inColumn(TotalsSlot.creditsKey, '+₹2,000'), findsOneWidget);

    // ₹750 sits above $12.99, each on its own line.
    expect(
      tester.getTopLeft(inColumn(TotalsSlot.debitsKey, '−₹750')).dy,
      lessThan(
        tester.getTopLeft(inColumn(TotalsSlot.debitsKey, '−\$12.99')).dy,
      ),
    );
    // Spent and Received sit side by side.
    expect(
      tester.getTopLeft(find.byKey(TotalsSlot.debitsKey)).dy,
      tester.getTopLeft(find.byKey(TotalsSlot.creditsKey)).dy,
    );
    expect(
      tester.getTopLeft(find.byKey(TotalsSlot.debitsKey)).dx,
      lessThan(tester.getTopLeft(find.byKey(TotalsSlot.creditsKey)).dx),
    );

    TextStyle style(Key column, String text) =>
        tester.widget<Text>(inColumn(column, text)).style!;
    for (final s in [
      style(TotalsSlot.debitsKey, '−₹750'),
      style(TotalsSlot.debitsKey, '−\$12.99'),
    ]) {
      expect(s.color, colors.debit);
      expect(s.fontFeatures, contains(const FontFeature.tabularFigures()));
    }
    final credit = style(TotalsSlot.creditsKey, '+₹2,000');
    expect(credit.color, colors.credit);
    expect(credit.fontFeatures, contains(const FontFeature.tabularFigures()));

    expect(
      tester.getSemantics(find.byKey(TotalsSlot.debitsKey)),
      isSemantics(label: 'Spent this period: ₹750, \$12.99'),
    );
    expect(
      tester.getSemantics(find.byKey(TotalsSlot.creditsKey)),
      isSemantics(label: 'Received this period: ₹2,000'),
    );

    // Directly above the recent slot.
    expect(
      tester.getBottomLeft(find.byType(TotalsSlot)).dy,
      lessThanOrEqualTo(tester.getTopLeft(find.byType(RecentSlot)).dy),
    );
    handle.dispose();
  });

  testWidgets('a column with no amounts is left out', (tester) async {
    await put(tester, Money(45000, 'INR'));
    await pumpHome(tester);
    expect(find.byKey(TotalsSlot.debitsKey), findsOneWidget);
    expect(find.byKey(TotalsSlot.creditsKey), findsNothing);
    expect(find.text(l10n.ledgerReceived), findsNothing);
  });

  testWidgets('a credit-only period shows only Received', (tester) async {
    await put(
      tester,
      Money(200000, 'INR'),
      direction: TransactionDirection.credit,
    );
    await pumpHome(tester);
    expect(find.byKey(TotalsSlot.creditsKey), findsOneWidget);
    expect(inColumn(TotalsSlot.creditsKey, '+₹2,000'), findsOneWidget);
    expect(find.byKey(TotalsSlot.debitsKey), findsNothing);
    expect(find.text(l10n.ledgerSpent), findsNothing);
  });

  testWidgets('only review, ignored or out-of-period rows show '
      'ledgerTotalsEmpty', (tester) async {
    await put(tester, Money(100, 'INR'), status: TransactionStatus.review);
    await put(tester, Money(100, 'INR'), status: TransactionStatus.ignored);
    await put(tester, Money(100, 'INR'), day: -5);
    await pumpHome(tester);
    expect(find.byKey(TotalsSlot.emptyKey), findsOneWidget);
    expect(find.text('Nothing counted this period.'), findsOneWidget);
    expect(find.byKey(TotalsSlot.debitsKey), findsNothing);
    expect(find.byKey(TotalsSlot.creditsKey), findsNothing);
  });

  testWidgets('an empty ledger shows no totals', (tester) async {
    await pumpHome(tester);
    expect(find.text(l10n.ledgerThisPeriod.toUpperCase()), findsNothing);
    expect(find.byKey(TotalsSlot.emptyKey), findsNothing);
    expect(find.byKey(RecentSlot.emptyKey), findsOneWidget);
  });

  testWidgets('a stream error shows ledgerTotalsLoadFailed', (tester) async {
    final failing = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        stillClockTickOverride(),
        clockProvider.overrideWithValue(
          FixedClock(now, offsetAt: fixedZone(ist)),
        ),
        periodTotalsProvider.overrideWith(
          (ref) => Stream.error(Exception('read failed')),
        ),
      ],
    );
    addTearDown(failing.dispose);
    // The stored onboardingDone row, so the app opens on Home.
    await tester.runAsync(() => failing.read(settingsProvider.notifier).load());
    await pumpHome(tester, scope: failing);
    expect(find.byKey(TotalsSlot.errorKey), findsOneWidget);
    expect(
      find.text('Couldn’t work out this period’s totals.'),
      findsOneWidget,
    );
  });

  testWidgets('adding a row through the sheet updates the totals', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 2;
    tester.view.physicalSize = const Size(400 * 2, 1600 * 2);
    addTearDown(tester.view.reset);
    await put(tester, Money(45000, 'INR'));
    await pumpHome(tester);
    expect(inColumn(TotalsSlot.debitsKey, '−₹450'), findsOneWidget);

    Future<void> tapInSheet(Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    await tester.tap(find.byKey(HomeScreen.fabKey));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(TransactionSheet.amountFieldKey), '300');
    await tester.enterText(
      find.byKey(TransactionSheet.merchantFieldKey),
      'Zomato',
    );
    await tapInSheet(find.byKey(TransactionSheet.categoryKey(ids['food']!)));
    await tapInSheet(find.byKey(TransactionSheet.saveKey));

    expect(find.byType(TransactionSheet), findsNothing);
    expect(inColumn(TotalsSlot.debitsKey, '−₹750'), findsOneWidget);
  });

  testWidgets('a new period start day re-derives the totals', (tester) async {
    await put(tester, Money(10000, 'INR'), day: 10);
    await put(tester, Money(20000, 'INR'), day: 16);
    await pumpHome(tester);
    expect(inColumn(TotalsSlot.debitsKey, '−₹300'), findsOneWidget);

    await tester.runAsync(
      () => container.read(settingsProvider.notifier).setPeriodStartDay(15),
    );
    await tester.pumpAndSettle();
    expect(inColumn(TotalsSlot.debitsKey, '−₹200'), findsOneWidget);
  });

  testWidgets('passes tap-target guidelines at a text scale of 2.0 with no '
      'overflow', (tester) async {
    final handle = tester.ensureSemantics();
    tester.view.devicePixelRatio = 3;
    tester.view.physicalSize = const Size(360 * 3, 740 * 3);
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await put(tester, Money(123456789, 'INR'));
    await put(tester, Money(1299, 'USD'));
    await put(tester, Money(1234500, 'EUR'));
    await put(
      tester,
      Money(987654321, 'INR'),
      direction: TransactionDirection.credit,
    );
    await pumpHome(tester);
    expect(tester.takeException(), isNull);
    expect(find.byKey(TotalsSlot.debitsKey), findsOneWidget);
    expect(find.byKey(TotalsSlot.creditsKey), findsOneWidget);
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    handle.dispose();
  });
}
