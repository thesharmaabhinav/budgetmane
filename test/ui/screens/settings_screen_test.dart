import 'dart:async';

import 'package:budgetmane/data/db/app_database.dart';
import 'package:budgetmane/domain/money/model/iso4217.dart';
import 'package:budgetmane/domain/settings/model/app_settings.dart';
import 'package:budgetmane/l10n/app_localizations.dart';
import 'package:budgetmane/main.dart';
import 'package:budgetmane/state/database_provider.dart';
import 'package:budgetmane/state/settings/settings_provider.dart';
import 'package:budgetmane/ui/screens/settings/currency_sheet.dart';
import 'package:budgetmane/ui/screens/settings/period_day_sheet.dart';
import 'package:budgetmane/ui/screens/settings/settings_screen.dart';
import 'package:budgetmane/ui/screens/settings/theme_sheet.dart';
import 'package:budgetmane/ui/screens/you/you_screen.dart';
import 'package:budgetmane/ui/shell/registrations.dart';
import 'package:budgetmane/ui/theme/app_colors.dart';
import 'package:budgetmane/ui/widgets/rows/pref_row.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../data/repositories/settings_repository_test.dart'
    show failSettingsWrites;
import '../../support/onboarded.dart';
import '../../support/still_clock_tick.dart';
import '../../support/test_database.dart';
import '../../support/you_scroll.dart';
import '../shell/shell_harness.dart' show english;

