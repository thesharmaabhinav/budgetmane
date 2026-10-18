import 'package:budgetmane/data/db/app_database.dart';
import 'package:budgetmane/domain/ledger/model/transaction_direction.dart';
import 'package:budgetmane/l10n/app_localizations.dart';
import 'package:budgetmane/main.dart';
import 'package:budgetmane/state/categories/categories_provider.dart';
import 'package:budgetmane/state/clock_provider.dart';
import 'package:budgetmane/state/database_provider.dart';
import 'package:budgetmane/state/transactions/transactions_provider.dart';
import 'package:budgetmane/ui/screens/home/recent_slot.dart';
import 'package:budgetmane/ui/shell/registrations.dart';
import 'package:budgetmane/ui/theme/app_colors.dart';
import 'package:budgetmane/ui/theme/app_theme.dart';
import 'package:budgetmane/ui/theme/category_palette.dart';
import 'package:budgetmane/ui/widgets/transaction_row.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fixed_clock.dart';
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
        clockProvider.overrideWithValue(
          FixedClock(now, offsetAt: fixedZone(ist)),
        ),
      ],
    );
    await container.read(categoryRepositoryProvider).seedIfEmpty();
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

  Color textColor(WidgetTester tester, String text) =>
      tester.widget<Text>(find.text(text)).style!.color!;

  testWidgets('an empty ledger shows ledgerRecentEmpty under RECENT', (
    tester,
  ) async {
    await pumpHome(tester);
    expect(find.text(l10n.ledgerRecent.toUpperCase()), findsOneWidget);
    expect(find.byKey(RecentSlot.emptyKey), findsOneWidget);
    expect(find.text('Nothing logged yet. Add one.'), findsOneWidget);
    expect(find.byType(TransactionTile), findsNothing);
  });

  testWidgets('a debit reads "spent ₹450 at Swiggy" and shows −₹450 in debit '
      'with tabular figures', (tester) async {
    final handle = tester.ensureSemantics();
    await add(tester);
    await pumpHome(tester);

    expect(find.byKey(RecentSlot.emptyKey), findsNothing);
    expect(find.bySemanticsLabel('spent ₹450 at Swiggy'), findsOneWidget);
    expect(find.text('−₹450'), findsOneWidget);
    final style = tester.widget<Text>(find.text('−₹450')).style!;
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
    expect(find.text('−₹831.50'), findsOneWidget);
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
}
