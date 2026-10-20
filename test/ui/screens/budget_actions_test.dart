import 'dart:async';

import 'package:budgetmane/data/db/app_database.dart';
import 'package:budgetmane/data/errors/budget_errors.dart';
import 'package:budgetmane/data/errors/data_error.dart';
import 'package:budgetmane/domain/budget/model/budget.dart';
import 'package:budgetmane/domain/budget/model/budget_limit.dart';
import 'package:budgetmane/domain/budget/model/budget_reset.dart';
import 'package:budgetmane/domain/ledger/model/transaction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_direction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_origin.dart';
import 'package:budgetmane/domain/ledger/model/transaction_status.dart';
import 'package:budgetmane/domain/money/model/money.dart';
import 'package:budgetmane/l10n/app_localizations.dart';
import 'package:budgetmane/main.dart';
import 'package:budgetmane/state/budget/budget_repository_provider.dart';
import 'package:budgetmane/state/budget/budgets_provider.dart';
import 'package:budgetmane/state/categories/categories_provider.dart';
import 'package:budgetmane/state/clock_provider.dart';
import 'package:budgetmane/state/database_provider.dart';
import 'package:budgetmane/state/transactions/transactions_provider.dart';
import 'package:budgetmane/ui/screens/budget_detail/budget_detail_screen.dart';
import 'package:budgetmane/ui/screens/budget_sheet/budget_sheet.dart';
import 'package:budgetmane/ui/screens/budgets/budgets_screen.dart';
import 'package:budgetmane/ui/screens/home/health_card.dart';
import 'package:budgetmane/ui/screens/settings/currency_sheet.dart';
import 'package:budgetmane/ui/screens/transaction_sheet/transaction_sheet_parts.dart';
import 'package:budgetmane/ui/shell/registrations.dart';
import 'package:budgetmane/ui/widgets/status_chip.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../support/fixed_clock.dart';
import '../../support/onboarded.dart';
import '../../support/still_clock_tick.dart';
import '../../support/test_database.dart';
import '../shell/shell_harness.dart' show english;

int istMs(int y, int m, int d, [int h = 0, int min = 0]) =>
    localMs(ist, y, m, d, h, min);

/// A [BudgetsNotifier] whose limit, reset and end writes always fail in
/// storage.
class _Failing extends BudgetsNotifier {
  @override
  Future<BudgetLimit> updateLimit(String budgetId, Money limit) async =>
      throw DataError(BudgetEnded(budgetId));

  @override
  Future<BudgetReset> reset(String budgetId) async =>
      throw DataError(BudgetEnded(budgetId));

  @override
  Future<Budget> end(String budgetId) async =>
      throw DataError(BudgetEnded(budgetId));
}

Completer<void> _gate = Completer<void>();

/// A [BudgetsNotifier] whose reset waits on [_gate], then reports success
/// without writing.
class _GatedReset extends BudgetsNotifier {
  @override
  Future<BudgetReset> reset(String budgetId) async {
    await _gate.future;
    return BudgetReset(budgetId: budgetId, at: 0);
  }
}

