import 'package:budgetmane/data/db/app_database.dart';
import 'package:budgetmane/domain/ledger/model/category_seed.dart';
import 'package:budgetmane/domain/ledger/model/ledger_query.dart';
import 'package:budgetmane/domain/ledger/model/transaction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_direction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_origin.dart';
import 'package:budgetmane/domain/ledger/model/transaction_status.dart';
import 'package:budgetmane/domain/money/model/money.dart';
import 'package:budgetmane/l10n/app_localizations.dart';
import 'package:budgetmane/main.dart';
import 'package:budgetmane/state/budget/budgets_provider.dart';
import 'package:budgetmane/state/categories/categories_provider.dart';
import 'package:budgetmane/state/clock_provider.dart';
import 'package:budgetmane/state/database_provider.dart';
import 'package:budgetmane/state/settings/settings_provider.dart';
import 'package:budgetmane/state/sms/inbox_provider.dart';
import 'package:budgetmane/state/sms/paste_sms_command.dart';
import 'package:budgetmane/state/transactions/transactions_provider.dart';
import 'package:budgetmane/ui/screens/all_transactions/all_transactions_screen.dart';
import 'package:budgetmane/ui/screens/home/recent_slot.dart';
import 'package:budgetmane/ui/screens/home/review_prompt.dart';
import 'package:budgetmane/ui/screens/inbox/category_picker_sheet.dart';
import 'package:budgetmane/ui/screens/inbox/inbox_screen.dart';
import 'package:budgetmane/ui/screens/transaction_sheet/transaction_sheet.dart';
import 'package:budgetmane/ui/screens/transaction_sheet/transaction_sheet_parts.dart';
import 'package:budgetmane/ui/shell/nav_pill.dart';
import 'package:budgetmane/ui/shell/registrations.dart';
import 'package:budgetmane/ui/widgets/raw_sms_block.dart';
import 'package:budgetmane/ui/widgets/review_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../data/repositories/transaction_repository_test.dart'
    show failTransactionUpdates;
import '../../support/fixed_clock.dart';
import '../../support/onboarded.dart';
import '../../support/still_clock_tick.dart';
import '../../support/test_database.dart';
import '../shell/shell_harness.dart' show english;

/// A UPI debit to Swiggy: a bank-format body, so a confident match.
const _swiggy =
    'Rs.250.00 debited from A/c XX4521 on 12-10-26 to VPA swiggy@icici. '
    'UPI Ref 628512341111.';

/// A card spend at DMART.
const _dmart = 'INR 640.00 spent on Debit Card XX5566 at DMART on 12-10-26.';

/// A generic spend: no merchant, account or reference, so a low match.
const _generic = 'Rs. 92.50 was spent on your card';

