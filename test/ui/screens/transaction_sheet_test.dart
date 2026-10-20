import 'package:budgetmane/data/db/app_database.dart';
import 'package:budgetmane/domain/ledger/model/transaction_direction.dart';
import 'package:budgetmane/l10n/app_localizations.dart';
import 'package:budgetmane/main.dart';
import 'package:budgetmane/state/categories/categories_provider.dart';
import 'package:budgetmane/state/clock_provider.dart';
import 'package:budgetmane/state/database_provider.dart';
import 'package:budgetmane/state/transactions/transactions_provider.dart';
import 'package:budgetmane/ui/screens/home/home_screen.dart';
import 'package:budgetmane/ui/screens/home/recent_slot.dart';
import 'package:budgetmane/ui/screens/settings/currency_sheet.dart';
import 'package:budgetmane/ui/screens/transaction_sheet/transaction_sheet.dart';
import 'package:budgetmane/ui/shell/registrations.dart';
import 'package:budgetmane/ui/widgets/transaction_row.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../data/repositories/transaction_repository_test.dart'
    show failTransactionDeletes, failTransactionWrites;
import '../../support/fixed_clock.dart';
import '../../support/onboarded.dart';
import '../../support/still_clock_tick.dart';
import '../../support/test_database.dart';
import '../shell/shell_harness.dart' show english;

final _v4 = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
);

