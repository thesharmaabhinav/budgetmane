import 'package:budgetmane/data/db/app_database.dart';
import 'package:budgetmane/domain/ledger/model/ledger_query.dart';
import 'package:budgetmane/domain/ledger/model/transaction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_direction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_origin.dart';
import 'package:budgetmane/domain/ledger/model/transaction_status.dart';
import 'package:budgetmane/domain/money/model/money.dart';
import 'package:budgetmane/domain/time/model/time_range.dart';
import 'package:budgetmane/l10n/app_localizations.dart';
import 'package:budgetmane/main.dart';
import 'package:budgetmane/state/categories/categories_provider.dart';
import 'package:budgetmane/state/clock_provider.dart';
import 'package:budgetmane/state/database_provider.dart';
import 'package:budgetmane/state/ledger/ledger_provider.dart';
import 'package:budgetmane/state/transactions/transactions_provider.dart';
import 'package:budgetmane/ui/screens/all_transactions/all_transactions_screen.dart';
import 'package:budgetmane/ui/screens/home/home_screen.dart';
import 'package:budgetmane/ui/screens/home/recent_slot.dart';
import 'package:budgetmane/ui/screens/transaction_sheet/transaction_sheet.dart';
import 'package:budgetmane/ui/shell/registrations.dart';
import 'package:budgetmane/ui/theme/app_theme.dart';
import 'package:budgetmane/ui/widgets/headers/back_header.dart';
import 'package:budgetmane/ui/widgets/swipe_reveal.dart';
import 'package:budgetmane/ui/widgets/transaction_row.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../data/repositories/transaction_repository_test.dart'
    show failTransactionDeletes;
import '../../support/fixed_clock.dart';
import '../../support/onboarded.dart';
import '../../support/still_clock_tick.dart';
import '../../support/test_database.dart';
import '../shell/shell_harness.dart' show english;

