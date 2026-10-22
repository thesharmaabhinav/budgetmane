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
import 'package:budgetmane/state/settings/settings_provider.dart';
import 'package:budgetmane/state/transactions/transactions_provider.dart';
import 'package:budgetmane/ui/screens/home/recent_slot.dart';
import 'package:budgetmane/ui/screens/transaction_sheet/transaction_sheet.dart';
import 'package:budgetmane/ui/shell/registrations.dart';
import 'package:budgetmane/ui/theme/app_colors.dart';
import 'package:budgetmane/ui/theme/app_theme.dart';
import 'package:budgetmane/ui/theme/category_palette.dart';
import 'package:budgetmane/ui/widgets/swipe_reveal.dart';
import 'package:budgetmane/ui/widgets/transaction_row.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../data/repositories/transaction_repository_test.dart'
    show failTransactionDeletes, failTransactionWrites;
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
    final categories = await db.select(db.categories).get();
    ids = {for (final c in categories) c.slug: c.id};
    names = {for (final c in categories) c.slug: c.name};
  });

  tearDown(() async {
    container.dispose();
    await db.close();
  });

  Future<void> add(
    WidgetTester tester, {
    String merchant = 'Swiggy',
    String amount = '450',
    String slug = 'food',
    TransactionDirection direction = TransactionDirection.debit,
    DateTime? date,
  }) async {
    await tester.runAsync(
      () => container
          .read(transactionsProvider.notifier)
          .add(
            direction: direction,
            amountText: amount,
            currency: 'INR',
            merchant: merchant,
            categoryId: ids[slug],
            date: date ?? DateTime(2026, 10, 18),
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

  /// [text] inside the recent slot (the totals slot shows amounts too).
  Finder inRecent(String text) =>
      find.descendant(of: find.byType(RecentSlot), matching: find.text(text));

  Color textColor(WidgetTester tester, String text) =>
      tester.widget<Text>(inRecent(text)).style!.color!;

  testWidgets('an empty ledger shows ledgerRecentEmpty under RECENT', (
    tester,
  ) async {
    await pumpHome(tester);
    expect(find.text(l10n.ledgerRecent.toUpperCase()), findsOneWidget);
    expect(find.byKey(RecentSlot.emptyKey), findsOneWidget);
    expect(find.text('Nothing logged yet. Add one.'), findsOneWidget);
    expect(find.byType(TransactionTile), findsNothing);
  });

  testWidgets('an empty ledger offers Add transaction, which opens the sheet', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pumpHome(tester);
    final add = find.byKey(RecentSlot.addKey);
    expect(add, findsOneWidget);
    expect(
      find.descendant(of: add, matching: find.text(l10n.ledgerAdd)),
      findsOneWidget,
    );
    expect(tester.getSize(add).height, greaterThanOrEqualTo(48));
    // Left-aligned with the message above it.
    expect(
      tester.getTopLeft(add).dx,
      tester.getTopLeft(find.byKey(RecentSlot.emptyKey)).dx,
    );
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

    await tester.tap(add);
    await tester.pumpAndSettle();
    expect(find.byType(TransactionSheet), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(TransactionSheet),
        matching: find.text(l10n.ledgerSheetTitle),
      ),
      findsOneWidget,
    );
    handle.dispose();
  });

  testWidgets('the Add transaction button goes once the ledger has rows', (
    tester,
  ) async {
    await add(tester);
    await pumpHome(tester);
    expect(find.byKey(RecentSlot.addKey), findsNothing);
  });

  testWidgets('a debit reads "spent ₹450 at Swiggy" and shows −₹450 in debit '
      'with tabular figures', (tester) async {
    final handle = tester.ensureSemantics();
    await add(tester);
    await pumpHome(tester);

    expect(find.byKey(RecentSlot.emptyKey), findsNothing);
    expect(find.bySemanticsLabel('spent ₹450 at Swiggy'), findsOneWidget);
    expect(inRecent('−₹450'), findsOneWidget);
    final style = tester.widget<Text>(inRecent('−₹450')).style!;
    expect(style.color, AppTheme.light.extension<AppColors>()!.debit);
    expect(style.fontFeatures, contains(const FontFeature.tabularFigures()));
    expect(find.text('Swiggy'), findsOneWidget);
    expect(
      find.text(l10n.ledgerRowMeta('Oct 18, 2026', names['food']!)),
      findsOneWidget,
    );
    handle.dispose();
  });

  testWidgets('a credit reads "received ₹2,000 from Acme" in credit', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await add(
      tester,
      merchant: 'Acme',
      amount: '2000',
      slug: 'transfers',
      direction: TransactionDirection.credit,
    );
    await pumpHome(tester);
    expect(find.bySemanticsLabel('received ₹2,000 from Acme'), findsOneWidget);
    expect(
      textColor(tester, '+₹2,000'),
      AppTheme.light.extension<AppColors>()!.credit,
    );
    handle.dispose();
  });

  testWidgets('fractional amounts show every minor digit', (tester) async {
    await add(tester, amount: '831.5');
    await pumpHome(tester);
    expect(inRecent('−₹831.50'), findsOneWidget);
  });

  testWidgets('shows the latest 5, newest first', (tester) async {
    for (var day = 10; day <= 16; day++) {
      await add(tester, merchant: 'm$day', date: DateTime(2026, 10, day));
    }
    await pumpHome(tester);
    final tiles = tester
        .widgetList<TransactionTile>(find.byType(TransactionTile))
        .toList();
    expect(
      [for (final t in tiles) t.transaction.merchant],
      ['m16', 'm15', 'm14', 'm13', 'm12'],
    );
    expect(
      find.text(l10n.ledgerRowMeta('Oct 16, 2026', names['food']!)),
      findsOneWidget,
    );
  });

  testWidgets('an archived category keeps its color on the row', (
    tester,
  ) async {
    await add(tester, slug: 'travel', merchant: 'Uber');
    await tester.runAsync(
      () => container
          .read(categoryRepositoryProvider)
          .archive(ids['travel']!, now),
    );
    await pumpHome(tester);

    final dot = tester.widget<DecoratedBox>(
      find.descendant(
        of: find.byType(TransactionTile),
        matching: find.byWidgetPredicate(
          (w) =>
              w is DecoratedBox &&
              w.decoration is BoxDecoration &&
              (w.decoration as BoxDecoration).shape == BoxShape.circle,
        ),
      ),
    );
    expect(
      (dot.decoration as BoxDecoration).color,
      CategoryPalette.seed['travel']!.light,
    );
    expect(
      find.text(l10n.ledgerRowMeta('Oct 18, 2026', names['travel']!)),
      findsOneWidget,
    );
  });

  testWidgets('a long amount at a text scale of 2.0 does not overflow', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 3;
    tester.view.physicalSize = const Size(360 * 3, 740 * 3);
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await add(tester, amount: '123456789.99', merchant: 'Long amount');
    await add(tester, merchant: 'Short');
    await pumpHome(tester);
    expect(tester.takeException(), isNull);
    expect(find.text('−₹123,456,789.99'), findsOneWidget);
  });

  group('edit and delete', () {
    setUpAll(() => WidgetController.hitTestWarningShouldBeFatal = true);
    tearDownAll(() => WidgetController.hitTestWarningShouldBeFatal = false);

    /// The id of the only row with [merchant].
    Future<String> idOf(WidgetTester tester, String merchant) async {
      final rows = await tester.runAsync(
        () => db.select(db.transactions).get(),
      );
      return rows!.singleWhere((r) => r.merchant == merchant).id;
    }

    Future<List<TransactionRow>> rows(WidgetTester tester) async =>
        (await tester.runAsync(() => db.select(db.transactions).get()))!;

    Future<void> swipe(WidgetTester tester, String id, double dx) async {
      await tester.drag(find.byKey(RecentSlot.rowKey(id)), Offset(dx, 0));
      await tester.pumpAndSettle();
    }

    Future<void> swipeDelete(WidgetTester tester, String id) async {
      await swipe(tester, id, -200);
      await tester.tap(find.byKey(RecentSlot.deleteKey(id)));
      await tester.pumpAndSettle();
    }

    testWidgets('tapping a row opens the edit sheet', (tester) async {
      await add(tester);
      await pumpHome(tester);
      await tester.tap(find.byType(TransactionTile));
      await tester.pumpAndSettle();
      expect(find.byType(TransactionSheet), findsOneWidget);
      expect(find.text(l10n.ledgerEditTitle), findsOneWidget);
    });

    testWidgets('a swipe released past half reveals Delete and deletes '
        'nothing', (tester) async {
      await add(tester);
      await pumpHome(tester);
      final id = await idOf(tester, 'Swiggy');
      await swipe(tester, id, -200);
      expect(find.byKey(RecentSlot.deleteKey(id)), findsOneWidget);
      expect(find.text(l10n.ledgerDelete), findsOneWidget);
      expect(
        tester.getSize(find.byKey(RecentSlot.deleteKey(id))).height,
        greaterThanOrEqualTo(48),
      );
      expect(await rows(tester), hasLength(1));
    });

    testWidgets('a short swipe snaps back closed', (tester) async {
      await add(tester);
      await pumpHome(tester);
      final id = await idOf(tester, 'Swiggy');
      await swipe(tester, id, -20);
      expect(find.byKey(RecentSlot.deleteKey(id)), findsNothing);
    });

    testWidgets('tapping an open row closes it without opening the sheet', (
      tester,
    ) async {
      await add(tester);
      await pumpHome(tester);
      final id = await idOf(tester, 'Swiggy');
      await swipe(tester, id, -200);
      await tester.tapAt(
        tester.getTopLeft(find.byKey(RecentSlot.swipeKey(id))) +
            const Offset(30, 20),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(RecentSlot.deleteKey(id)), findsNothing);
      expect(find.byType(TransactionSheet), findsNothing);
    });

    testWidgets('Delete removes the row and shows "Deleted." with Undo for '
        '8s', (tester) async {
      await add(tester);
      await pumpHome(tester);
      final id = await idOf(tester, 'Swiggy');
      await swipeDelete(tester, id);
      expect(find.byKey(RecentSlot.rowKey(id)), findsNothing);
      expect(await rows(tester), isEmpty);
      expect(find.text('Deleted.'), findsOneWidget);
      expect(find.text('Undo'), findsOneWidget);

      await tester.pump(const Duration(seconds: 7));
      expect(find.text('Deleted.'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(find.text('Deleted.'), findsNothing);
    });

    testWidgets('Undo restores the identical row', (tester) async {
      await add(tester);
      await pumpHome(tester);
      final before = (await rows(tester)).single;
      await swipeDelete(tester, before.id);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect((await rows(tester)).single, before);
      expect(find.byKey(RecentSlot.rowKey(before.id)), findsOneWidget);
    });

    testWidgets('with TalkBack on, the snackbar stays past 10s', (
      tester,
    ) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(accessibleNavigation: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await add(tester);
      await pumpHome(tester);
      await swipeDelete(tester, await idOf(tester, 'Swiggy'));
      await tester.pump(const Duration(seconds: 10));
      await tester.pumpAndSettle();
      expect(find.text('Deleted.'), findsOneWidget);
    });

    testWidgets('two deletes queue two snackbars, each restoring its own '
        'row', (tester) async {
      // A tall surface keeps the second row's Delete clear of the first
      // snackbar now that the XP header sits above the recent rows.
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(800, 1200);
      addTearDown(tester.view.reset);
      await add(tester, merchant: 'A');
      await add(tester, merchant: 'B');
      await pumpHome(tester);
      final a = await idOf(tester, 'A');
      final b = await idOf(tester, 'B');
      await swipeDelete(tester, a);
      await swipeDelete(tester, b);
      expect(await rows(tester), isEmpty);

      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect([for (final r in await rows(tester)) r.id], [a]);

      expect(find.text('Deleted.'), findsOneWidget);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect([
        for (final r in await rows(tester)) r.id,
      ], unorderedEquals([a, b]));
    });

    testWidgets('a failed swipe delete keeps the row and says so', (
      tester,
    ) async {
      await add(tester);
      await pumpHome(tester);
      final id = await idOf(tester, 'Swiggy');
      await tester.runAsync(() => failTransactionDeletes(db));
      await swipeDelete(tester, id);
      expect(find.text(l10n.ledgerDeleteFailed), findsOneWidget);
      expect(find.byKey(RecentSlot.rowKey(id)), findsOneWidget);
      expect(await rows(tester), hasLength(1));
    });

    testWidgets('a failed Undo leaves the row gone and says so', (
      tester,
    ) async {
      await add(tester);
      await pumpHome(tester);
      await swipeDelete(tester, await idOf(tester, 'Swiggy'));
      await tester.runAsync(() => failTransactionWrites(db));
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(find.text(l10n.ledgerUndoFailed), findsOneWidget);
      expect(await rows(tester), isEmpty);
    });

    testWidgets('an imported row has no swipe and no Delete action, and its '
        'sheet offers Delete (the tombstone)', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.runAsync(
        () => container
            .read(transactionRepositoryProvider)
            .restore(
              Transaction(
                id: 'sms-1',
                direction: TransactionDirection.debit,
                amount: Money(45000, 'INR'),
                merchant: 'Swiggy',
                categoryId: ids['food']!,
                occurredAt: now,
                createdAt: now,
                origin: TransactionOrigin.sms,
                status: TransactionStatus.auto,
                sourceHash: 'hash',
              ),
            ),
      );
      await pumpHome(tester);
      expect(find.byType(TransactionTile), findsOneWidget);
      expect(find.byType(SwipeReveal), findsNothing);
      final node = tester.getSemantics(find.byKey(RecentSlot.rowKey('sms-1')));
      expect(node.getSemanticsData().customSemanticsActionIds, isEmpty);

      await tester.tap(find.byType(TransactionTile));
      await tester.pumpAndSettle();
      expect(find.byType(TransactionSheet), findsOneWidget);
      expect(find.byKey(TransactionSheet.deleteKey), findsOneWidget);
      handle.dispose();
    });

    testWidgets('a second Delete while the first is pending is ignored', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await add(tester);
      await pumpHome(tester);
      final id = await idOf(tester, 'Swiggy');
      await swipe(tester, id, -200);
      final node = tester.getSemantics(find.byKey(RecentSlot.rowKey(id)));
      final delete = CustomSemanticsAction.getIdentifier(
        CustomSemanticsAction(label: l10n.ledgerDelete),
      );
      // Both fire before the first delete completes.
      node.owner!.performAction(node.id, SemanticsAction.customAction, delete);
      node.owner!.performAction(node.id, SemanticsAction.customAction, delete);
      await tester.pumpAndSettle();
      expect(await rows(tester), isEmpty);
      expect(find.text('Deleted.'), findsOneWidget);
      expect(find.text(l10n.ledgerDeleteFailed), findsNothing);
      // No second snackbar is queued behind the first.
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(find.text('Deleted.'), findsNothing);
      expect(find.text(l10n.ledgerDeleteFailed), findsNothing);
      handle.dispose();
    });

    testWidgets('the row offers a "Delete" custom semantics action', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await add(tester);
      await pumpHome(tester);
      final id = await idOf(tester, 'Swiggy');
      final node = tester.getSemantics(find.byKey(RecentSlot.rowKey(id)));
      final delete = CustomSemanticsAction.getIdentifier(
        CustomSemanticsAction(label: l10n.ledgerDelete),
      );
      expect(node.getSemanticsData().customSemanticsActionIds, [delete]);
      node.owner!.performAction(node.id, SemanticsAction.customAction, delete);
      await tester.pumpAndSettle();
      expect(await rows(tester), isEmpty);
      expect(find.text('Deleted.'), findsOneWidget);
      handle.dispose();
    });
  });

  group('swipe hint', () {
    Future<bool> storedHintSeen(WidgetTester tester) async {
      final fresh = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(db),
          stillClockTickOverride(),
        ],
      );
      addTearDown(fresh.dispose);
      await tester.runAsync(() => fresh.read(settingsProvider.notifier).load());
      return fresh.read(settingsProvider).swipeHintSeen;
    }

    testWidgets('an empty ledger shows no hint and leaves it unseen', (
      tester,
    ) async {
      await pumpHome(tester);
      expect(find.byKey(RecentSlot.hintKey), findsNothing);
      expect(await storedHintSeen(tester), isFalse);
    });

    testWidgets('shows once, slides the first row, and stays seen after a '
        'reload', (tester) async {
      await add(tester);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: BudgetManeApp(registrations: buildRegistrations()),
        ),
      );
      await tester.pump();
      final row = find.byType(TransactionTile);
      final restX = tester.getTopLeft(row).dx;
      await tester.pump(); // The hint's animation starts on this frame.
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.getTopLeft(row).dx, lessThan(restX));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(row).dx, restX);

      expect(find.text('Swipe a row left to delete it.'), findsOneWidget);
      expect(container.read(settingsProvider).swipeHintSeen, isTrue);
      expect(await storedHintSeen(tester), isTrue);
      // Still shown for this mount.
      await tester.pump();
      expect(find.byKey(RecentSlot.hintKey), findsOneWidget);

      // A new app over the same database, with settings reloaded.
      await tester.pumpWidget(const SizedBox());
      final reloaded = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(db),
          stillClockTickOverride(),
          clockProvider.overrideWithValue(
            FixedClock(now, offsetAt: fixedZone(ist)),
          ),
        ],
      );
      addTearDown(reloaded.dispose);
      await tester.runAsync(
        () => reloaded.read(settingsProvider.notifier).load(),
      );
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: reloaded,
          child: BudgetManeApp(registrations: buildRegistrations()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(TransactionTile), findsOneWidget);
      expect(find.byKey(RecentSlot.hintKey), findsNothing);
    });

    testWidgets('with animations disabled the hint shows but the row never '
        'slides', (tester) async {
      await add(tester);
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: UncontrolledProviderScope(
            container: container,
            child: BudgetManeApp(registrations: buildRegistrations()),
          ),
        ),
      );
      await tester.pump();
      final row = find.byType(TransactionTile);
      final restX = tester.getTopLeft(row).dx;
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        expect(tester.getTopLeft(row).dx, restX);
      }
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(row).dx, restX);
      expect(find.byKey(RecentSlot.hintKey), findsOneWidget);
    });

    testWidgets('Home with an open swipe passes at a text scale of 2.0', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      tester.view.devicePixelRatio = 3;
      tester.view.physicalSize = const Size(360 * 3, 740 * 3);
      addTearDown(tester.view.reset);
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await add(tester, amount: '123456.78');
      await add(tester, merchant: 'A very long merchant name indeed');
      await pumpHome(tester);
      final rows = await tester.runAsync(
        () => db.select(db.transactions).get(),
      );
      final id = rows!.first.id;
      // The health card sits above the recent rows, so at this scale the
      // row starts below the fold.
      await tester.ensureVisible(find.byKey(RecentSlot.rowKey(id)));
      await tester.pumpAndSettle();
      await tester.drag(
        find.byKey(RecentSlot.rowKey(id)),
        const Offset(-300, 0),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(RecentSlot.deleteKey(id)), findsOneWidget);
      expect(tester.takeException(), isNull);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      handle.dispose();
    });
  });
}