void main() {
  // 2026-10-18 14:35 IST.
  final now = localMs(ist, 2026, 10, 18, 14, 35);
  late AppLocalizations l10n;
  late AppDatabase db;
  late ProviderContainer container;
  late String food;

  setUpAll(() async {
    l10n = await english();
    WidgetController.hitTestWarningShouldBeFatal = true;
  });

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
    food = (await db.select(db.categories).get())
        .singleWhere((c) => c.slug == 'food')
        .id;
  });

  tearDown(() async {
    container.dispose();
    await db.close();
  });

  /// A tall phone, so the whole sheet fits above the keyboard-free bottom.
  void useTallView(WidgetTester tester) {
    tester.view.devicePixelRatio = 2;
    tester.view.physicalSize = const Size(400 * 2, 1600 * 2);
    addTearDown(tester.view.reset);
  }

  Future<void> openSheet(WidgetTester tester) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: BudgetManeApp(registrations: buildRegistrations()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(HomeScreen.fabKey));
    await tester.pumpAndSettle();
    expect(find.byType(TransactionSheet), findsOneWidget);
  }

  Future<void> tapInSheet(WidgetTester tester, Finder finder) async {
    await tester.pumpAndSettle();
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> pickCurrency(WidgetTester tester, String code) async {
    await tapInSheet(tester, find.byKey(TransactionSheet.currencyKey));
    expect(find.byType(CurrencySheet), findsOneWidget);
    await tester.enterText(
      find.descendant(
        of: find.byType(CurrencySheet),
        matching: find.byType(TextField),
      ),
      code,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(CurrencySheet.codeKey(code)));
    await tester.pumpAndSettle();
  }

  Future<void> fill(
    WidgetTester tester, {
    String amount = '450',
    String merchant = 'Swiggy',
    String? categoryId,
  }) async {
    await tester.enterText(find.byKey(TransactionSheet.amountFieldKey), amount);
    await tester.enterText(
      find.byKey(TransactionSheet.merchantFieldKey),
      merchant,
    );
    await tapInSheet(
      tester,
      find.byKey(TransactionSheet.categoryKey(categoryId ?? food)),
    );
  }

  /// [text] inside Home's recent slot (the totals slot shows amounts too).
  Finder inRecent(String text) =>
      find.descendant(of: find.byType(RecentSlot), matching: find.text(text));

  Future<List<TransactionRow>> rows() => db.select(db.transactions).get();

  bool hasFocus(WidgetTester tester, Key field) => tester
      .widget<EditableText>(
        find.descendant(
          of: find.byKey(field),
          matching: find.byType(EditableText),
        ),
      )
      .focusNode
      .hasFocus;

  testWidgets('the FAB opens the sheet on Debit, INR, today, amount focused', (
    tester,
  ) async {
    useTallView(tester);
    final handle = tester.ensureSemantics();
    await openSheet(tester);

    expect(
      tester.getSemantics(find.byKey(TransactionSheet.debitKey)),
      isSemantics(isSelected: true, isButton: true),
    );
    expect(
      tester.getSemantics(find.byKey(TransactionSheet.creditKey)),
      isSemantics(isSelected: false, isButton: true),
    );
    expect(
      tester.getSemantics(find.byKey(TransactionSheet.currencyKey)),
      isSemantics(label: l10n.ledgerCurrencySemantics('INR', 'Indian Rupee')),
    );
    expect(
      tester.getSemantics(find.byKey(TransactionSheet.dateKey)),
      isSemantics(label: l10n.ledgerDateSemantics('Oct 18, 2026')),
    );
    expect(hasFocus(tester, TransactionSheet.amountFieldKey), isTrue);
    expect(find.byKey(TransactionSheet.convertedGroupKey), findsNothing);
    handle.dispose();
  });

  testWidgets('the date picker offers no date after today', (tester) async {
    useTallView(tester);
    await openSheet(tester);
    await tapInSheet(tester, find.byKey(TransactionSheet.dateKey));

    final picker = tester.widget<DatePickerDialog>(
      find.byType(DatePickerDialog),
    );
    expect(picker.lastDate, DateTime(2026, 10, 18));
    expect(picker.currentDate, DateTime(2026, 10, 18));

    // The 19th is shown but disabled: tapping it keeps the 18th.
    await tester.tap(find.text('19'), warnIfMissed: false);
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
    expect(
      tester.getSemantics(find.byKey(TransactionSheet.dateKey)),
      isSemantics(label: l10n.ledgerDateSemantics('Oct 15, 2026')),
    );

    await fill(tester);
    await tapInSheet(tester, find.byKey(TransactionSheet.saveKey));
    expect(
      (await tester.runAsync(rows))!.single.occurredAt,
      localMs(ist, 2026, 10, 15, 14, 35),
    );
  });

  testWidgets('USD shows the converted row; back to INR removes and clears '
      'it', (tester) async {
    useTallView(tester);
    await openSheet(tester);
    await pickCurrency(tester, 'USD');

    expect(find.byKey(TransactionSheet.convertedGroupKey), findsOneWidget);
    expect(find.text(l10n.ledgerConverted.toUpperCase()), findsOneWidget);
    expect(find.text(l10n.ledgerEnterRate), findsOneWidget);
    expect(find.text(l10n.ledgerEnterCharged), findsOneWidget);
    expect(find.text(l10n.ledgerRateHint('USD', 'INR')), findsOneWidget);

    await tester.enterText(
      find.byKey(TransactionSheet.convertedFieldKey),
      '83.125',
    );
    await tapInSheet(tester, find.byKey(TransactionSheet.chargedModeKey));
    expect(find.text(l10n.ledgerChargedHint('INR')), findsOneWidget);

    await pickCurrency(tester, 'INR');
    expect(find.byKey(TransactionSheet.convertedGroupKey), findsNothing);

    await fill(tester);
    await tapInSheet(tester, find.byKey(TransactionSheet.saveKey));
    final row = (await tester.runAsync(rows))!.single;
    expect(row.currency, 'INR');
    expect(row.convertedAmountMinor, isNull);
  });

  testWidgets('switching USD to EUR clears the rate and resets the mode', (
    tester,
  ) async {
    useTallView(tester);
    await openSheet(tester);
    await pickCurrency(tester, 'USD');
    await tapInSheet(tester, find.byKey(TransactionSheet.chargedModeKey));
    await tester.enterText(
      find.byKey(TransactionSheet.convertedFieldKey),
      '831.50',
    );
    await pickCurrency(tester, 'EUR');

    expect(find.byKey(TransactionSheet.convertedGroupKey), findsOneWidget);
    final field = tester.widget<TextField>(
      find.byKey(TransactionSheet.convertedFieldKey),
    );
    expect(field.controller!.text, isEmpty);
    expect(find.text(l10n.ledgerRateHint('EUR', 'INR')), findsOneWidget);
  });

  testWidgets('the currency picker has its own title and no keep notice', (
    tester,
  ) async {
    useTallView(tester);
    await openSheet(tester);
    await tapInSheet(tester, find.byKey(TransactionSheet.currencyKey));
    expect(find.byType(CurrencySheet), findsOneWidget);
    expect(find.byKey(CurrencySheet.noticeKey), findsNothing);
    expect(
      find.descendant(
        of: find.byType(CurrencySheet),
        matching: find.text(l10n.ledgerCurrency),
      ),
      findsOneWidget,
    );
  });

  testWidgets('USD by rate saves the converted amount in INR', (tester) async {
    useTallView(tester);
    await openSheet(tester);
    await pickCurrency(tester, 'USD');
    await tester.enterText(
      find.byKey(TransactionSheet.convertedFieldKey),
      '83.125',
    );
    await fill(tester, amount: '10');
    await tapInSheet(tester, find.byKey(TransactionSheet.saveKey));

    expect(find.byType(TransactionSheet), findsNothing);
    final row = (await tester.runAsync(rows))!.single;
    expect([row.amountMinor, row.currency], [1000, 'USD']);
    expect([row.convertedAmountMinor, row.convertedCurrency], [83125, 'INR']);
  });

  testWidgets('a valid entry closes the sheet and leads the recent list', (
    tester,
  ) async {
    useTallView(tester);
    await openSheet(tester);
    await fill(tester);
    await tapInSheet(tester, find.byKey(TransactionSheet.saveKey));

    expect(find.byType(TransactionSheet), findsNothing);
    final rowWidgets = tester.widgetList<TransactionTile>(
      find.byType(TransactionTile),
    );
    expect(rowWidgets.first.transaction.merchant, 'Swiggy');
    expect(inRecent(l10n.ledgerAmountDebit('₹450')), findsOneWidget);

    final row = (await tester.runAsync(rows))!.single;
    expect(row.id, matches(_v4));
    expect(row.origin, 'manual');
    expect(row.status, 'manual');
    expect(row.sourceHash, isNull);
    expect(row.createdAt, now);
    expect(row.occurredAt, now);
    expect(row.direction, 'debit');
    expect(row.amountMinor, 45000);
    expect(row.categoryId, food);
  });

  testWidgets('Credit is saved as a credit', (tester) async {
    useTallView(tester);
    await openSheet(tester);
    await tapInSheet(tester, find.byKey(TransactionSheet.creditKey));
    await fill(tester, amount: '2000', merchant: 'Acme');
    await tapInSheet(tester, find.byKey(TransactionSheet.saveKey));
    expect((await tester.runAsync(rows))!.single.direction, 'credit');
    expect(inRecent(l10n.ledgerAmountCredit('₹2,000')), findsOneWidget);
  });

  testWidgets('Save with nothing entered shows each error under its field', (
    tester,
  ) async {
    useTallView(tester);
    await openSheet(tester);
    await tester.enterText(find.byKey(TransactionSheet.merchantFieldKey), '  ');
    await tapInSheet(tester, find.byKey(TransactionSheet.saveKey));

    expect(find.byType(TransactionSheet), findsOneWidget);
    expect(find.text(l10n.ledgerAmountInvalid), findsOneWidget);
    expect(find.text(l10n.ledgerMerchantEmpty), findsOneWidget);
    expect(find.byKey(TransactionSheet.categoryErrorKey), findsOneWidget);
    expect(find.text(l10n.ledgerCategoryEmpty), findsOneWidget);
    expect(await tester.runAsync(rows), isEmpty);

    // Picking a category clears its message.
    await tapInSheet(tester, find.byKey(TransactionSheet.categoryKey(food)));
    expect(find.text(l10n.ledgerCategoryEmpty), findsNothing);
  });

  testWidgets('junk amounts show ledgerAmountInvalid', (tester) async {
    useTallView(tester);
    await openSheet(tester);
    for (final text in ['0', '-5', '1.2.3']) {
      await fill(tester, amount: text);
      await tapInSheet(tester, find.byKey(TransactionSheet.saveKey));
      expect(find.text(l10n.ledgerAmountInvalid), findsOneWidget);
    }
    expect(await tester.runAsync(rows), isEmpty);
  });

  testWidgets('12.5 JPY shows ledgerAmountTooManyDecimals', (tester) async {
    useTallView(tester);
    await openSheet(tester);
    await pickCurrency(tester, 'JPY');
    await tester.enterText(
      find.byKey(TransactionSheet.convertedFieldKey),
      '0.56',
    );
    await fill(tester, amount: '12.5');
    await tapInSheet(tester, find.byKey(TransactionSheet.saveKey));
    expect(
      find.text(l10n.ledgerAmountTooManyDecimals('JPY', 0)),
      findsOneWidget,
    );
    expect(await tester.runAsync(rows), isEmpty);
  });

  testWidgets('an empty rate shows ledgerConvertedInvalid', (tester) async {
    useTallView(tester);
    await openSheet(tester);
    await pickCurrency(tester, 'USD');
    await fill(tester, amount: '10');
    await tapInSheet(tester, find.byKey(TransactionSheet.saveKey));
    expect(find.text(l10n.ledgerConvertedInvalid), findsOneWidget);
    expect(find.byType(TransactionSheet), findsOneWidget);
    expect(await tester.runAsync(rows), isEmpty);
  });

  testWidgets('a drift failure keeps the sheet open with ledgerSaveFailed', (
    tester,
  ) async {
    useTallView(tester);
    await openSheet(tester);
    await tester.runAsync(() => failTransactionWrites(db));
    await fill(tester);
    await tapInSheet(tester, find.byKey(TransactionSheet.saveKey));

    expect(find.byType(TransactionSheet), findsOneWidget);
    expect(find.byKey(TransactionSheet.saveFailedKey), findsOneWidget);
    expect(find.text(l10n.ledgerSaveFailed), findsOneWidget);
    expect(await tester.runAsync(rows), isEmpty);
  });

  group('at a text scale of 2.0', () {
    setUp(() {
      TestWidgetsFlutterBinding
              .instance
              .platformDispatcher
              .textScaleFactorTestValue =
          2.0;
    });
    tearDown(() {
      TestWidgetsFlutterBinding.instance.platformDispatcher
          .clearTextScaleFactorTestValue();
    });

    /// A small phone: 360 x 740 dp.
    void usePhone(WidgetTester tester) {
      tester.view.devicePixelRatio = 3;
      tester.view.physicalSize = const Size(360 * 3, 740 * 3);
      addTearDown(tester.view.reset);
    }

    Future<void> checkGuidelines(WidgetTester tester) async {
      expect(tester.takeException(), isNull);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    }

    Future<void> scrollSheet(WidgetTester tester) async {
      await tester.drag(
        find.byType(TransactionSheet),
        const Offset(0, -3000),
        warnIfMissed: false,
      );
      await tester.pumpAndSettle();
    }

    testWidgets('Home with rows and the FAB passes', (tester) async {
      final handle = tester.ensureSemantics();
      usePhone(tester);
      await tester.runAsync(() async {
        final notifier = container.read(transactionsProvider.notifier);
        for (final m in ['Swiggy', 'A very long merchant name indeed']) {
          await notifier.add(
            direction: TransactionDirection.debit,
            amountText: '123456.78',
            currency: 'INR',
            merchant: m,
            categoryId: food,
            date: DateTime(2026, 10, 18),
          );
        }
      });
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: BudgetManeApp(registrations: buildRegistrations()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(RecentSlot), findsOneWidget);
      await checkGuidelines(tester);
      handle.dispose();
    });

    testWidgets('the sheet passes and does not overflow', (tester) async {
      final handle = tester.ensureSemantics();
      usePhone(tester);
      await openSheet(tester);
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await checkGuidelines(tester);
      await scrollSheet(tester);
      await checkGuidelines(tester);
      handle.dispose();
    });

    testWidgets('the sheet with USD and every error passes', (tester) async {
      final handle = tester.ensureSemantics();
      usePhone(tester);
      await openSheet(tester);
      await pickCurrency(tester, 'USD');
      await tapInSheet(tester, find.byKey(TransactionSheet.saveKey));
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      expect(find.text(l10n.ledgerAmountInvalid), findsOneWidget);
      expect(find.text(l10n.ledgerCategoryEmpty), findsOneWidget);
      await checkGuidelines(tester);
      await scrollSheet(tester);
      await checkGuidelines(tester);
      handle.dispose();
    });
  });

  group('editing', () {
    /// Adds an entry through the notifier and returns its stored row.
    Future<TransactionRow> seed(
      WidgetTester tester, {
      String amount = '450',
      String currency = 'INR',
      String converted = '',
      ConvertedEntryMode mode = ConvertedEntryMode.rate,
      DateTime? date,
      TransactionDirection direction = TransactionDirection.debit,
    }) async {
      await tester.runAsync(
        () => container
            .read(transactionsProvider.notifier)
            .add(
              direction: direction,
              amountText: amount,
              currency: currency,
              merchant: 'Swiggy',
              categoryId: food,
              date: date ?? DateTime(2026, 10, 15),
              convertedMode: mode,
              convertedText: converted,
            ),
      );
      return (await tester.runAsync(rows))!.single;
    }

    Future<void> openEdit(WidgetTester tester) async {
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: BudgetManeApp(registrations: buildRegistrations()),
        ),
      );
      await tester.pumpAndSettle();
      // The health card sits above the recent rows, so on a small phone at
      // a large text scale the row starts below the fold.
      await tester.ensureVisible(find.byType(TransactionTile));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(TransactionTile));
      await tester.pumpAndSettle();
      expect(find.byType(TransactionSheet), findsOneWidget);
    }

    String fieldText(WidgetTester tester, Key key) => tester
        .widget<EditableText>(
          find.descendant(
            of: find.byKey(key),
            matching: find.byType(EditableText),
          ),
        )
        .controller
        .text;

    testWidgets('a tapped row opens "Edit transaction" prefilled, nothing '
        'focused', (tester) async {
      useTallView(tester);
      final handle = tester.ensureSemantics();
      await seed(tester);
      await openEdit(tester);

      expect(find.text('Edit transaction'), findsOneWidget);
      expect(fieldText(tester, TransactionSheet.amountFieldKey), '450');
      expect(fieldText(tester, TransactionSheet.merchantFieldKey), 'Swiggy');
      expect(hasFocus(tester, TransactionSheet.amountFieldKey), isFalse);
      expect(hasFocus(tester, TransactionSheet.merchantFieldKey), isFalse);
      expect(
        tester.getSemantics(find.byKey(TransactionSheet.debitKey)),
        isSemantics(isSelected: true),
      );
      expect(
        tester.getSemantics(find.byKey(TransactionSheet.categoryKey(food))),
        isSemantics(isSelected: true),
      );
      expect(
        find.bySemanticsLabel(
          l10n.ledgerCurrencySemantics('INR', l10n.settingsCurrencyName('INR')),
        ),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel(l10n.ledgerDateSemantics('Oct 15, 2026')),
        findsOneWidget,
      );
      expect(find.byKey(TransactionSheet.deleteKey), findsOneWidget);
      handle.dispose();
    });

    testWidgets('a foreign entry prefills the charged amount exactly', (
      tester,
    ) async {
      useTallView(tester);
      await seed(
        tester,
        amount: '10',
        currency: 'USD',
        converted: '831.5',
        mode: ConvertedEntryMode.charged,
      );
      await openEdit(tester);
      expect(fieldText(tester, TransactionSheet.amountFieldKey), '10');
      expect(fieldText(tester, TransactionSheet.convertedFieldKey), '831.50');
      expect(find.text(l10n.ledgerChargedHint('INR')), findsOneWidget);
    });

    testWidgets('Save stores the edit and keeps the immutable fields', (
      tester,
    ) async {
      useTallView(tester);
      final before = await seed(tester);
      await openEdit(tester);
      await tester.enterText(
        find.byKey(TransactionSheet.amountFieldKey),
        '500',
      );
      await tapInSheet(tester, find.byKey(TransactionSheet.saveKey));

      expect(find.byType(TransactionSheet), findsNothing);
      expect(inRecent('−₹500'), findsOneWidget);
      final after = (await tester.runAsync(rows))!.single;
      expect(after.id, before.id);
      expect(after.amountMinor, 50000);
      expect(after.createdAt, before.createdAt);
      expect(after.occurredAt, before.occurredAt);
      expect(after.origin, before.origin);
      expect(after.status, before.status);
    });

    testWidgets('a blank merchant keeps the sheet open and writes nothing', (
      tester,
    ) async {
      useTallView(tester);
      final before = await seed(tester);
      await openEdit(tester);
      await tester.enterText(
        find.byKey(TransactionSheet.merchantFieldKey),
        '  ',
      );
      await tapInSheet(tester, find.byKey(TransactionSheet.saveKey));
      expect(find.text(l10n.ledgerMerchantEmpty), findsOneWidget);
      expect(find.byType(TransactionSheet), findsOneWidget);
      expect((await tester.runAsync(rows))!.single, before);
    });

    testWidgets('a row deleted elsewhere shows ledgerSaveFailed', (
      tester,
    ) async {
      useTallView(tester);
      final before = await seed(tester);
      await openEdit(tester);
      await tester.runAsync(
        () => container.read(transactionsProvider.notifier).delete(before.id),
      );
      await tapInSheet(tester, find.byKey(TransactionSheet.saveKey));
      expect(find.byType(TransactionSheet), findsOneWidget);
      expect(find.byKey(TransactionSheet.saveFailedKey), findsOneWidget);
    });

    testWidgets('Delete closes the sheet, removes the row and Undo brings it '
        'back', (tester) async {
      useTallView(tester);
      final before = await seed(tester);
      await openEdit(tester);
      await tapInSheet(tester, find.byKey(TransactionSheet.deleteKey));

      expect(find.byType(TransactionSheet), findsNothing);
      expect(find.byType(TransactionTile), findsNothing);
      expect(await tester.runAsync(rows), isEmpty);
      expect(find.text(l10n.ledgerDeleted), findsOneWidget);

      await tester.tap(find.text(l10n.ledgerUndo));
      await tester.pumpAndSettle();
      expect((await tester.runAsync(rows))!.single, before);
      expect(find.byType(TransactionTile), findsOneWidget);
    });

    testWidgets('a failed delete stays in the sheet with ledgerDeleteFailed', (
      tester,
    ) async {
      useTallView(tester);
      await seed(tester);
      await openEdit(tester);
      await tester.runAsync(() => failTransactionDeletes(db));
      await tapInSheet(tester, find.byKey(TransactionSheet.deleteKey));
      expect(find.byType(TransactionSheet), findsOneWidget);
      expect(find.byKey(TransactionSheet.deleteFailedKey), findsOneWidget);
      expect(find.text(l10n.ledgerDeleteFailed), findsOneWidget);
      expect(await tester.runAsync(rows), hasLength(1));
    });

    testWidgets('a credit opens on Credit and saves untouched as a credit', (
      tester,
    ) async {
      useTallView(tester);
      final handle = tester.ensureSemantics();
      final before = await seed(tester, direction: TransactionDirection.credit);
      await openEdit(tester);
      expect(
        tester.getSemantics(find.byKey(TransactionSheet.creditKey)),
        isSemantics(isSelected: true),
      );
      await tapInSheet(tester, find.byKey(TransactionSheet.saveKey));
      expect(find.byType(TransactionSheet), findsNothing);
      final after = (await tester.runAsync(rows))!.single;
      expect(after.direction, 'credit');
      expect(after, before);
      handle.dispose();
    });

    testWidgets('an archived category stays a chip after picking another', (
      tester,
    ) async {
      useTallView(tester);
      final handle = tester.ensureSemantics();
      await seed(tester);
      final groceries = (await tester.runAsync(
        () => db.select(db.categories).get(),
      ))!.singleWhere((c) => c.slug == 'groceries').id;
      await tester.runAsync(
        () => container.read(categoryRepositoryProvider).archive(food, now),
      );
      await openEdit(tester);
      final archived = find.byKey(TransactionSheet.categoryKey(food));
      expect(archived, findsOneWidget);
      expect(tester.getSemantics(archived), isSemantics(isSelected: true));

      await tapInSheet(
        tester,
        find.byKey(TransactionSheet.categoryKey(groceries)),
      );
      expect(archived, findsOneWidget);
      expect(tester.getSemantics(archived), isSemantics(isSelected: false));
      handle.dispose();
    });

    testWidgets('at a text scale of 2.0 the edit sheet passes', (tester) async {
      TestWidgetsFlutterBinding
              .instance
              .platformDispatcher
              .textScaleFactorTestValue =
          2.0;
      addTearDown(
        TestWidgetsFlutterBinding
            .instance
            .platformDispatcher
            .clearTextScaleFactorTestValue,
      );
      tester.view.devicePixelRatio = 3;
      tester.view.physicalSize = const Size(360 * 3, 740 * 3);
      addTearDown(tester.view.reset);
      final handle = tester.ensureSemantics();
      await seed(
        tester,
        amount: '10',
        currency: 'USD',
        converted: '831.5',
        mode: ConvertedEntryMode.charged,
      );
      await openEdit(tester);
      for (var i = 0; i < 2; i++) {
        expect(tester.takeException(), isNull);
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await tester.drag(
          find.byType(TransactionSheet),
          const Offset(0, -3000),
          warnIfMissed: false,
        );
        await tester.pumpAndSettle();
      }
      expect(find.byKey(TransactionSheet.deleteKey), findsOneWidget);
      handle.dispose();
    });
  });
}
