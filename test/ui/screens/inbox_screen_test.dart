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
import 'package:budgetmane/state/sms/inbox_provider.dart';
import 'package:budgetmane/state/sms/paste_sms_command.dart';
import 'package:budgetmane/state/transactions/transactions_provider.dart';
import 'package:budgetmane/ui/screens/inbox/inbox_screen.dart';
import 'package:budgetmane/ui/screens/transaction_sheet/transaction_sheet.dart';
import 'package:budgetmane/ui/shell/nav_pill.dart';
import 'package:budgetmane/ui/shell/registrations.dart';
import 'package:budgetmane/ui/widgets/transaction_row.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../support/fixed_clock.dart';
import '../../support/onboarded.dart';
import '../../support/still_clock_tick.dart';
import '../../support/test_database.dart';
import '../shell/shell_harness.dart' show english;

/// A UPI debit to Swiggy.
const _swiggy =
    'Rs.250.00 debited from A/c XX4521 on 12-10-26 to VPA swiggy@icici. '
    'UPI Ref 628512341111.';

/// A card spend at DMART.
const _dmart = 'INR 640.00 spent on Debit Card XX5566 at DMART on 12-10-26.';

void main() {
  // 2026-10-18 14:35 IST.
  final now = localMs(ist, 2026, 10, 18, 14, 35);
  late AppLocalizations l10n;
  late AppDatabase db;
  late MutableClock clock;
  late ProviderContainer container;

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
  });

  tearDown(() async {
    container.dispose();
    await db.close();
  });

  Finder inPill(Finder f) =>
      find.descendant(of: find.byType(NavPill), matching: f);

  Future<void> openInbox(
    WidgetTester tester, {
    ProviderContainer? scope,
  }) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: scope ?? container,
        child: BudgetManeApp(registrations: buildRegistrations()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(inPill(find.text(l10n.smsTab)));
    await tester.pumpAndSettle();
    expect(find.byType(InboxScreen), findsOneWidget);
  }

  /// Pastes [body] at [atMs], outside the fake async zone.
  Future<void> pasteAt(WidgetTester tester, String body, int atMs) =>
      tester.runAsync(() async {
        clock.now = atMs;
        try {
          final outcome = await container
              .read(pasteSmsCommandProvider.notifier)
              .paste(sender: 'VM-HDFCBK-T', body: body);
          expect(outcome, PasteOutcome.added);
        } finally {
          clock.now = now;
        }
      });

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

  testWidgets('it lists review rows newest first, and only those', (
    tester,
  ) async {
    await pasteAt(tester, _swiggy, now - 3600000);
    await pasteAt(tester, _dmart, now);
    await tester.runAsync(() async {
      final food = (await db.select(db.categories).get())
          .singleWhere((c) => c.slug == 'food')
          .id;
      await container
          .read(transactionRepositoryProvider)
          .addManual(
            direction: TransactionDirection.debit,
            amount: Money(9900, 'INR'),
            merchant: 'Manual entry',
            categoryId: food,
            occurredAt: now + 1000,
            createdAtUtcMs: now + 1000,
          );
    });
    await openInbox(tester);
    final tiles = tester
        .widgetList<TransactionTile>(find.byType(TransactionTile))
        .toList();
    expect(tiles, hasLength(2));
    expect(tiles.first.transaction.merchant, contains('Dmart'));
    expect(tiles.last.transaction.merchant, contains('Swiggy'));
    expect(tiles.last.category?.slug, 'food');
    expect(find.text(l10n.smsInboxEmpty), findsNothing);
  });

  testWidgets('editing a review row\'s date keeps it a review paste', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 2;
    tester.view.physicalSize = const Size(400 * 2, 1600 * 2);
    addTearDown(tester.view.reset);
    await pasteAt(tester, _swiggy, now);
    final before = (await tester.runAsync(
      () => db.select(db.transactions).getSingle(),
    ))!;
    await openInbox(tester);
    await tester.tap(find.byType(TransactionTile));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(TransactionSheet.dateKey));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(TransactionSheet.dateKey));
    await tester.pumpAndSettle();
    await tester.tap(find.text('15'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.text(
        MaterialLocalizations.of(tester.element(find.byType(DatePickerDialog)))
            .okButtonLabel,
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(TransactionSheet.saveKey));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(TransactionSheet.saveKey));
    await tester.pumpAndSettle();
    expect(find.byType(TransactionSheet), findsNothing);

    final after = (await tester.runAsync(
      () => db.select(db.transactions).getSingle(),
    ))!;
    expect(after.occurredAt, localMs(ist, 2026, 10, 15, 14, 35));
    expect(after.status, 'review');
    expect(after.origin, 'paste');
    expect(after.sourceHash, before.sourceHash);
    expect(find.byType(TransactionTile), findsOneWidget);
  });

  testWidgets('a delete from the opened sheet offers Undo', (tester) async {
    tester.view.devicePixelRatio = 2;
    tester.view.physicalSize = const Size(400 * 2, 1600 * 2);
    addTearDown(tester.view.reset);
    // The sheet offers Delete only on manual rows, so this review row is
    // manual by origin: the one way to reach the delete outcome here.
    await tester.runAsync(() async {
      final food = (await db.select(db.categories).get())
          .singleWhere((c) => c.slug == 'food')
          .id;
      await container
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
          );
    });
    await openInbox(tester);
    await tester.tap(find.byType(TransactionTile));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(TransactionSheet.deleteKey));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(TransactionSheet.deleteKey));
    await tester.pumpAndSettle();
    expect(find.byType(TransactionTile), findsNothing);
    expect(find.text(l10n.ledgerDeleted), findsOneWidget);

    await tester.tap(find.text(l10n.ledgerUndo));
    await tester.pumpAndSettle();
    expect(find.byType(TransactionTile), findsOneWidget);
  });

  testWidgets('tapping a row opens it in the transaction sheet', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 2;
    tester.view.physicalSize = const Size(400 * 2, 1600 * 2);
    addTearDown(tester.view.reset);
    await pasteAt(tester, _swiggy, now);
    await openInbox(tester);
    await tester.tap(find.byType(TransactionTile));
    await tester.pumpAndSettle();
    expect(find.byType(TransactionSheet), findsOneWidget);
    expect(find.text(l10n.ledgerEditTitle), findsOneWidget);
    expect(find.byKey(TransactionSheet.dateKey), findsOneWidget);
  });

  testWidgets('a load error shows smsInboxLoadFailed', (tester) async {
    final failing = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        stillClockTickOverride(),
        clockProvider.overrideWithValue(clock),
        inboxProvider.overrideWithValue(
          AsyncError<List<TransactionListItem>>(
            StateError('boom'),
            StackTrace.empty,
          ),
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

  testWidgets('at a text scale of 2.0 it does not overflow and passes the '
      'tap-target guidelines', (tester) async {
    final handle = tester.ensureSemantics();
    tester.view.devicePixelRatio = 3;
    tester.view.physicalSize = const Size(360 * 3, 740 * 3);
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pasteAt(tester, _swiggy, now);
    await openInbox(tester);
    expect(tester.takeException(), isNull);
    expect(
      tester.getSize(find.byKey(InboxScreen.pasteKey)).height,
      greaterThanOrEqualTo(48),
    );
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    handle.dispose();
  });
}