void main() {
  // 2026-10-18 14:35 IST.
  final now = localMs(ist, 2026, 10, 18, 14, 35);
  late AppLocalizations l10n;
  late AppDatabase db;
  late ProviderContainer container;
  late Map<String, String> ids;
  late Map<String, String> names;

  setUpAll(() async {
    l10n = await english();
    WidgetController.hitTestWarningShouldBeFatal = true;
  });
  tearDownAll(() => WidgetController.hitTestWarningShouldBeFatal = false);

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
    final categories = await db.select(db.categories).get();
    ids = {for (final c in categories) c.slug: c.id};
    names = {for (final c in categories) c.slug: c.name};
  });

  tearDown(() async {
    container.dispose();
    await db.close();
  });

  /// A tall phone, so every row fits above the nav pill.
  void useTallView(WidgetTester tester) {
    tester.view.devicePixelRatio = 2;
    tester.view.physicalSize = const Size(400 * 2, 1400 * 2);
    addTearDown(tester.view.reset);
  }

  /// Stores a row dated October [day] at 09:00 local.
  Future<void> put(
    WidgetTester tester,
    String id,
    String merchant, {
    int day = 18,
    String slug = 'food',
    TransactionStatus status = TransactionStatus.manual,
    TransactionDirection direction = TransactionDirection.debit,
    Money? amount,
  }) async {
    await tester.runAsync(
      () => container
          .read(transactionRepositoryProvider)
          .restore(
            Transaction(
              id: id,
              direction: direction,
              amount: amount ?? Money(45000, 'INR'),
              merchant: merchant,
              categoryId: ids[slug]!,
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

  Future<void> pumpHome(WidgetTester tester) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: BudgetManeApp(registrations: buildRegistrations()),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> openAll(WidgetTester tester) async {
    await pumpHome(tester);
    // The XP header can push the link below the default test surface's
    // fold.
    await tester.ensureVisible(find.byKey(RecentSlot.seeAllKey));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(RecentSlot.seeAllKey));
    await tester.pumpAndSettle();
  }

  /// Pumps the screen on its own, as a later entry point would push it.
  Future<void> pumpScreen(
    WidgetTester tester, {
    String? categoryId,
    ProviderContainer? scope,
    Widget? screen,
  }) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: scope ?? container,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          theme: AppTheme.light,
          home: screen ?? AllTransactionsScreen(categoryId: categoryId),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  List<String> shownIds(WidgetTester tester) => [
    for (final t in tester.widgetList<TransactionTile>(
      find.byType(TransactionTile),
    ))
      t.transaction.id,
  ];

  Future<void> search(WidgetTester tester, String text) async {
    await tester.enterText(find.byKey(AllTransactionsScreen.searchKey), text);
    await tester.pump();
  }

  Future<void> pickFilter(WidgetTester tester, LedgerStatusFilter f) async {
    await tester.tap(find.byKey(AllTransactionsScreen.filterKey(f)));
    await tester.pumpAndSettle();
  }

  group('See all', () {
    testWidgets('is hidden while the ledger is empty', (tester) async {
      await pumpHome(tester);
      expect(find.byKey(RecentSlot.emptyKey), findsOneWidget);
      expect(find.byKey(RecentSlot.seeAllKey), findsNothing);
      expect(find.text(l10n.ledgerSeeAll), findsNothing);
    });

    testWidgets('opens every row newest first; Back returns to Home', (
      tester,
    ) async {
      useTallView(tester);
      for (var day = 10; day <= 16; day++) {
        await put(tester, 'd$day', 'm$day', day: day);
      }
      await pumpHome(tester);
      expect(find.byType(TransactionTile), findsNWidgets(5));
      expect(find.text(l10n.ledgerSeeAll), findsOneWidget);
      expect(
        tester.getSize(find.byKey(RecentSlot.seeAllKey)).height,
        greaterThanOrEqualTo(48),
      );

      await tester.tap(find.byKey(RecentSlot.seeAllKey));
      await tester.pumpAndSettle();
      expect(find.byType(AllTransactionsScreen), findsOneWidget);
      expect(find.text(l10n.ledgerAllTitle), findsOneWidget);
      expect(shownIds(tester), [
        'd16',
        'd15',
        'd14',
        'd13',
        'd12',
        'd11',
        'd10',
      ]);
      // No add FAB on this screen.
      expect(find.byKey(HomeScreen.fabKey).hitTestable(), findsNothing);

      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.byType(AllTransactionsScreen), findsNothing);
      expect(find.byType(RecentSlot), findsOneWidget);
    });
  });

  group('the screen', () {
    testWidgets('search narrows on each keystroke, trimmed and folded', (
      tester,
    ) async {
      await put(tester, 'swiggy', 'Swiggy', day: 15);
      await put(tester, 'cafe', 'Straße Café', day: 16);
      await put(tester, 'uber', 'Uber', day: 17);
      await openAll(tester);
      expect(shownIds(tester), ['uber', 'cafe', 'swiggy']);

      await search(tester, 's');
      expect(shownIds(tester), ['cafe', 'swiggy']);
      await search(tester, 'sw');
      expect(shownIds(tester), ['swiggy']);
      await search(tester, '  SWIG ');
      expect(shownIds(tester), ['swiggy']);
      await search(tester, 'strasse');
      expect(shownIds(tester), ['cafe']);
      await search(tester, '   ');
      expect(shownIds(tester), ['uber', 'cafe', 'swiggy']);
    });

    testWidgets('the status chips filter, one selected at a time', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await put(
        tester,
        'auto',
        'Auto',
        day: 14,
        status: TransactionStatus.auto,
      );
      await put(tester, 'manual', 'Manual', day: 15);
      await put(
        tester,
        'review',
        'Review',
        day: 16,
        status: TransactionStatus.review,
      );
      await put(
        tester,
        'ignored',
        'Ignored',
        day: 17,
        status: TransactionStatus.ignored,
      );
      await openAll(tester);
      expect(shownIds(tester), ['ignored', 'review', 'manual', 'auto']);

      bool selected(LedgerStatusFilter f) => tester
          .getSemantics(find.byKey(AllTransactionsScreen.filterKey(f)))
          .flagsCollection
          .isSelected
          .toBoolOrNull()!;
      expect(selected(LedgerStatusFilter.all), isTrue);
      expect(selected(LedgerStatusFilter.counted), isFalse);

      await pickFilter(tester, LedgerStatusFilter.counted);
      expect(shownIds(tester), ['manual', 'auto']);
      expect(selected(LedgerStatusFilter.counted), isTrue);
      expect(selected(LedgerStatusFilter.all), isFalse);
      final bold = tester
          .widget<Text>(find.text(l10n.ledgerFilterCounted))
          .style!
          .fontWeight;
      expect(bold, FontWeight.w700);

      await pickFilter(tester, LedgerStatusFilter.review);
      expect(shownIds(tester), ['review']);
      await pickFilter(tester, LedgerStatusFilter.ignored);
      expect(shownIds(tester), ['ignored']);
      handle.dispose();
    });

    testWidgets('filter and search with no match show ledgerAllEmpty', (
      tester,
    ) async {
      await put(tester, 'swiggy', 'Swiggy', day: 16);
      await put(tester, 'uber', 'Uber', status: TransactionStatus.review);
      await openAll(tester);
      await pickFilter(tester, LedgerStatusFilter.counted);
      await search(tester, 'uber');
      expect(find.byType(TransactionTile), findsNothing);
      expect(find.byKey(AllTransactionsScreen.emptyKey), findsOneWidget);
      expect(find.text('Nothing matches.'), findsOneWidget);
    });

    testWidgets('a category id limits the rows and names the header', (
      tester,
    ) async {
      await put(tester, 'swiggy', 'Swiggy', day: 15);
      await put(tester, 'zomato', 'Zomato', day: 16);
      await put(tester, 'uber', 'Uber', slug: 'travel', day: 17);
      await put(
        tester,
        'review',
        'Swiggy review',
        status: TransactionStatus.review,
      );
      await pumpScreen(tester, categoryId: ids['food']);
      expect(
        find.descendant(
          of: find.byType(BackHeader),
          matching: find.text(names['food']!),
        ),
        findsOneWidget,
      );
      expect(find.text(l10n.ledgerAllTitle), findsNothing);
      expect(shownIds(tester), ['review', 'zomato', 'swiggy']);

      await pickFilter(tester, LedgerStatusFilter.counted);
      await search(tester, 'swig');
      expect(shownIds(tester), ['swiggy']);
    });

    bool chipSelected(WidgetTester tester, LedgerStatusFilter f) =>
        tester
            .getSemantics(find.byKey(AllTransactionsScreen.filterKey(f)))
            .flagsCollection
            .isSelected
            .toBoolOrNull() ??
        false;

    testWidgets('a range limits the rows half-open, its label shows under '
        'the header and initialStatus preselects a chip', (tester) async {
      final handle = tester.ensureSemantics();
      await put(tester, 'before', 'Before', day: 14);
      await put(tester, 'start', 'Start', day: 15);
      await put(tester, 'inside', 'Inside', day: 17);
      await put(tester, 'end', 'End', day: 18);
      await put(
        tester,
        'review',
        'Review',
        day: 16,
        status: TransactionStatus.review,
      );
      await pumpScreen(
        tester,
        screen: AllTransactionsScreen(
          categoryId: ids['food'],
          // Oct 15 00:00 to Oct 18 00:00 local: the 18th is outside.
          range: TimeRange(
            localMs(ist, 2026, 10, 15),
            localMs(ist, 2026, 10, 18),
          ),
          rangeLabel: 'Oct 15 – Oct 17',
          initialStatus: LedgerStatusFilter.counted,
        ),
      );
      expect(
        tester
            .widget<Text>(find.byKey(AllTransactionsScreen.rangeLabelKey))
            .data,
        'Oct 15 – Oct 17',
      );
      expect(
        tester.getTopLeft(find.byKey(AllTransactionsScreen.rangeLabelKey)).dy,
        greaterThan(tester.getTopLeft(find.byType(BackHeader)).dy),
      );
      expect(chipSelected(tester, LedgerStatusFilter.counted), isTrue);
      expect(chipSelected(tester, LedgerStatusFilter.all), isFalse);
      expect(shownIds(tester), ['inside', 'start']);

      // The chip still changes; the range still holds.
      await pickFilter(tester, LedgerStatusFilter.all);
      expect(shownIds(tester), ['inside', 'review', 'start']);
      handle.dispose();
    });

    testWidgets('direction and currency limit the rows on amount.currency, '
        'with range, category and initialStatus', (tester) async {
      final handle = tester.ensureSemantics();
      await put(tester, 'debit', 'Debit', day: 16);
      await put(
        tester,
        'refund',
        'Refund',
        day: 16,
        direction: TransactionDirection.credit,
      );
      await put(tester, 'usd', 'Usd', day: 16, amount: Money(1000, 'USD'));
      await put(
        tester,
        'review',
        'Review',
        day: 16,
        status: TransactionStatus.review,
      );
      await put(tester, 'travel', 'Travel', day: 16, slug: 'travel');
      await put(tester, 'late', 'Late', day: 20);
      final range = TimeRange(
        localMs(ist, 2026, 10, 15),
        localMs(ist, 2026, 10, 18),
      );
      await pumpScreen(
        tester,
        screen: AllTransactionsScreen(
          categoryId: ids['food'],
          range: range,
          direction: TransactionDirection.debit,
          currency: 'INR',
          rangeLabel: 'Oct 15 – Oct 17 · Spent · INR',
          initialStatus: LedgerStatusFilter.counted,
        ),
      );
      expect(
        tester
            .widget<Text>(find.byKey(AllTransactionsScreen.rangeLabelKey))
            .data,
        'Oct 15 – Oct 17 · Spent · INR',
      );
      expect(chipSelected(tester, LedgerStatusFilter.counted), isTrue);
      expect(shownIds(tester), ['debit']);

      // All widens the status only: direction, currency, category and range
      // still hold.
      await pickFilter(tester, LedgerStatusFilter.all);
      expect(shownIds(tester), unorderedEquals(['debit', 'review']));
      handle.dispose();
    });

    testWidgets('a credit / USD scope lists only those rows', (tester) async {
      await put(tester, 'debit', 'Debit', day: 16);
      await put(
        tester,
        'refund',
        'Refund',
        day: 16,
        direction: TransactionDirection.credit,
      );
      await put(tester, 'usd', 'Usd', day: 16, amount: Money(1000, 'USD'));
      await pumpScreen(
        tester,
        screen: AllTransactionsScreen(
          categoryId: ids['food'],
          direction: TransactionDirection.credit,
          currency: 'INR',
        ),
      );
      expect(shownIds(tester), ['refund']);
      await pumpScreen(
        tester,
        screen: AllTransactionsScreen(
          key: const ValueKey('usd'),
          categoryId: ids['food'],
          direction: TransactionDirection.debit,
          currency: 'USD',
        ),
      );
      expect(shownIds(tester), ['usd']);
    });

    testWidgets('the default constructor shows no range label and selects '
        'All', (tester) async {
      final handle = tester.ensureSemantics();
      await put(tester, 'old', 'Old', day: 1);
      await pumpScreen(tester);
      expect(find.byKey(AllTransactionsScreen.rangeLabelKey), findsNothing);
      expect(chipSelected(tester, LedgerStatusFilter.all), isTrue);
      expect(shownIds(tester), ['old']);
      handle.dispose();
    });

    testWidgets('a stream error shows ledgerAllLoadFailed', (tester) async {
      final failing = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(db),
          stillClockTickOverride(),
          clockProvider.overrideWithValue(
            FixedClock(now, offsetAt: fixedZone(ist)),
          ),
          allTransactionsProvider.overrideWith(
            (ref) => Stream.error(Exception('read failed')),
          ),
        ],
      );
      addTearDown(failing.dispose);
      await pumpScreen(tester, scope: failing);
      expect(find.byKey(AllTransactionsScreen.errorKey), findsOneWidget);
      expect(find.text('Couldn’t load your transactions.'), findsOneWidget);
      expect(find.byType(TransactionTile), findsNothing);
    });

    testWidgets('tapping a row opens the edit sheet', (tester) async {
      await put(tester, 'swiggy', 'Swiggy');
      await openAll(tester);
      await tester.tap(find.byKey(AllTransactionsScreen.rowKey('swiggy')));
      await tester.pumpAndSettle();
      expect(find.byType(TransactionSheet), findsOneWidget);
      expect(find.text(l10n.ledgerEditTitle), findsOneWidget);
    });

    testWidgets('a swiped Delete removes the row at once, with Undo', (
      tester,
    ) async {
      await put(tester, 'a', 'Swiggy', day: 16);
      await put(tester, 'b', 'Uber', day: 17);
      await openAll(tester);
      await tester.drag(
        find.byKey(AllTransactionsScreen.rowKey('a')),
        const Offset(-200, 0),
      );
      await tester.pumpAndSettle();
      expect(shownIds(tester), ['b', 'a']);
      await tester.tap(find.byKey(AllTransactionsScreen.deleteKey('a')));
      await tester.pumpAndSettle();
      expect(shownIds(tester), ['b']);
      expect(find.text(l10n.ledgerDeleted), findsOneWidget);

      await tester.tap(find.text(l10n.ledgerUndo));
      await tester.pumpAndSettle();
      expect(shownIds(tester), ['b', 'a']);
    });

    testWidgets('Delete in the edit sheet removes the row, with Undo', (
      tester,
    ) async {
      useTallView(tester);
      await put(tester, 'a', 'Swiggy', day: 16);
      await put(tester, 'b', 'Uber', day: 17);
      await openAll(tester);
      await tester.tap(find.byKey(AllTransactionsScreen.rowKey('a')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(TransactionSheet.deleteKey));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(TransactionSheet.deleteKey));
      await tester.pumpAndSettle();
      expect(find.byType(TransactionSheet), findsNothing);
      expect(shownIds(tester), ['b']);
      expect(find.text(l10n.ledgerDeleted), findsOneWidget);

      await tester.tap(find.text(l10n.ledgerUndo));
      await tester.pumpAndSettle();
      expect(shownIds(tester), ['b', 'a']);
    });

    testWidgets('a failed swipe delete keeps the row and says so', (
      tester,
    ) async {
      await put(tester, 'a', 'Swiggy');
      await openAll(tester);
      await tester.runAsync(() => failTransactionDeletes(db));
      await tester.drag(
        find.byKey(AllTransactionsScreen.rowKey('a')),
        const Offset(-200, 0),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(AllTransactionsScreen.deleteKey('a')));
      await tester.pumpAndSettle();
      expect(find.text(l10n.ledgerDeleteFailed), findsOneWidget);
      expect(shownIds(tester), ['a']);
      final rows = await tester.runAsync(
        () => db.select(db.transactions).get(),
      );
      expect(rows, hasLength(1));
    });

    testWidgets('a second Delete while the first is pending is ignored', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await put(tester, 'a', 'Swiggy');
      await openAll(tester);
      await tester.drag(
        find.byKey(AllTransactionsScreen.rowKey('a')),
        const Offset(-200, 0),
      );
      await tester.pumpAndSettle();
      final node = tester.getSemantics(
        find.byKey(AllTransactionsScreen.rowKey('a')),
      );
      final delete = CustomSemanticsAction.getIdentifier(
        CustomSemanticsAction(label: l10n.ledgerDelete),
      );
      // Both fire before the first delete completes.
      node.owner!.performAction(node.id, SemanticsAction.customAction, delete);
      node.owner!.performAction(node.id, SemanticsAction.customAction, delete);
      await tester.pumpAndSettle();
      final rows = await tester.runAsync(
        () => db.select(db.transactions).get(),
      );
      expect(rows, isEmpty);
      expect(find.text(l10n.ledgerDeleted), findsOneWidget);
      expect(find.text(l10n.ledgerDeleteFailed), findsNothing);
      // No second snackbar is queued behind the first.
      await tester.tap(find.text(l10n.ledgerUndo));
      await tester.pumpAndSettle();
      expect(find.text(l10n.ledgerDeleted), findsNothing);
      expect(find.text(l10n.ledgerDeleteFailed), findsNothing);
      handle.dispose();
    });

    testWidgets('imported rows get no swipe', (tester) async {
      await put(tester, 'sms', 'Swiggy', status: TransactionStatus.auto);
      await openAll(tester);
      expect(find.byType(TransactionTile), findsOneWidget);
      expect(find.byType(SwipeReveal), findsNothing);
    });

    testWidgets('passes tap-target guidelines at a text scale of 2.0 with no '
        'overflow', (tester) async {
      final handle = tester.ensureSemantics();
      tester.view.devicePixelRatio = 3;
      tester.view.physicalSize = const Size(360 * 3, 740 * 3);
      addTearDown(tester.view.reset);
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await put(tester, 'a', 'A very long merchant name indeed', day: 16);
      await put(tester, 'b', 'Swiggy');
      await openAll(tester);
      expect(tester.takeException(), isNull);
      for (final f in LedgerStatusFilter.values) {
        expect(
          tester.getSize(find.byKey(AllTransactionsScreen.filterKey(f))).height,
          greaterThanOrEqualTo(48),
        );
      }
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      handle.dispose();
    });
  });
}