void main() {
  // 2026-10-18 14:35 IST.
  final now = localMs(ist, 2026, 10, 18, 14, 35);
  late AppLocalizations l10n;
  late AppDatabase db;
  late MutableClock clock;
  late ProviderContainer container;
  late List<MethodCall> platformCalls;

  setUpAll(() async {
    l10n = await english();
    WidgetController.hitTestWarningShouldBeFatal = true;
  });

  setUp(() async {
    db = openTestDatabase();
    clock = MutableClock(now, offsetAt: fixedZone(ist));
    container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        stillClockTickOverride(),
        clockProvider.overrideWithValue(clock),
      ],
    );
    await container.read(categoryRepositoryProvider).seedIfEmpty();
    await markOnboarded(container);
    platformCalls = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          platformCalls.add(call);
          return null;
        });
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
    container.dispose();
    await db.close();
  });

  Finder inPill(Finder f) =>
      find.descendant(of: find.byType(NavPill), matching: f);

  void useTallView(WidgetTester tester) {
    tester.view.devicePixelRatio = 2;
    tester.view.physicalSize = const Size(400 * 2, 1600 * 2);
    addTearDown(tester.view.reset);
  }

  Future<void> pumpApp(WidgetTester tester, {ProviderContainer? scope}) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: scope ?? container,
        child: BudgetManeApp(registrations: buildRegistrations()),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> openInbox(
    WidgetTester tester, {
    ProviderContainer? scope,
  }) async {
    await pumpApp(tester, scope: scope);
    await tester.tap(inPill(find.text(l10n.smsTab)));
    await tester.pumpAndSettle();
    expect(find.byType(InboxScreen), findsOneWidget);
  }

  /// Pastes [body] at [atMs], outside the fake async zone.
  Future<void> pasteAt(
    WidgetTester tester,
    String body,
    int atMs, {
    String sender = 'VM-HDFCBK-T',
  }) => tester.runAsync(() async {
    clock.now = atMs;
    try {
      final outcome = await container
          .read(pasteSmsCommandProvider.notifier)
          .paste(sender: sender, body: body);
      expect(outcome, PasteOutcome.added);
    } finally {
      clock.now = now;
    }
  });

  Future<String> foodId(WidgetTester tester) async => (await tester.runAsync(
    () async => (await db.select(db.categories).get())
        .singleWhere((c) => c.slug == 'food')
        .id,
  ))!;

  /// Stores [count] review rows directly.
  Future<void> storeReviewRows(WidgetTester tester, int count) async {
    final food = await foodId(tester);
    await tester.runAsync(() async {
      final repository = container.read(transactionRepositoryProvider);
      for (var i = 0; i < count; i++) {
        await repository.restore(
          Transaction(
            id: 'r$i',
            direction: TransactionDirection.debit,
            amount: Money(100 + i, 'INR'),
            merchant: 'Shop $i',
            categoryId: food,
            occurredAt: now - i,
            createdAt: now - i,
            origin: TransactionOrigin.paste,
            status: TransactionStatus.review,
            sourceHash: 'hash-$i',
            rawBody: 'Rs.1 spent',
          ),
        );
      }
    });
  }

  Future<List<TransactionRow>> rows(WidgetTester tester) async =>
      (await tester.runAsync(() => db.select(db.transactions).get()))!;

  Future<String> onlyId(WidgetTester tester) async =>
      (await rows(tester)).single.id;

  Future<void> tapKey(WidgetTester tester, Key key) async {
    await tester.ensureVisible(find.byKey(key));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(key));
    await tester.pumpAndSettle();
  }

  testWidgets('the pill shows Inbox between Budgets and You', (tester) async {
    await openInbox(tester);
    final budgets = tester.getCenter(inPill(find.text(l10n.budgetTab))).dx;
    final inbox = tester.getCenter(inPill(find.text(l10n.smsTab))).dx;
    final you = tester.getCenter(inPill(find.text(l10n.appTabYou))).dx;
    expect(budgets, lessThan(inbox));
    expect(inbox, lessThan(you));
    expect(inPill(find.byIcon(PhosphorIconsFill.tray)), findsOneWidget);
  });

  testWidgets('empty, it reads "All clear." and keeps Paste SMS', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await openInbox(tester);
    expect(find.text(l10n.smsInboxEmpty), findsOneWidget);
    expect(find.byKey(InboxScreen.pasteKey), findsOneWidget);
    expect(find.text(l10n.smsPaste), findsOneWidget);
    expect(find.byType(ReviewCard), findsNothing);
    expect(
      tester.getSemantics(find.byKey(InboxScreen.emptyKey)),
      isSemantics(isLiveRegion: true, label: l10n.smsInboxEmpty),
    );
    expect(
      tester.getSemantics(
        find.descendant(
          of: find.byType(InboxScreen),
          matching: find.text(l10n.smsInboxTitle),
        ),
      ),
      isSemantics(isHeader: true),
    );
    handle.dispose();
  });

  testWidgets('it lists review cards newest first, and only those', (
    tester,
  ) async {
    await pasteAt(tester, _swiggy, now - 3600000);
    await pasteAt(tester, _dmart, now);
    final food = await foodId(tester);
    await tester.runAsync(
      () => container
          .read(transactionRepositoryProvider)
          .addManual(
            direction: TransactionDirection.debit,
            amount: Money(9900, 'INR'),
            merchant: 'Manual entry',
            categoryId: food,
            occurredAt: now + 1000,
            createdAtUtcMs: now + 1000,
          ),
    );
    await openInbox(tester);
    final cards = tester
        .widgetList<ReviewCard>(find.byType(ReviewCard))
        .toList();
    expect(cards, hasLength(2));
    expect(cards.first.transaction.merchant, contains('Dmart'));
    expect(cards.last.transaction.merchant, contains('Swiggy'));
    expect(cards.last.category?.slug, 'food');
    expect(find.text(l10n.smsInboxEmpty), findsNothing);
  });

  testWidgets('a card shows every field, reads as one summary and has '
      'three 48dp buttons', (tester) async {
    useTallView(tester);
    final handle = tester.ensureSemantics();
    await pasteAt(tester, _swiggy, now);
    await openInbox(tester);
    final id = await onlyId(tester);
    final card = find.byKey(InboxScreen.rowKey(id));
    Finder inCard(Finder f) => find.descendant(of: card, matching: f);
    final t = tester.widget<ReviewCard>(card).transaction;

    expect(inCard(find.text(l10n.smsReviewChip)), findsOneWidget);
    expect(inCard(find.text(t.merchant)), findsOneWidget);
    expect(inCard(find.text(l10n.ledgerAmountDebit('₹250'))), findsOneWidget);
    // The meta line is the date only; the category is its own chip.
    expect(inCard(find.text('Oct 18, 2026')), findsOneWidget);
    final categoryName = tester.widget<ReviewCard>(card).category!.name;
    expect(
      find.descendant(
        of: find.byKey(ReviewCard.categoryKey(id)),
        matching: find.text(categoryName),
      ),
      findsOneWidget,
    );
    expect(inCard(find.text(l10n.smsReviewConfidenceHigh)), findsOneWidget);
    expect(inCard(find.byType(RawSmsBlock)), findsOneWidget);
    expect(inCard(find.text(_swiggy)), findsOneWidget);
    final raw = tester.widget<Text>(inCard(find.text(_swiggy)));
    expect(raw.style!.fontFamily, 'monospace');

    for (final key in [
      ReviewCard.approveKey(id),
      ReviewCard.editKey(id),
      ReviewCard.ignoreKey(id),
    ]) {
      final size = tester.getSize(find.byKey(key));
      expect(size.height, greaterThanOrEqualTo(48));
      expect(size.width, greaterThanOrEqualTo(48));
    }
    expect(
      tester.getSemantics(find.byKey(ReviewCard.summaryKey(id))),
      isSemantics(
        label: l10n.smsReviewSemantics(
          l10n.ledgerRowSemantics('debit', '₹250', t.merchant),
        ),
      ),
    );
    expect(
      l10n.smsReviewSemantics(
        l10n.ledgerRowSemantics('debit', '₹450', 'Swiggy'),
      ),
      'Needs review, spent ₹450 at Swiggy',
    );
    for (final label in [
      l10n.smsReviewApprove,
      l10n.smsReviewEdit,
      l10n.smsReviewIgnore,
    ]) {
      expect(
        tester.getSemantics(inCard(find.text(label))),
        isSemantics(label: label, isButton: true, hasTapAction: true),
      );
    }
    handle.dispose();
  });

  testWidgets('a generic message reads "Check the details"', (tester) async {
    useTallView(tester);
    await pasteAt(tester, _generic, now);
    await openInbox(tester);
    expect(find.text(l10n.smsReviewConfidenceLow), findsOneWidget);
    expect(find.text(l10n.smsReviewConfidenceHigh), findsNothing);
  });

  testWidgets('Approve counts the row, removes the card and taps a light '
      'haptic', (tester) async {
    useTallView(tester);
    await pasteAt(tester, _swiggy, now);
    await openInbox(tester);
    final id = await onlyId(tester);
    await tapKey(tester, ReviewCard.approveKey(id));

    expect((await rows(tester)).single.status, 'manual');
    expect(find.byType(ReviewCard), findsNothing);
    expect(find.text(l10n.smsInboxEmpty), findsOneWidget);
    expect(
      platformCalls.where(
        (c) =>
            c.method == 'HapticFeedback.vibrate' &&
            c.arguments == 'HapticFeedbackType.lightImpact',
      ),
      hasLength(1),
    );
  });

  testWidgets('Edit opens the sheet with the original SMS; Save approves', (
    tester,
  ) async {
    useTallView(tester);
    await pasteAt(tester, _swiggy, now);
    await openInbox(tester);
    final id = await onlyId(tester);
    await tapKey(tester, ReviewCard.editKey(id));
    expect(find.byType(TransactionSheet), findsOneWidget);
    expect(find.text(l10n.ledgerEditTitle), findsOneWidget);
    expect(find.text(l10n.smsRawLabel), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(TransactionSheet),
        matching: find.text(_swiggy),
      ),
      findsOneWidget,
    );

    await tester.enterText(
      find.byKey(TransactionSheet.merchantFieldKey),
      'Swiggy Instamart',
    );
    await tapKey(tester, TransactionSheet.saveKey);
    expect(find.byType(TransactionSheet), findsNothing);
    final row = (await rows(tester)).single;
    expect(row.merchant, 'Swiggy Instamart');
    expect(row.status, 'manual');
    expect(row.origin, 'paste');
    expect(find.byType(ReviewCard), findsNothing);
  });

  testWidgets('Ignore removes the card with an "Ignored." Undo that brings '
      'it back', (tester) async {
    useTallView(tester);
    await pasteAt(tester, _swiggy, now);
    await openInbox(tester);
    final id = await onlyId(tester);
    await tapKey(tester, ReviewCard.ignoreKey(id));

    expect((await rows(tester)).single.status, 'ignored');
    expect(find.byType(ReviewCard), findsNothing);
    expect(find.text(l10n.smsReviewIgnored), findsOneWidget);
    final bar = tester.widget<SnackBar>(find.byType(SnackBar));
    expect(bar.duration, const Duration(seconds: 8));

    await tester.tap(find.text(l10n.ledgerUndo));
    await tester.pumpAndSettle();
    expect((await rows(tester)).single.status, 'review');
    expect(find.byType(ReviewCard), findsOneWidget);
  });

  group('category chip', () {
    /// Gives the seeded Investments category an active budget; returns its
    /// id.
    Future<String> budgetedInvestments(WidgetTester tester) async =>
        (await tester.runAsync(() async {
          final investments =
              (await container.read(categoryRepositoryProvider).getAll())
                  .singleWhere((c) => c.slug == kInvestmentsSlug);
          await container
              .read(budgetsProvider.notifier)
              .create(
                categoryId: investments.id,
                amountText: '10000',
                currency: 'INR',
                carryPenalty: false,
              );
          return investments.id;
        }))!;

    testWidgets('is a 48dp button labelled with the category, outside the '
        'summary', (tester) async {
      useTallView(tester);
      final handle = tester.ensureSemantics();
      await pasteAt(tester, _swiggy, now);
      await openInbox(tester);
      final id = await onlyId(tester);
      final chip = find.byKey(ReviewCard.categoryKey(id));
      final name = tester
          .widget<ReviewCard>(find.byKey(InboxScreen.rowKey(id)))
          .category!
          .name;

      final size = tester.getSize(chip);
      expect(size.height, greaterThanOrEqualTo(48));
      expect(size.width, greaterThanOrEqualTo(48));
      expect(
        tester.getSemantics(chip),
        isSemantics(
          label: name,
          hint: l10n.smsReviewCategoryHint,
          isButton: true,
          hasTapAction: true,
        ),
      );
      expect(
        find.descendant(
          of: find.byKey(ReviewCard.summaryKey(id)),
          matching: chip,
        ),
        findsNothing,
      );
      handle.dispose();
    });

    testWidgets('the picker lists budgeted categories first with the current '
        'one selected', (tester) async {
      useTallView(tester);
      final investments = await budgetedInvestments(tester);
      await pasteAt(tester, _swiggy, now);
      await openInbox(tester);
      final id = await onlyId(tester);
      final food = await foodId(tester);
      await tapKey(tester, ReviewCard.categoryKey(id));

      expect(find.byType(CategoryPickerSheet), findsOneWidget);
      expect(find.text(l10n.smsReviewCategoryTitle), findsOneWidget);
      final budgeted = find.byKey(CategoryPickerSheet.budgetedGroupKey);
      final others = find.byKey(CategoryPickerSheet.othersGroupKey);
      expect(
        find.descendant(
          of: budgeted,
          matching: find.byKey(CategoryPickerSheet.categoryKey(investments)),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: others,
          matching: find.byKey(CategoryPickerSheet.categoryKey(food)),
        ),
        findsOneWidget,
      );
      expect(
        tester.getTopLeft(budgeted).dy,
        lessThan(tester.getTopLeft(others).dy),
      );
      final chips = tester
          .widgetList<TransactionCategoryChip>(
            find.byType(TransactionCategoryChip),
          )
          .toList();
      expect(
        [for (final c in chips) c.selected],
        [for (final c in chips) c.category.id == food],
      );
      expect(chips.where((c) => c.selected), hasLength(1));
    });

    testWidgets('a pick changes the card, keeps it in review, and Approve '
        'counts it in the picked category', (tester) async {
      useTallView(tester);
      final investments = await budgetedInvestments(tester);
      await pasteAt(tester, _swiggy, now);
      await openInbox(tester);
      final id = await onlyId(tester);
      await tapKey(tester, ReviewCard.categoryKey(id));
      await tapKey(tester, CategoryPickerSheet.categoryKey(investments));

      expect(find.byType(CategoryPickerSheet), findsNothing);
      var row = (await rows(tester)).single;
      expect(row.categoryId, investments);
      expect(row.status, 'review');
      expect(
        find.descendant(
          of: find.byKey(ReviewCard.categoryKey(id)),
          matching: find.text('Investments'),
        ),
        findsOneWidget,
      );
      final rules = (await tester.runAsync(
        () => db.select(db.merchantRules).get(),
      ))!;
      expect(rules.single.categoryId, investments);

      await tapKey(tester, ReviewCard.approveKey(id));
      row = (await rows(tester)).single;
      expect(row.status, 'manual');
      expect(row.categoryId, investments);
      expect(find.byType(ReviewCard), findsNothing);
    });

    testWidgets('dismissing the picker or picking the current category '
        'changes nothing', (tester) async {
      useTallView(tester);
      await pasteAt(tester, _swiggy, now);
      await openInbox(tester);
      final id = await onlyId(tester);
      final food = await foodId(tester);

      // Dismiss by tapping the scrim above the sheet.
      await tapKey(tester, ReviewCard.categoryKey(id));
      expect(find.byType(CategoryPickerSheet), findsOneWidget);
      await tester.tapAt(const Offset(200, 10));
      await tester.pumpAndSettle();
      expect(find.byType(CategoryPickerSheet), findsNothing);
      var row = (await rows(tester)).single;
      expect(row.categoryId, food);
      expect(row.status, 'review');

      // Pick the category the row already has.
      await tapKey(tester, ReviewCard.categoryKey(id));
      await tapKey(tester, CategoryPickerSheet.categoryKey(food));
      expect(find.byType(CategoryPickerSheet), findsNothing);
      row = (await rows(tester)).single;
      expect(row.categoryId, food);
      expect(row.status, 'review');
      expect(
        (await tester.runAsync(() => db.select(db.merchantRules).get()))!,
        isEmpty,
      );
    });
  });

  group('failures', () {
    testWidgets('a failed category pick says so and changes nothing', (
      tester,
    ) async {
      useTallView(tester);
      await pasteAt(tester, _swiggy, now);
      await openInbox(tester);
      final id = await onlyId(tester);
      final food = await foodId(tester);
      await tester.runAsync(() => failTransactionUpdates(db));
      await tapKey(tester, ReviewCard.categoryKey(id));
      final shopping = (await tester.runAsync(
        () async => (await db.select(db.categories).get())
            .singleWhere((c) => c.slug == 'shopping')
            .id,
      ))!;
      await tapKey(tester, CategoryPickerSheet.categoryKey(shopping));
      expect(find.text(l10n.smsReviewCategoryFailed), findsOneWidget);
      final row = (await rows(tester)).single;
      expect(row.categoryId, food);
      expect(row.status, 'review');
      expect(
        (await tester.runAsync(() => db.select(db.merchantRules).get()))!,
        isEmpty,
      );
    });

    testWidgets('a failed Approve says so and keeps the card, with no '
        'haptic', (tester) async {
      useTallView(tester);
      await pasteAt(tester, _swiggy, now);
      await openInbox(tester);
      final id = await onlyId(tester);
      await tester.runAsync(() => failTransactionUpdates(db));
      await tapKey(tester, ReviewCard.approveKey(id));
      expect(find.text(l10n.smsReviewApproveFailed), findsOneWidget);
      expect(find.byType(ReviewCard), findsOneWidget);
      expect((await rows(tester)).single.status, 'review');
      expect(
        platformCalls.where((c) => c.method == 'HapticFeedback.vibrate'),
        isEmpty,
      );
    });

    testWidgets('a failed Ignore says so and keeps the card', (tester) async {
      useTallView(tester);
      await pasteAt(tester, _swiggy, now);
      await openInbox(tester);
      final id = await onlyId(tester);
      await tester.runAsync(() => failTransactionUpdates(db));
      await tapKey(tester, ReviewCard.ignoreKey(id));
      expect(find.text(l10n.smsReviewIgnoreFailed), findsOneWidget);
      expect(find.text(l10n.smsReviewIgnored), findsNothing);
      expect(find.byType(ReviewCard), findsOneWidget);
      expect((await rows(tester)).single.status, 'review');
    });

    testWidgets('a failed Undo of Ignore shows ledgerUndoFailed', (
      tester,
    ) async {
      useTallView(tester);
      await pasteAt(tester, _swiggy, now);
      await openInbox(tester);
      final id = await onlyId(tester);
      await tapKey(tester, ReviewCard.ignoreKey(id));
      await tester.runAsync(() => failTransactionUpdates(db));
      await tester.tap(find.text(l10n.ledgerUndo));
      await tester.pumpAndSettle();
      expect(find.text(l10n.ledgerUndoFailed), findsOneWidget);
      expect((await rows(tester)).single.status, 'ignored');
    });
  });

  testWidgets('under accessible navigation the "Ignored." snackbar persists', (
    tester,
  ) async {
    useTallView(tester);
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(accessibleNavigation: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await pasteAt(tester, _swiggy, now);
    await openInbox(tester);
    final id = await onlyId(tester);
    await tapKey(tester, ReviewCard.ignoreKey(id));
    final bar = tester.widget<SnackBar>(find.byType(SnackBar));
    expect(bar.persist, isTrue);
    expect(find.text(l10n.smsReviewIgnored), findsOneWidget);
  });

  testWidgets('an ignored row is listed under All transactions, Ignored', (
    tester,
  ) async {
    useTallView(tester);
    await pasteAt(tester, _swiggy, now);
    await openInbox(tester);
    final id = await onlyId(tester);
    await tapKey(tester, ReviewCard.ignoreKey(id));
    expect((await rows(tester)).single.status, 'ignored');

    await tester.tap(inPill(find.text(l10n.appTabHome)));
    await tester.pumpAndSettle();
    await tapKey(tester, RecentSlot.seeAllKey);
    expect(find.byType(AllTransactionsScreen), findsOneWidget);
    await tapKey(
      tester,
      AllTransactionsScreen.filterKey(LedgerStatusFilter.ignored),
    );
    expect(find.byKey(AllTransactionsScreen.rowKey(id)), findsOneWidget);

    // Opened, it shows the original SMS and offers no Delete.
    await tapKey(tester, AllTransactionsScreen.rowKey(id));
    expect(find.byType(TransactionSheet), findsOneWidget);
    expect(find.text(l10n.smsRawLabel), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(TransactionSheet),
        matching: find.text(_swiggy),
      ),
      findsOneWidget,
    );
    expect(find.byKey(TransactionSheet.deleteKey), findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(TransactionSheet), findsNothing);

    await tapKey(
      tester,
      AllTransactionsScreen.filterKey(LedgerStatusFilter.review),
    );
    expect(find.byKey(AllTransactionsScreen.rowKey(id)), findsNothing);
  });

  testWidgets('deleting an import in the sheet keeps it as ignored and says '
      'it won\'t come back', (tester) async {
    useTallView(tester);
    await pasteAt(tester, _swiggy, now);
    await openInbox(tester);
    final id = await onlyId(tester);
    await tapKey(tester, ReviewCard.editKey(id));
    await tapKey(tester, TransactionSheet.deleteKey);

    final row = (await rows(tester)).single;
    expect(row.status, 'ignored');
    expect(row.sourceHash, isNotNull);
    expect(find.byType(ReviewCard), findsNothing);
    expect(find.text(l10n.smsDeletedImported), findsOneWidget);
    expect(find.text(l10n.ledgerUndo), findsNothing);
    final bar = tester.widget<SnackBar>(find.byType(SnackBar));
    expect(bar.duration, const Duration(seconds: 4));

    // The same SMS pasted again is refused.
    final again = await tester.runAsync(
      () => container
          .read(pasteSmsCommandProvider.notifier)
          .paste(sender: 'VM-HDFCBK-T', body: _swiggy),
    );
    expect(again, PasteOutcome.alreadyImported);
  });

  testWidgets('a delete of a manual-origin row from the sheet offers Undo', (
    tester,
  ) async {
    useTallView(tester);
    final food = await foodId(tester);
    await tester.runAsync(
      () => container
          .read(transactionRepositoryProvider)
          .restore(
            Transaction(
              id: 'r1',
              direction: TransactionDirection.debit,
              amount: Money(9900, 'INR'),
              merchant: 'Swiggy',
              categoryId: food,
              occurredAt: now,
              createdAt: now,
              origin: TransactionOrigin.manual,
              status: TransactionStatus.review,
            ),
          ),
    );
    await openInbox(tester);
    await tapKey(tester, ReviewCard.editKey('r1'));
    expect(find.text(l10n.smsRawLabel), findsNothing);
    await tapKey(tester, TransactionSheet.deleteKey);
    expect(find.byType(ReviewCard), findsNothing);
    expect(await rows(tester), isEmpty);
    expect(find.text(l10n.ledgerDeleted), findsOneWidget);

    await tester.tap(find.text(l10n.ledgerUndo));
    await tester.pumpAndSettle();
    expect(find.byType(ReviewCard), findsOneWidget);
  });

  testWidgets('the swipe reveals Approve and Ignore and changes nothing on '
      'release; the revealed Approve approves', (tester) async {
    useTallView(tester);
    await pasteAt(tester, _swiggy, now);
    await openInbox(tester);
    final id = await onlyId(tester);
    final approve = find.byKey(InboxScreen.swipeApproveKey(id));
    final ignore = find.byKey(InboxScreen.swipeIgnoreKey(id));
    expect(approve, findsNothing);

    await tester.drag(
      find.byKey(InboxScreen.swipeKey(id)),
      const Offset(-300, 0),
    );
    await tester.pumpAndSettle();
    expect(approve, findsOneWidget);
    expect(ignore, findsOneWidget);
    expect(
      find.descendant(of: approve, matching: find.text(l10n.smsReviewApprove)),
      findsOneWidget,
    );
    expect(
      find.descendant(of: ignore, matching: find.text(l10n.smsReviewIgnore)),
      findsOneWidget,
    );
    expect(tester.getSize(approve).height, greaterThanOrEqualTo(48));
    expect(tester.getSize(ignore).width, greaterThanOrEqualTo(48));
    expect((await rows(tester)).single.status, 'review');

    await tester.tap(approve);
    await tester.pumpAndSettle();
    expect((await rows(tester)).single.status, 'manual');
    expect(find.byType(ReviewCard), findsNothing);
  });

  testWidgets('the revealed Ignore ignores with Undo', (tester) async {
    useTallView(tester);
    await pasteAt(tester, _swiggy, now);
    await openInbox(tester);
    final id = await onlyId(tester);
    await tester.drag(
      find.byKey(InboxScreen.swipeKey(id)),
      const Offset(-300, 0),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(InboxScreen.swipeIgnoreKey(id)));
    await tester.pumpAndSettle();
    expect((await rows(tester)).single.status, 'ignored');
    expect(find.text(l10n.smsReviewIgnored), findsOneWidget);
  });

  group('badge', () {
    Finder badgeText(String text) => inPill(find.text(text));

    testWidgets('0 review rows show no badge', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpApp(tester);
      expect(badgeText('0'), findsNothing);
      expect(find.bySemanticsLabel(l10n.smsTab), findsOneWidget);
      handle.dispose();
    });

    testWidgets('3 review rows show "3" and read "Inbox, 3 messages need '
        'review"', (tester) async {
      final handle = tester.ensureSemantics();
      await storeReviewRows(tester, 3);
      await pumpApp(tester);
      expect(badgeText('3'), findsOneWidget);
      expect(
        find.bySemanticsLabel('Inbox, 3 messages need review'),
        findsOneWidget,
      );
      handle.dispose();
    });

    testWidgets('120 review rows show "99+"', (tester) async {
      await storeReviewRows(tester, 120);
      await pumpApp(tester);
      expect(badgeText(l10n.appNavBadgeOverflow), findsOneWidget);
    });

    testWidgets('the badge follows Approve', (tester) async {
      useTallView(tester);
      await pasteAt(tester, _swiggy, now);
      await pasteAt(tester, _dmart, now - 1000);
      await openInbox(tester);
      expect(badgeText('2'), findsOneWidget);
      final id = tester
          .widgetList<ReviewCard>(find.byType(ReviewCard))
          .first
          .transaction
          .id;
      await tapKey(tester, ReviewCard.approveKey(id));
      expect(badgeText('1'), findsOneWidget);
    });
  });

  group('Home review prompt', () {
    testWidgets('is hidden with nothing to review', (tester) async {
      await pumpApp(tester);
      expect(find.byKey(ReviewPrompt.cardKey), findsNothing);
      expect(find.text(l10n.smsReviewPromptAction), findsNothing);
    });

    for (final (count, text) in [
      (1, '1 message needs a look.'),
      (3, '3 messages need a look.'),
    ]) {
      testWidgets('$count reads "$text" as one button; a tap opens Inbox', (
        tester,
      ) async {
        final handle = tester.ensureSemantics();
        useTallView(tester);
        await storeReviewRows(tester, count);
        await pumpApp(tester);
        expect(l10n.smsReviewPrompt(count), text);
        expect(find.text(text), findsOneWidget);
        expect(find.text(l10n.smsReviewPromptAction), findsOneWidget);
        expect(
          tester.getSemantics(find.byKey(ReviewPrompt.cardKey)),
          isSemantics(
            label: l10n.smsReviewPromptSemantics(text),
            isButton: true,
            hasTapAction: true,
          ),
        );

        await tester.tap(find.text(text));
        await tester.pumpAndSettle();
        expect(find.byType(InboxScreen), findsOneWidget);
        expect(find.byType(ReviewCard), findsNWidgets(count));
        handle.dispose();
      });
    }
  });

  testWidgets('a load error shows smsInboxLoadFailed', (tester) async {
    final failing = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        stillClockTickOverride(),
        clockProvider.overrideWithValue(clock),
        inboxProvider.overrideWithValue(
          AsyncError<List<ReviewItem>>(StateError('boom'), StackTrace.empty),
        ),
      ],
    );
    addTearDown(failing.dispose);
    // setUp already stored onboardingDone in this database.
    await tester.runAsync(() => failing.read(settingsProvider.notifier).load());
    await openInbox(tester, scope: failing);
    expect(find.byKey(InboxScreen.errorKey), findsOneWidget);
    expect(find.text(l10n.smsInboxLoadFailed), findsOneWidget);
    expect(find.byKey(InboxScreen.pasteKey), findsOneWidget);
  });

  group('at a text scale of 2.0', () {
    void useLargeText(WidgetTester tester) {
      tester.view.devicePixelRatio = 3;
      tester.view.physicalSize = const Size(360 * 3, 740 * 3);
      addTearDown(tester.view.reset);
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    }

    testWidgets('the Inbox card does not overflow and passes the tap-target '
        'guidelines', (tester) async {
      final handle = tester.ensureSemantics();
      useLargeText(tester);
      await pasteAt(tester, _swiggy, now);
      await openInbox(tester);
      expect(tester.takeException(), isNull);
      expect(find.byType(ReviewCard), findsOneWidget);
      expect(
        tester.getSize(find.byKey(InboxScreen.pasteKey)).height,
        greaterThanOrEqualTo(48),
      );
      final id = await onlyId(tester);
      await tester.ensureVisible(find.byKey(ReviewCard.ignoreKey(id)));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      handle.dispose();
    });

    testWidgets('the Home prompt does not overflow and passes the tap-target '
        'guidelines', (tester) async {
      final handle = tester.ensureSemantics();
      useLargeText(tester);
      await storeReviewRows(tester, 3);
      await pumpApp(tester);
      expect(tester.takeException(), isNull);
      expect(find.byKey(ReviewPrompt.cardKey), findsOneWidget);
      expect(
        tester.getSize(find.byKey(ReviewPrompt.cardKey)).height,
        greaterThanOrEqualTo(48),
      );
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      handle.dispose();
    });
  });
}