void main() {
  late AppLocalizations l10n;
  late AppDatabase db;
  late ProviderContainer container;

  /// Settings rows stored by [markOnboarded] before each test.
  late int onboardedRows;

  setUpAll(() async {
    l10n = await english();
    WidgetController.hitTestWarningShouldBeFatal = true;
  });

  Future<int> settingsRows() async =>
      (await db.select(db.settings).get()).length;

  setUp(() async {
    db = openTestDatabase();
    container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        stillClockTickOverride(),
      ],
    );
    await markOnboarded(container);
    onboardedRows = await settingsRows();
  });

  tearDown(() async {
    container.dispose();
    await db.close();
  });

  Future<void> pumpApp(WidgetTester tester) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: BudgetManeApp(registrations: buildRegistrations()),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> openSettings(WidgetTester tester) async {
    await pumpApp(tester);
    await tester.tap(find.text(l10n.appTabYou));
    await tester.pumpAndSettle();
    // Progress and Awards sit above it; at large text it starts below the fold.
    await scrollYouTo(tester, find.text(l10n.appYouSettings));
    await Scrollable.ensureVisible(
      tester.element(find.text(l10n.appYouSettings)),
      alignment: 0.5,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.appYouSettings));
    await tester.pumpAndSettle();
  }

  String rowValue(WidgetTester tester, Key rowKey) =>
      tester.widget<PrefRow>(find.byKey(rowKey)).value!;

  Future<AppSettings> reloaded() async {
    final fresh = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        stillClockTickOverride(),
      ],
    );
    addTearDown(fresh.dispose);
    await fresh.read(settingsProvider.notifier).load();
    return fresh.read(settingsProvider);
  }

  testWidgets('You shows Settings; it pushes the screen and Back returns', (
    tester,
  ) async {
    await pumpApp(tester);
    await tester.tap(find.text(l10n.appTabYou));
    await tester.pumpAndSettle();
    expect(find.byType(YouScreen), findsOneWidget);
    expect(find.text(l10n.appYouSettings), findsOneWidget);

    // Progress and Awards sit above it; at large text it starts below the fold.
    await scrollYouTo(tester, find.text(l10n.appYouSettings));
    await Scrollable.ensureVisible(
      tester.element(find.text(l10n.appYouSettings)),
      alignment: 0.5,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.appYouSettings));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(find.text(l10n.settingsTitle), findsOneWidget);
    expect(find.text(l10n.settingsGroupGeneral.toUpperCase()), findsOneWidget);
    expect(find.byType(PrefRow), findsNWidgets(3));
    expect(rowValue(tester, SettingsScreen.periodDayRowKey), '1');
    expect(rowValue(tester, SettingsScreen.currencyRowKey), 'INR');
    expect(
      rowValue(tester, SettingsScreen.themeRowKey),
      l10n.settingsThemeSystem,
    );

    await tester.tap(
      find.byTooltip(
        MaterialLocalizations.of(tester.element(find.byType(SettingsScreen)))
            .backButtonTooltip,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsNothing);
    expect(find.byType(YouScreen), findsOneWidget);
  });

  testWidgets('system Back also returns from Settings to You', (tester) async {
    await openSettings(tester);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsNothing);
    expect(find.byType(YouScreen), findsOneWidget);
  });

  testWidgets('the day sheet offers only 1–31; tapping 15 persists it', (
    tester,
  ) async {
    await openSettings(tester);
    await tester.tap(find.byKey(SettingsScreen.periodDayRowKey));
    await tester.pumpAndSettle();

    expect(find.byType(PeriodDaySheet), findsOneWidget);
    expect(find.text(l10n.settingsPeriodStartDayHint), findsOneWidget);
    for (var day = 1; day <= 31; day++) {
      expect(find.byKey(PeriodDaySheet.dayKey(day)), findsOneWidget);
    }
    expect(find.byKey(PeriodDaySheet.dayKey(0)), findsNothing);
    expect(find.byKey(PeriodDaySheet.dayKey(32)), findsNothing);

    await tester.tap(find.byKey(PeriodDaySheet.dayKey(15)));
    await tester.pumpAndSettle();

    expect(find.byType(PeriodDaySheet), findsNothing);
    expect(rowValue(tester, SettingsScreen.periodDayRowKey), '15');
    expect((await reloaded()).periodStartDay, 15);
  });

  testWidgets('searching "euro" and picking EUR sets the default only', (
    tester,
  ) async {
    await openSettings(tester);
    await tester.tap(find.byKey(SettingsScreen.currencyRowKey));
    await tester.pumpAndSettle();

    expect(find.byType(CurrencySheet), findsOneWidget);
    expect(find.text(l10n.settingsCurrencyKeepNotice), findsOneWidget);
    expect(find.byKey(CurrencySheet.codeKey('AED')), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'euro');
    await tester.pumpAndSettle();
    expect(find.byKey(CurrencySheet.codeKey('EUR')), findsOneWidget);
    expect(find.byKey(CurrencySheet.codeKey('AED')), findsNothing);
    expect(find.byKey(CurrencySheet.codeKey('INR')), findsNothing);
    // The notice stays while searching.
    expect(find.text(l10n.settingsCurrencyKeepNotice), findsOneWidget);

    await tester.tap(find.byKey(CurrencySheet.codeKey('EUR')));
    await tester.pumpAndSettle();

    expect(find.byType(CurrencySheet), findsNothing);
    expect(container.read(settingsProvider).defaultCurrency, 'EUR');
    expect(rowValue(tester, SettingsScreen.currencyRowKey), 'EUR');
    expect((await reloaded()).defaultCurrency, 'EUR');
    expect(await db.select(db.transactions).get(), isEmpty);
    expect(await db.select(db.budgets).get(), isEmpty);
    expect(await db.select(db.budgetLimits).get(), isEmpty);
  });

  testWidgets('search matches the code too, case-insensitively', (
    tester,
  ) async {
    await openSettings(tester);
    await tester.tap(find.byKey(SettingsScreen.currencyRowKey));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'jp');
    await tester.pumpAndSettle();
    expect(find.byKey(CurrencySheet.codeKey('JPY')), findsOneWidget);
  });

  testWidgets('picking the current currency closes with no write', (
    tester,
  ) async {
    await openSettings(tester);
    await tester.tap(find.byKey(SettingsScreen.currencyRowKey));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'INR');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(CurrencySheet.codeKey('INR')));
    await tester.pumpAndSettle();

    expect(find.byType(CurrencySheet), findsNothing);
    expect(find.byType(AlertDialog), findsNothing);
    expect(await settingsRows(), onboardedRows);
  });

  testWidgets('Dark, AMOLED and System switch MaterialApp at once', (
    tester,
  ) async {
    await openSettings(tester);
    MaterialApp app() => tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app().themeMode, ThemeMode.system);

    Future<void> pick(String label) async {
      await tester.tap(find.byKey(SettingsScreen.themeRowKey));
      await tester.pumpAndSettle();
      expect(find.byType(ThemeSheet), findsOneWidget);
      await tester.tap(
        find.descendant(
          of: find.byType(ThemeSheet),
          matching: find.text(label),
        ),
      );
      await tester.pumpAndSettle();
    }

    await pick(l10n.settingsThemeDark);
    expect(app().themeMode, ThemeMode.dark);
    expect(app().darkTheme!.extension<AppColors>(), AppColors.dark);

    await pick(l10n.settingsThemeAmoled);
    expect(app().themeMode, ThemeMode.dark);
    expect(app().darkTheme!.extension<AppColors>(), AppColors.amoled);

    await pick(l10n.settingsThemeLight);
    expect(app().themeMode, ThemeMode.light);

    await pick(l10n.settingsThemeSystem);
    expect(app().themeMode, ThemeMode.system);
    expect((await reloaded()).theme, ThemeChoice.system);
  });

  testWidgets('a failed save shows settingsSaveFailed and keeps the value', (
    tester,
  ) async {
    await openSettings(tester);
    await failSettingsWrites(db);
    await tester.tap(find.byKey(SettingsScreen.periodDayRowKey));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(PeriodDaySheet.dayKey(20)));
    await tester.pumpAndSettle();

    expect(find.text(l10n.settingsSaveFailed), findsOneWidget);
    expect(rowValue(tester, SettingsScreen.periodDayRowKey), '1');
    expect(container.read(settingsProvider).periodStartDay, 1);
  });

  group('at a text scale of 2.0', () {
    setUp(() {
      final binding = TestWidgetsFlutterBinding.instance;
      binding.platformDispatcher.textScaleFactorTestValue = 2.0;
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

    testWidgets('the You link and Settings screen pass and do not overflow', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      usePhone(tester);
      await pumpApp(tester);
      await tester.tap(find.text(l10n.appTabYou));
      await tester.pumpAndSettle();
      await checkGuidelines(tester);

      // Progress and Awards sit above it; at large text it starts below the fold.
      await scrollYouTo(tester, find.text(l10n.appYouSettings));
      await Scrollable.ensureVisible(
        tester.element(find.text(l10n.appYouSettings)),
        alignment: 0.5,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(l10n.appYouSettings));
      await tester.pumpAndSettle();
      await checkGuidelines(tester);
      handle.dispose();
    });

    for (final (name, rowKey) in [
      ('day', SettingsScreen.periodDayRowKey),
      ('currency', SettingsScreen.currencyRowKey),
      ('theme', SettingsScreen.themeRowKey),
    ]) {
      testWidgets('the $name sheet passes and does not overflow', (
        tester,
      ) async {
        final handle = tester.ensureSemantics();
        usePhone(tester);
        await openSettings(tester);
        // Scroll the row clear of the nav pill.
        unawaited(
          Scrollable.ensureVisible(
            tester.element(find.byKey(rowKey)),
            alignment: 0.3,
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(rowKey));
        await tester.pumpAndSettle();
        expect(find.byType(BottomSheet), findsOneWidget);
        await checkGuidelines(tester);
        expect(
          MediaQuery.textScalerOf(tester.element(find.byType(SettingsScreen)))
              .scale(10),
          20,
        );
        handle.dispose();
      });
    }
  });

  test('every ISO-4217 code has an English name other than the code', () {
    for (final code in Iso4217.codes) {
      final name = l10n.settingsCurrencyName(code);
      expect(name, isNot(code), reason: code);
      expect(name.trim(), isNotEmpty, reason: code);
    }
    expect(l10n.settingsCurrencyName('ZZZ'), 'ZZZ');
  });
}