void main() {
  // 2026-10-20 09:00 IST, period start day 1.
  final now = istMs(2026, 10, 20, 9);
  final september = istMs(2026, 9, 1);
  final october = istMs(2026, 10, 1);
  late AppLocalizations l10n;
  late AppDatabase db;
  late MutableClock clock;
  late ProviderContainer container;
  late Map<String, String> ids;

  setUpAll(() async {
    l10n = await english();
    WidgetController.hitTestWarningShouldBeFatal = true;
  });

  Future<void> start([List<Override> extra = const []]) async {
    db = openTestDatabase();
    clock = MutableClock(now, offsetAt: fixedZone(ist));
    container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        clockProvider.overrideWithValue(clock),
        stillClockTickOverride(),
        ...extra,
      ],
    );
    await container.read(categoryRepositoryProvider).seedIfEmpty();
    await markOnboarded(container);
    ids = {for (final c in await db.select(db.categories).get()) c.slug: c.id};
  }

  setUp(start);

  tearDown(() async {
    container.dispose();
    await db.close();
  });

  /// Replaces the container with one that also has [extra].
  Future<void> restart(List<Override> extra) async {
    container.dispose();
    await db.close();
    await start(extra);
  }

  void useTallView(WidgetTester tester) {
    tester.view.devicePixelRatio = 2;
    tester.view.physicalSize = const Size(400 * 2, 1800 * 2);
    addTearDown(tester.view.reset);
  }

  /// Starts the Food INR budget of ₹8,000 on 2026-09-01.
  Future<Budget> food(WidgetTester tester, {bool carry = false}) => tester
      .runAsync(() async {
        final previous = clock.now;
        clock.now = september;
        try {
          return await container
              .read(budgetRepositoryProvider)
              .create(
                categoryId: ids['food']!,
                limit: Money(800000, 'INR'),
                carryPenalty: carry,
              );
        } finally {
          clock.now = previous;
        }
      })
      .then((b) => b!);

  var txCount = 0;
  Future<void> spend(WidgetTester tester, int rupees, {int? on}) async {
    final at = on ?? istMs(2026, 10, 19, 12);
    final t = Transaction(
      id: 'tx-${txCount++}',
      direction: TransactionDirection.debit,
      amount: Money(rupees * 100, 'INR'),
      merchant: 'Shop',
      categoryId: ids['food']!,
      occurredAt: at,
      createdAt: at,
      origin: TransactionOrigin.manual,
      status: TransactionStatus.manual,
    );
    await tester.runAsync(
      () => container.read(transactionRepositoryProvider).restore(t),
    );
  }

  Future<void> settle(WidgetTester tester) async {
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.pumpAndSettle();
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> openApp(WidgetTester tester) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: BudgetManeApp(registrations: buildRegistrations()),
      ),
    );
    await settle(tester);
  }

  Future<void> openBudgets(WidgetTester tester) async {
    await openApp(tester);
    await tester.tap(find.text(l10n.budgetTab));
    await tester.pumpAndSettle();
  }

  Future<void> openDetail(WidgetTester tester, Budget b) async {
    await openBudgets(tester);
    await tester.tap(find.byKey(BudgetsScreen.cardKey(b.id)));
    await settle(tester);
    expect(find.byType(BudgetDetailScreen), findsOneWidget);
  }

  Future<void> openEdit(WidgetTester tester, Budget b) async {
    await openDetail(tester, b);
    await tester.tap(find.byKey(BudgetDetailScreen.editLimitKey));
    await tester.pumpAndSettle();
    expect(find.byType(BudgetSheet), findsOneWidget);
  }

  String textOf(WidgetTester tester, Key key) =>
      tester.widget<Text>(find.byKey(key)).data!;

  String limitText(WidgetTester tester) => tester
      .widget<TextField>(find.byKey(BudgetSheet.limitFieldKey))
      .controller!
      .text;

  Future<int> limitCount(WidgetTester tester) async =>
      (await tester.runAsync(() => db.select(db.budgetLimits).get()))!.length;

  Finder inRow(int startUtcMs, Finder f) => find.descendant(
    of: find.byKey(BudgetDetailScreen.pastRowKey(startUtcMs)),
    matching: f,
  );

  Finder chipText(int startUtcMs, String label) => inRow(
    startUtcMs,
    find.descendant(of: find.byType(StatusChip), matching: find.text(label)),
  );

  group('Edit limit', () {
    testWidgets('8000 → 9000, confirmed: a new version from now; the hero '
        'shows the new max HP; September keeps ₹8,000 (matrix: edit '
        'limit)', (tester) async {
      useTallView(tester);
      final b = await food(tester);
      await openEdit(tester, b);

      expect(find.text(l10n.budgetEditLimit), findsWidgets);
      expect(limitText(tester), '8000');
      expect(
        find.descendant(
          of: find.byKey(BudgetSheet.saveKey),
          matching: find.text(l10n.budgetLimitSave),
        ),
        findsOneWidget,
      );
      expect(find.byKey(BudgetSheet.carryKey), findsNothing);

      await tester.enterText(find.byKey(BudgetSheet.limitFieldKey), '9000');
      await tap(tester, find.byKey(BudgetSheet.saveKey));
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.text(l10n.budgetLimitConfirm), findsOneWidget);
      expect(find.text(l10n.budgetLimitApply), findsOneWidget);

      await tap(tester, find.byKey(BudgetSheet.confirmKey));
      await settle(tester);
      expect(find.byType(BudgetSheet), findsNothing);
      expect(find.byType(AlertDialog), findsNothing);

      final limits = await tester.runAsync(
        () => db.select(db.budgetLimits).get(),
      );
      expect([for (final l in limits!) l.limitMinor], [800000, 900000]);
      expect(limits.last.effectiveFrom, now);
      expect(textOf(tester, BudgetDetailScreen.heroKey), '₹9,000');
      expect(
        textOf(tester, BudgetDetailScreen.summaryKey),
        startsWith('left of ₹9,000'),
      );
      expect(
        inRow(september, find.textContaining('Limit ₹8,000')),
        findsOneWidget,
      );
    });

    testWidgets('the category is text and the currency is locked: no tap, no '
        'caret, not a button (matrix: currency locked)', (tester) async {
      final handle = tester.ensureSemantics();
      useTallView(tester);
      final b = await food(tester);
      await openEdit(tester, b);

      expect(textOf(tester, BudgetSheet.editCategoryKey), 'Food & dining');
      expect(find.byType(TransactionCategoryChip), findsNothing);
      final currency = find.byKey(BudgetSheet.currencyKey);
      expect(tester.widget<TransactionPickerField>(currency).onTap, isNull);
      expect(
        find.descendant(
          of: currency,
          matching: find.byIcon(PhosphorIconsRegular.caretDown),
        ),
        findsNothing,
      );
      expect(
        tester.getSemantics(currency),
        isSemantics(
          label: l10n.budgetCurrencySemantics(
            'INR',
            l10n.settingsCurrencyName('INR'),
          ),
          isButton: false,
          hasTapAction: false,
        ),
      );
      await tester.tap(currency, warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.byType(CurrencySheet), findsNothing);
      handle.dispose();
    });

    testWidgets('Cancel keeps the sheet open and writes nothing (matrix: '
        'cancel edit)', (tester) async {
      useTallView(tester);
      final b = await food(tester);
      await openEdit(tester, b);
      await tester.enterText(find.byKey(BudgetSheet.limitFieldKey), '9000');
      await tap(tester, find.byKey(BudgetSheet.saveKey));
      await tap(tester, find.byKey(BudgetSheet.cancelKey));
      await settle(tester);
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byType(BudgetSheet), findsOneWidget);
      expect(await limitCount(tester), 1);
    });

    testWidgets('an unchanged limit closes with no dialog and no version '
        '(matrix: unchanged limit)', (tester) async {
      useTallView(tester);
      final b = await food(tester);
      await openEdit(tester, b);
      await tester.tap(find.byKey(BudgetSheet.saveKey));
      await tester.pump();
      expect(find.byType(AlertDialog), findsNothing);
      await settle(tester);
      expect(find.byType(BudgetSheet), findsNothing);
      expect(find.byType(BudgetDetailScreen), findsOneWidget);
      expect(await limitCount(tester), 1);
    });

    for (final text in ['0', 'abc']) {
      testWidgets('"$text" shows budgetLimitInvalid inline with no dialog '
          '(matrix: bad limit)', (tester) async {
        useTallView(tester);
        final b = await food(tester);
        await openEdit(tester, b);
        await tester.enterText(find.byKey(BudgetSheet.limitFieldKey), text);
        await tap(tester, find.byKey(BudgetSheet.saveKey));
        expect(find.byType(AlertDialog), findsNothing);
        expect(find.text(l10n.budgetLimitInvalid), findsOneWidget);
        expect(find.byType(BudgetSheet), findsOneWidget);
        expect(await limitCount(tester), 1);
      });
    }

    testWidgets('a failed write shows budgetLimitSaveFailed; the sheet stays '
        'open', (tester) async {
      await restart([budgetsProvider.overrideWith(_Failing.new)]);
      useTallView(tester);
      final b = await food(tester);
      await openEdit(tester, b);
      await tester.enterText(find.byKey(BudgetSheet.limitFieldKey), '9000');
      await tap(tester, find.byKey(BudgetSheet.saveKey));
      await tap(tester, find.byKey(BudgetSheet.confirmKey));
      await settle(tester);
      expect(find.byType(BudgetSheet), findsOneWidget);
      expect(find.text(l10n.budgetLimitSaveFailed), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(
              find.descendant(
                of: find.byKey(BudgetSheet.saveKey),
                matching: find.byType(FilledButton),
              ),
            )
            .onPressed,
        isNotNull,
      );
    });
  });

  group('Reset', () {
    testWidgets('confirmed: a full bar from now and a past row Oct 1 – Oct 20 '
        '(matrix: reset)', (tester) async {
      useTallView(tester);
      final b = await food(tester);
      await spend(tester, 5000);
      await openDetail(tester, b);
      expect(textOf(tester, BudgetDetailScreen.heroKey), '₹3,000');

      await tap(tester, find.byKey(BudgetDetailScreen.resetKey));
      expect(find.text(l10n.budgetResetConfirm), findsOneWidget);
      expect(find.byType(DatePickerDialog), findsNothing);
      expect(find.byType(TimePickerDialog), findsNothing);
      expect(find.byType(CalendarDatePicker), findsNothing);
      expect(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text(l10n.budgetReset),
        ),
        findsOneWidget,
      );
      await tap(tester, find.byKey(BudgetDetailScreen.confirmKey));
      await settle(tester);

      final resets = await tester.runAsync(
        () => db.select(db.budgetResets).get(),
      );
      expect(resets!.single.at, now);
      expect(textOf(tester, BudgetDetailScreen.heroKey), '₹8,000');
      expect(find.byKey(BudgetDetailScreen.carriedKey), findsNothing);
      final row = find.byKey(BudgetDetailScreen.pastRowKey(october));
      expect(row, findsOneWidget);
      expect(inRow(october, find.text('Oct 1 – Oct 20')), findsOneWidget);
      // The reset-ended period closed today, so its grace window is open.
      expect(chipText(october, l10n.budgetStatusInGrace), findsOneWidget);
      expect(find.byKey(BudgetDetailScreen.actionErrorKey), findsNothing);
    });

    testWidgets('clears carry: max HP is the limit and the carried line goes '
        '(matrix: reset clears carry)', (tester) async {
      useTallView(tester);
      final b = await food(tester, carry: true);
      await spend(tester, 9200, on: istMs(2026, 9, 15, 12));
      await openDetail(tester, b);
      expect(find.byKey(BudgetDetailScreen.carriedKey), findsOneWidget);
      expect(
        textOf(tester, BudgetDetailScreen.summaryKey),
        startsWith('left of ₹6,800'),
      );

      await tap(tester, find.byKey(BudgetDetailScreen.resetKey));
      await tap(tester, find.byKey(BudgetDetailScreen.confirmKey));
      await settle(tester);
      expect(find.byKey(BudgetDetailScreen.carriedKey), findsNothing);
      expect(
        textOf(tester, BudgetDetailScreen.summaryKey),
        startsWith('left of ₹8,000'),
      );
    });

    testWidgets('Cancel writes nothing', (tester) async {
      useTallView(tester);
      final b = await food(tester);
      await openDetail(tester, b);
      await tap(tester, find.byKey(BudgetDetailScreen.resetKey));
      await tap(tester, find.byKey(BudgetDetailScreen.cancelKey));
      await settle(tester);
      expect(
        await tester.runAsync(() => db.select(db.budgetResets).get()),
        isEmpty,
      );
    });

    testWidgets('Reset and End are disabled while a reset runs', (
      tester,
    ) async {
      _gate = Completer<void>();
      await restart([budgetsProvider.overrideWith(_GatedReset.new)]);
      useTallView(tester);
      final b = await food(tester);
      await openDetail(tester, b);
      await tap(tester, find.byKey(BudgetDetailScreen.resetKey));
      await tap(tester, find.byKey(BudgetDetailScreen.confirmKey));

      VoidCallback? onPressed(Key key) => tester
          .widget<FilledButton>(
            find.descendant(
              of: find.byKey(key),
              matching: find.byType(FilledButton),
            ),
          )
          .onPressed;
      expect(onPressed(BudgetDetailScreen.resetKey), isNull);
      expect(onPressed(BudgetDetailScreen.endKey), isNull);
      expect(
        tester
            .widget<TextButton>(find.byKey(BudgetDetailScreen.editLimitKey))
            .onPressed,
        isNull,
      );

      _gate.complete();
      await settle(tester);
      expect(onPressed(BudgetDetailScreen.resetKey), isNotNull);
      expect(onPressed(BudgetDetailScreen.endKey), isNotNull);
      expect(
        tester
            .widget<TextButton>(find.byKey(BudgetDetailScreen.editLimitKey))
            .onPressed,
        isNotNull,
      );
    });

    testWidgets('a failure shows budgetActionFailed in a live region', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await restart([budgetsProvider.overrideWith(_Failing.new)]);
      useTallView(tester);
      final b = await food(tester);
      await openDetail(tester, b);
      await tap(tester, find.byKey(BudgetDetailScreen.resetKey));
      await tap(tester, find.byKey(BudgetDetailScreen.confirmKey));
      await settle(tester);
      expect(
        textOf(tester, BudgetDetailScreen.actionErrorKey),
        l10n.budgetActionFailed,
      );
      expect(
        tester.getSemantics(find.byKey(BudgetDetailScreen.actionErrorKey)),
        isSemantics(label: l10n.budgetActionFailed, isLiveRegion: true),
      );
      expect(find.byType(BudgetDetailScreen), findsOneWidget);
      handle.dispose();
    });
  });

  group('End', () {
    testWidgets('confirmed: detail pops, the card and Home bar go, Food is '
        'offered again and "Ended budgets" lists it (matrix: end)', (
      tester,
    ) async {
      useTallView(tester);
      final b = await food(tester);
      await openDetail(tester, b);
      await tap(tester, find.byKey(BudgetDetailScreen.endKey));
      expect(find.text(l10n.budgetEndConfirm), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text(l10n.budgetEnd),
        ),
        findsOneWidget,
      );
      await tap(tester, find.byKey(BudgetDetailScreen.confirmKey));
      await settle(tester);

      expect(find.byType(BudgetDetailScreen), findsNothing);
      expect(find.byType(BudgetsScreen).hitTestable(), findsOneWidget);
      expect(find.byKey(BudgetsScreen.cardKey(b.id)), findsNothing);
      final row = find.byKey(BudgetsScreen.endedRowKey(b.id));
      expect(row, findsOneWidget);
      expect(
        find.descendant(of: row, matching: find.text('Sep 1 – Oct 20')),
        findsOneWidget,
      );
      final rows = await tester.runAsync(() => db.select(db.budgets).get());
      expect(rows!.single.endedAt, now);

      await tap(tester, find.byKey(BudgetsScreen.newKey));
      expect(find.byKey(BudgetSheet.categoryKey(ids['food']!)), findsOneWidget);
      Navigator.of(tester.element(find.byType(BudgetSheet))).pop();
      await tester.pumpAndSettle();

      await tester.tap(find.text(l10n.appTabHome));
      await settle(tester);
      expect(find.byKey(HealthCard.barKey(b.id)), findsNothing);
    });

    testWidgets('Cancel changes nothing (matrix: cancel end)', (tester) async {
      useTallView(tester);
      final b = await food(tester);
      await openDetail(tester, b);
      await tap(tester, find.byKey(BudgetDetailScreen.endKey));
      await tap(tester, find.byKey(BudgetDetailScreen.cancelKey));
      await settle(tester);
      expect(find.byType(BudgetDetailScreen), findsOneWidget);
      final rows = await tester.runAsync(() => db.select(db.budgets).get());
      expect(rows!.single.endedAt, isNull);
    });

    testWidgets('a failure shows budgetActionFailed and the route stays', (
      tester,
    ) async {
      await restart([budgetsProvider.overrideWith(_Failing.new)]);
      useTallView(tester);
      final b = await food(tester);
      await openDetail(tester, b);
      await tap(tester, find.byKey(BudgetDetailScreen.endKey));
      await tap(tester, find.byKey(BudgetDetailScreen.confirmKey));
      await settle(tester);
      expect(find.byType(BudgetDetailScreen), findsOneWidget);
      expect(find.text(l10n.budgetActionFailed), findsOneWidget);
    });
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

    void usePhone(WidgetTester tester) {
      tester.view.devicePixelRatio = 3;
      tester.view.physicalSize = const Size(360 * 3, 740 * 3);
      addTearDown(tester.view.reset);
    }

    Future<void> check(WidgetTester tester) async {
      expect(tester.takeException(), isNull);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));
    }

    testWidgets('the detail with its actions and the failure line holds', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await restart([budgetsProvider.overrideWith(_Failing.new)]);
      usePhone(tester);
      final b = await food(tester);
      await openDetail(tester, b);
      expect(find.byKey(BudgetDetailScreen.editLimitKey), findsOneWidget);
      await check(tester);
      final end = find.byKey(BudgetDetailScreen.endKey);
      await tester.dragUntilVisible(
        end,
        find.byType(BudgetDetailScreen),
        const Offset(0, -300),
      );
      await tester.pumpAndSettle();
      await check(tester);
      await tap(tester, end);
      await tap(tester, find.byKey(BudgetDetailScreen.confirmKey));
      await settle(tester);
      await tester.ensureVisible(find.byKey(BudgetDetailScreen.actionErrorKey));
      await tester.pumpAndSettle();
      await check(tester);
      handle.dispose();
    });

    testWidgets('the edit sheet and its dialog hold', (tester) async {
      final handle = tester.ensureSemantics();
      usePhone(tester);
      final b = await food(tester);
      await openEdit(tester, b);
      await check(tester);
      await tester.enterText(find.byKey(BudgetSheet.limitFieldKey), '0');
      await tap(tester, find.byKey(BudgetSheet.saveKey));
      expect(find.text(l10n.budgetLimitInvalid), findsOneWidget);
      await check(tester);
      await tester.enterText(find.byKey(BudgetSheet.limitFieldKey), '9000');
      await tap(tester, find.byKey(BudgetSheet.saveKey));
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(tester.takeException(), isNull);
      handle.dispose();
    });
  });
}
