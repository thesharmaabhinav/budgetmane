import 'package:budgetmane/data/db/app_database.dart';
import 'package:budgetmane/l10n/app_localizations.dart';
import 'package:budgetmane/main.dart';
import 'package:budgetmane/state/categories/categories_provider.dart';
import 'package:budgetmane/state/clock_provider.dart';
import 'package:budgetmane/state/database_provider.dart';
import 'package:budgetmane/ui/screens/categories/categories_screen.dart';
import 'package:budgetmane/ui/screens/categories/category_sheet.dart';
import 'package:budgetmane/ui/screens/you/you_screen.dart';
import 'package:budgetmane/ui/shell/registrations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../data/repositories/category_repository_test.dart'
    show failCategoryWrites, insertBudget, insertTransaction;
import '../../support/fixed_clock.dart';
import '../../support/onboarded.dart';
import '../../support/still_clock_tick.dart';
import '../../support/test_database.dart';
import '../shell/shell_harness.dart' show english;

void main() {
  const now = 1760000000000;
  late AppLocalizations l10n;
  late AppDatabase db;
  late ProviderContainer container;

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
        clockProvider.overrideWithValue(FixedClock(now)),
      ],
    );
    await container.read(categoryRepositoryProvider).seedIfEmpty();
    await markOnboarded(container);
  });

  tearDown(() async {
    container.dispose();
    await db.close();
  });

  /// A tall phone, so every row and the whole sheet fit above the nav pill.
  void useTallView(WidgetTester tester) {
    tester.view.devicePixelRatio = 2;
    tester.view.physicalSize = const Size(400 * 2, 1400 * 2);
    addTearDown(tester.view.reset);
  }

  Future<void> openCategories(WidgetTester tester) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: BudgetManeApp(registrations: buildRegistrations()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.appTabYou));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.appYouCategories));
    await tester.pumpAndSettle();
  }

  Future<CategoryRow> rowBySlug(String slug) async =>
      (await db.select(db.categories).get()).singleWhere((r) => r.slug == slug);

  Future<void> tapInSheet(WidgetTester tester, Finder finder) async {
    // Let a focused field scroll its caret into view first.
    await tester.pumpAndSettle();
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Finder inSheet(Finder matching) =>
      find.descendant(of: find.byType(CategorySheet), matching: matching);

  testWidgets('You shows Categories; it lists the seeds and Back returns', (
    tester,
  ) async {
    useTallView(tester);
    await openCategories(tester);
    expect(find.byType(CategoriesScreen), findsOneWidget);
    expect(find.text(l10n.categoriesTitle), findsOneWidget);
    expect(find.text(l10n.categoriesAdd), findsOneWidget);
    for (final name in [
      'Food & dining',
      'Groceries',
      'Travel',
      'Bills',
      'Shopping',
      'Health',
      'Entertainment',
      'Transfers',
    ]) {
      expect(find.text(name), findsOneWidget, reason: name);
    }
    expect(find.text(l10n.categoriesArchivedGroup.toUpperCase()), findsNothing);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(CategoriesScreen), findsNothing);
    expect(find.byType(YouScreen), findsOneWidget);
  });

  testWidgets('adding Coffee with the cup icon and rose swatch lists it', (
    tester,
  ) async {
    useTallView(tester);
    await openCategories(tester);
    await tester.tap(find.byKey(CategoriesScreen.addRowKey));
    await tester.pumpAndSettle();
    expect(find.byType(CategorySheet), findsOneWidget);
    expect(find.byKey(CategorySheet.archiveKey), findsNothing);
    expect(find.byKey(CategorySheet.deleteKey), findsNothing);

    await tester.enterText(find.byKey(CategorySheet.nameFieldKey), 'Coffee');
    await tapInSheet(tester, find.byKey(CategorySheet.iconKey('coffee')));
    await tapInSheet(tester, find.byKey(CategorySheet.colorKey('cat-rose')));
    await tapInSheet(tester, find.byKey(CategorySheet.saveKey));

    expect(find.byType(CategorySheet), findsNothing);
    expect(find.text('Coffee'), findsOneWidget);
    final coffee = container
        .read(activeCategoriesProvider)
        .value!
        .singleWhere((c) => c.name == 'Coffee');
    expect(coffee.slug, 'coffee');
    expect(coffee.iconKey, 'coffee');
    expect(coffee.colorToken, 'cat-rose');
  });

  testWidgets('a blank or duplicate name shows inline; the sheet stays', (
    tester,
  ) async {
    useTallView(tester);
    await openCategories(tester);
    await tester.tap(find.byKey(CategoriesScreen.addRowKey));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(CategorySheet.nameFieldKey), '   ');
    await tapInSheet(tester, find.byKey(CategorySheet.saveKey));
    expect(find.byType(CategorySheet), findsOneWidget);
    expect(find.text(l10n.categoriesNameEmpty), findsOneWidget);

    await tester.enterText(find.byKey(CategorySheet.nameFieldKey), 'groceries');
    await tapInSheet(tester, find.byKey(CategorySheet.saveKey));
    expect(find.byType(CategorySheet), findsOneWidget);
    expect(find.text(l10n.categoriesNameEmpty), findsNothing);
    expect(find.text(l10n.categoriesNameDuplicate), findsOneWidget);
    expect(await db.select(db.categories).get(), hasLength(9));
  });

  testWidgets('renaming Travel to Trips keeps the slug', (tester) async {
    useTallView(tester);
    await openCategories(tester);
    final travel = await rowBySlug('travel');
    await tester.tap(find.byKey(CategoriesScreen.rowKey(travel.id)));
    await tester.pumpAndSettle();
    expect(inSheet(find.text('Travel')), findsWidgets);

    await tester.enterText(find.byKey(CategorySheet.nameFieldKey), 'Trips');
    await tapInSheet(tester, find.byKey(CategorySheet.saveKey));

    expect(find.byType(CategorySheet), findsNothing);
    expect(find.text('Trips'), findsOneWidget);
    expect(find.text('Travel'), findsNothing);
    final renamed = await rowBySlug('travel');
    expect(renamed.name, 'Trips');
    expect(renamed.id, travel.id);
  });

  testWidgets('archiving Shopping moves it to Archived; Restore returns it', (
    tester,
  ) async {
    useTallView(tester);
    await openCategories(tester);
    final shopping = await rowBySlug('shopping');
    await tester.tap(find.byKey(CategoriesScreen.rowKey(shopping.id)));
    await tester.pumpAndSettle();
    await tapInSheet(tester, find.byKey(CategorySheet.archiveKey));

    expect(find.byType(CategorySheet), findsNothing);
    expect(
      find.text(l10n.categoriesArchivedGroup.toUpperCase()),
      findsOneWidget,
    );
    expect((await rowBySlug('shopping')).archivedAt, now);
    expect(
      container.read(activeCategoriesProvider).value!.map((c) => c.slug),
      isNot(contains('shopping')),
    );
    expect(await db.select(db.categories).get(), hasLength(9));

    await tester.tap(find.byKey(CategoriesScreen.rowKey(shopping.id)));
    await tester.pumpAndSettle();
    expect(find.byKey(CategorySheet.archiveKey), findsNothing);
    await tapInSheet(tester, find.byKey(CategorySheet.restoreKey));

    expect(find.text(l10n.categoriesArchivedGroup.toUpperCase()), findsNothing);
    expect((await rowBySlug('shopping')).archivedAt, isNull);
    expect(
      container.read(activeCategoriesProvider).value!.map((c) => c.slug),
      contains('shopping'),
    );
  });

  testWidgets('archiving Transfers is refused inline; the sheet stays', (
    tester,
  ) async {
    useTallView(tester);
    await openCategories(tester);
    final transfers = await rowBySlug('transfers');
    await tester.tap(find.byKey(CategoriesScreen.rowKey(transfers.id)));
    await tester.pumpAndSettle();
    expect(
      find.byKey(CategorySheet.deleteKey),
      findsNothing,
      reason: 'transfers is never deletable',
    );
    await tapInSheet(tester, find.byKey(CategorySheet.archiveKey));

    expect(find.byType(CategorySheet), findsOneWidget);
    expect(find.text(l10n.categoriesRefusedTransfers), findsOneWidget);
    expect((await rowBySlug('transfers')).archivedAt, isNull);
  });

  testWidgets('archiving a category with an active budget shows "End its '
      'budget first." inline; the sheet stays (matrix: archive refused)', (
    tester,
  ) async {
    useTallView(tester);
    final food = await rowBySlug('food');
    await tester.runAsync(() => insertBudget(db, food.id));
    await openCategories(tester);
    await tester.tap(find.byKey(CategoriesScreen.rowKey(food.id)));
    await tester.pumpAndSettle();
    await tapInSheet(tester, find.byKey(CategorySheet.archiveKey));

    expect(find.byType(CategorySheet), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(CategorySheet.refusalKey),
        matching: find.text(l10n.categoriesRefusedBudget),
      ),
      findsOneWidget,
    );
    expect(l10n.categoriesRefusedBudget, 'End its budget first.');
    expect((await rowBySlug('food')).archivedAt, isNull);
  });

  testWidgets('archiving a category whose budget ended succeeds (matrix: '
      'archive after end)', (tester) async {
    useTallView(tester);
    final food = await rowBySlug('food');
    await tester.runAsync(() => insertBudget(db, food.id, endedAt: 10));
    await openCategories(tester);
    await tester.tap(find.byKey(CategoriesScreen.rowKey(food.id)));
    await tester.pumpAndSettle();
    await tapInSheet(tester, find.byKey(CategorySheet.archiveKey));

    expect(find.byType(CategorySheet), findsNothing);
    expect((await rowBySlug('food')).archivedAt, now);
  });

  testWidgets('a used category has no Delete; an unused one deletes', (
    tester,
  ) async {
    useTallView(tester);
    final food = await rowBySlug('food');
    await tester.runAsync(() => insertTransaction(db, food.id));
    final coffee = await tester.runAsync(
      () => container
          .read(categoryRepositoryProvider)
          .add(name: 'Coffee', iconKey: 'coffee', colorToken: 'cat-rose'),
    );
    await openCategories(tester);

    await tester.tap(find.byKey(CategoriesScreen.rowKey(food.id)));
    await tester.pumpAndSettle();
    expect(find.byKey(CategorySheet.archiveKey), findsOneWidget);
    expect(find.byKey(CategorySheet.deleteKey), findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(CategorySheet), findsNothing);

    await tester.tap(find.byKey(CategoriesScreen.rowKey(coffee!.id)));
    await tester.pumpAndSettle();
    await tapInSheet(tester, find.byKey(CategorySheet.deleteKey));
    expect(find.text(l10n.categoriesDeleteConfirm('Coffee')), findsOneWidget);
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text(l10n.categoriesDelete),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(CategorySheet), findsNothing);
    expect(find.text('Coffee'), findsNothing);
    final slugs = [
      for (final r in await db.select(db.categories).get()) r.slug,
    ];
    expect(slugs, isNot(contains('coffee')));
    expect(slugs, hasLength(9));
  });

  testWidgets('cancelling the delete dialog keeps the category', (
    tester,
  ) async {
    useTallView(tester);
    final coffee = await tester.runAsync(
      () => container
          .read(categoryRepositoryProvider)
          .add(name: 'Coffee', iconKey: 'coffee', colorToken: 'cat-rose'),
    );
    await openCategories(tester);
    await tester.tap(find.byKey(CategoriesScreen.rowKey(coffee!.id)));
    await tester.pumpAndSettle();
    await tapInSheet(tester, find.byKey(CategorySheet.deleteKey));
    await tester.tap(
      find.text(
        MaterialLocalizations.of(tester.element(find.byType(AlertDialog)))
            .cancelButtonLabel,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(CategorySheet), findsOneWidget);
    expect(await db.select(db.categories).get(), hasLength(10));
  });

  testWidgets('a failed save shows categoriesSaveFailed and changes nothing', (
    tester,
  ) async {
    useTallView(tester);
    await openCategories(tester);
    await tester.runAsync(() => failCategoryWrites(db));
    await tester.tap(find.byKey(CategoriesScreen.addRowKey));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(CategorySheet.nameFieldKey), 'Coffee');
    await tapInSheet(tester, find.byKey(CategorySheet.saveKey));

    expect(find.byType(CategorySheet), findsNothing);
    expect(find.text(l10n.categoriesSaveFailed), findsOneWidget);
    expect(find.text('Coffee'), findsNothing);
    expect(container.read(categoriesProvider).value, hasLength(9));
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

    testWidgets('the You link and the Categories screen pass', (tester) async {
      final handle = tester.ensureSemantics();
      usePhone(tester);
      await tester.runAsync(() async {
        final shopping = await rowBySlug('shopping');
        await container
            .read(categoryRepositoryProvider)
            .archive(shopping.id, now);
      });
      await openCategories(tester);
      await checkGuidelines(tester);
      await tester.drag(find.byType(ListView), const Offset(0, -2000));
      await tester.pumpAndSettle();
      expect(
        find.text(l10n.categoriesArchivedGroup.toUpperCase()),
        findsOneWidget,
      );
      await checkGuidelines(tester);
      handle.dispose();
    });

    testWidgets('the add sheet passes and does not overflow', (tester) async {
      final handle = tester.ensureSemantics();
      usePhone(tester);
      await openCategories(tester);
      await tester.tap(find.byKey(CategoriesScreen.addRowKey));
      await tester.pumpAndSettle();
      expect(find.byType(CategorySheet), findsOneWidget);
      await checkGuidelines(tester);
      await tester.drag(
        find.byType(CategorySheet),
        const Offset(0, -3000),
        warnIfMissed: false,
      );
      await tester.pumpAndSettle();
      await checkGuidelines(tester);
      handle.dispose();
    });

    testWidgets('the edit sheet with an inline error passes', (tester) async {
      final handle = tester.ensureSemantics();
      usePhone(tester);
      final coffee = await tester.runAsync(
        () => container
            .read(categoryRepositoryProvider)
            .add(name: 'Coffee', iconKey: 'coffee', colorToken: 'cat-rose'),
      );
      await openCategories(tester);
      await tester.ensureVisible(
        find.byKey(CategoriesScreen.rowKey(coffee!.id)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(CategoriesScreen.rowKey(coffee.id)));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(CategorySheet.nameFieldKey), 'Bills');
      await tapInSheet(tester, find.byKey(CategorySheet.saveKey));
      expect(find.text(l10n.categoriesNameDuplicate), findsOneWidget);
      await tester.ensureVisible(find.byKey(CategorySheet.deleteKey));
      await tester.pumpAndSettle();
      await checkGuidelines(tester);
      handle.dispose();
    });
  });
}
