import 'dart:async';

import 'package:budgetmane/data/db/app_database.dart';
import 'package:budgetmane/data/repositories/settings_repository.dart';
import 'package:budgetmane/domain/settings/model/app_settings.dart';
import 'package:budgetmane/l10n/app_localizations.dart';
import 'package:budgetmane/main.dart';
import 'package:budgetmane/state/database_provider.dart';
import 'package:budgetmane/state/registries/onboarding_step_registry.dart';
import 'package:budgetmane/state/settings/settings_provider.dart';
import 'package:budgetmane/ui/screens/backup/restore_onboarding_step.dart';
import 'package:budgetmane/ui/screens/onboarding/onboarding_screen.dart';
import 'package:budgetmane/ui/screens/onboarding/onboarding_steps.dart';
import 'package:budgetmane/ui/screens/settings/currency_sheet.dart';
import 'package:budgetmane/ui/screens/settings/period_day_sheet.dart';
import 'package:budgetmane/ui/screens/settings/settings_sheet_parts.dart';
import 'package:budgetmane/ui/shell/app_shell.dart';
import 'package:budgetmane/ui/shell/registrations.dart';
import 'package:budgetmane/ui/shell/shell_entries.dart';
import 'package:budgetmane/ui/theme/app_colors.dart';
import 'package:budgetmane/ui/widgets/rows/pref_row.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../data/repositories/settings_repository_test.dart'
    show failSettingsWrites;
import '../../support/still_clock_tick.dart';
import '../../support/test_database.dart';
import '../shell/shell_harness.dart' show english;

void main() {
  late AppLocalizations l10n;
  late AppDatabase db;
  late ProviderContainer container;
  late List<MethodCall> platformCalls;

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
      ],
    );
    // As bootstrap does: an empty settings table loads the defaults.
    await container.read(settingsProvider.notifier).load();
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

  bool exited() => platformCalls.any((c) => c.method == 'SystemNavigator.pop');

  Future<void> pumpApp(
    WidgetTester tester, {
    AppRegistrations? registrations,
    ProviderContainer? scope,
  }) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: scope ?? container,
        child: BudgetManeApp(
          registrations: registrations ?? buildRegistrations(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<List<SettingRow>> rows(WidgetTester tester) async =>
      (await tester.runAsync(() => db.select(db.settings).get()))!;

  Future<AppSettings> stored(WidgetTester tester) async =>
      (await tester.runAsync(() => SettingsRepository(db).load()))!;

  Future<void> tapKey(WidgetTester tester, Key key) async {
    await tester.tap(find.byKey(key));
    await tester.pumpAndSettle();
  }

  Future<void> back(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
  }

  Finder progress(int current, int total) =>
      find.text(l10n.onboardingProgress(current, total));

  String rowValue(WidgetTester tester, Key key) =>
      tester.widget<PrefRow>(find.byKey(key)).value!;

  bool themeSelected(WidgetTester tester, ThemeChoice theme) => tester
      .widget<SettingsOptionRow>(find.byKey(ThemeStep.choiceKey(theme)))
      .selected;

  bool enabled(WidgetTester tester, Key key) =>
      tester
          .widget<ButtonStyleButton>(
            find.descendant(
              of: find.byKey(key),
              matching: find.bySubtype<ButtonStyleButton>(),
            ),
          )
          .onPressed !=
      null;

  MaterialApp app(WidgetTester tester) =>
      tester.widget<MaterialApp>(find.byType(MaterialApp));

  Future<void> pickDay(WidgetTester tester, int day) async {
    await tapKey(tester, PeriodDayStep.rowKey);
    await tapKey(tester, PeriodDaySheet.dayKey(day));
  }

  Future<void> pickCurrency(WidgetTester tester, String code) async {
    await tapKey(tester, CurrencyStep.rowKey);
    await tester.enterText(find.byType(TextField), code);
    await tester.pumpAndSettle();
    await tapKey(tester, CurrencySheet.codeKey(code));
  }

  /// Leaves the restore step (step 1) for the period day step.
  Future<void> startSetup(WidgetTester tester) =>
      tapKey(tester, OnboardingScreen.nextKey);

  /// The default registrations plus a step at order 15 whose write inserts
  /// a probe row through the same database.
  AppRegistrations withExtraStep({OnboardingWrite? write}) {
    final r = buildRegistrations();
    r.onboarding.register(
      OnboardingStep(
        id: 'extra',
        order: 15,
        widget: (_) => const Text('extra step'),
        write:
            write ??
            () => db
                .into(db.settings)
                .insert(
                  SettingsCompanion.insert(key: 'probe', valueJson: 'true'),
                ),
      ),
    );
    return r;
  }

  testWidgets('a first launch pages restore, period day 1, INR, then '
      'System', (tester) async {
    await pumpApp(tester);
    expect(find.byType(OnboardingScreen), findsOneWidget);
    expect(find.byType(AppShell), findsNothing);

    expect(progress(1, 4), findsOneWidget);
    expect(find.text(l10n.backupOnboardingTitle), findsOneWidget);
    expect(find.byKey(RestoreOnboardingStep.restoreRowKey), findsOneWidget);
    expect(find.byKey(OnboardingScreen.backKey), findsNothing);
    expect(find.text(l10n.onboardingNext), findsOneWidget);

    await startSetup(tester);
    expect(progress(2, 4), findsOneWidget);
    expect(find.text(l10n.onboardingPeriodTitle), findsOneWidget);
    expect(find.text(l10n.onboardingPeriodBody), findsOneWidget);
    expect(rowValue(tester, PeriodDayStep.rowKey), '1');
    expect(find.text(l10n.onboardingNext), findsOneWidget);

    await tapKey(tester, OnboardingScreen.nextKey);
    expect(progress(3, 4), findsOneWidget);
    expect(find.text(l10n.onboardingCurrencyTitle), findsOneWidget);
    expect(rowValue(tester, CurrencyStep.rowKey), 'INR');
    expect(find.text(l10n.onboardingBack), findsOneWidget);

    await tapKey(tester, OnboardingScreen.nextKey);
    expect(progress(4, 4), findsOneWidget);
    expect(find.text(l10n.onboardingThemeTitle), findsOneWidget);
    expect(themeSelected(tester, ThemeChoice.system), isTrue);
    expect(themeSelected(tester, ThemeChoice.dark), isFalse);
    expect(find.byKey(OnboardingScreen.nextKey), findsNothing);
    expect(find.text(l10n.onboardingFinish), findsOneWidget);
    expect(find.byType(AppShell), findsNothing);
    expect(await rows(tester), isEmpty);
  });

  testWidgets('each step title is a TalkBack header', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpApp(tester);
    for (final title in [
      l10n.backupOnboardingTitle,
      l10n.onboardingPeriodTitle,
      l10n.onboardingCurrencyTitle,
      l10n.onboardingThemeTitle,
    ]) {
      expect(
        tester.getSemantics(find.text(title)),
        isSemantics(label: title, isHeader: true),
      );
      if (title != l10n.onboardingThemeTitle) {
        await tapKey(tester, OnboardingScreen.nextKey);
      }
    }
    handle.dispose();
  });

  testWidgets('an onboarded database opens Home and never builds onboarding', (
    tester,
  ) async {
    await tester.runAsync(() async {
      await SettingsRepository(db).save(AppSettings(onboardingDone: true));
      await container.read(settingsProvider.notifier).load();
    });
    await pumpApp(tester);
    expect(find.byType(AppShell), findsOneWidget);
    expect(find.byType(OnboardingScreen), findsNothing);
  });

  testWidgets('Finish with picks stores them in one go and opens Home; a '
      'relaunch opens Home', (tester) async {
    await pumpApp(tester);
    await startSetup(tester);
    await pickDay(tester, 15);
    expect(rowValue(tester, PeriodDayStep.rowKey), '15');
    await tapKey(tester, OnboardingScreen.nextKey);
    await pickCurrency(tester, 'USD');
    expect(rowValue(tester, CurrencyStep.rowKey), 'USD');
    await tapKey(tester, OnboardingScreen.nextKey);
    await tapKey(tester, ThemeStep.choiceKey(ThemeChoice.dark));
    // Nothing stored before Finish.
    expect(await rows(tester), isEmpty);

    await tapKey(tester, OnboardingScreen.finishKey);
    expect(find.byType(AppShell), findsOneWidget);
    expect(find.byType(OnboardingScreen), findsNothing);
    final expected = AppSettings(
      periodStartDay: 15,
      defaultCurrency: 'USD',
      theme: ThemeChoice.dark,
      onboardingDone: true,
    );
    expect(await stored(tester), expected);
    expect(container.read(settingsProvider), expected);
    expect(app(tester).themeMode, ThemeMode.dark);

    // A fresh container over the same database, loaded like bootstrap.
    await tester.pumpWidget(const SizedBox());
    final relaunched = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        stillClockTickOverride(),
      ],
    );
    addTearDown(relaunched.dispose);
    await tester.runAsync(
      () => relaunched.read(settingsProvider.notifier).load(),
    );
    await pumpApp(tester, scope: relaunched);
    expect(find.byType(AppShell), findsOneWidget);
    expect(find.byType(OnboardingScreen), findsNothing);
  });

  testWidgets('a failed startup load over onboarded settings: Finish opens '
      'Home and keeps the stored values', (tester) async {
    final onboarded = AppSettings(
      periodStartDay: 12,
      defaultCurrency: 'EUR',
      theme: ThemeChoice.dark,
      onboardingDone: true,
    );
    await tester.runAsync(() => SettingsRepository(db).save(onboarded));
    final before = await rows(tester);
    // A container whose settings load was skipped, as after a failed load.
    final unloaded = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        stillClockTickOverride(),
      ],
    );
    addTearDown(unloaded.dispose);
    await pumpApp(tester, scope: unloaded);
    expect(find.byType(OnboardingScreen), findsOneWidget);
    await startSetup(tester);
    await tapKey(tester, OnboardingScreen.nextKey);
    await tapKey(tester, OnboardingScreen.nextKey);
    await tapKey(tester, OnboardingScreen.finishKey);
    expect(find.byType(AppShell), findsOneWidget);
    expect(await rows(tester), before);
    expect(unloaded.read(settingsProvider), onboarded);
  });

  testWidgets('Next, Next, Next, Finish stores the defaults and the flag', (
    tester,
  ) async {
    await pumpApp(tester);
    await startSetup(tester);
    await tapKey(tester, OnboardingScreen.nextKey);
    await tapKey(tester, OnboardingScreen.nextKey);
    await tapKey(tester, OnboardingScreen.finishKey);
    expect(find.byType(AppShell), findsOneWidget);
    expect(await stored(tester), AppSettings(onboardingDone: true));
  });

  testWidgets('a failed Finish shows the error, writes nothing, and a retry '
      'after the fault clears succeeds', (tester) async {
    await pumpApp(tester);
    await startSetup(tester);
    await pickDay(tester, 20);
    await tapKey(tester, OnboardingScreen.nextKey);
    await tapKey(tester, OnboardingScreen.nextKey);
    await tester.runAsync(() => failSettingsWrites(db, key: 'theme'));

    await tapKey(tester, OnboardingScreen.finishKey);
    expect(find.byKey(OnboardingScreen.errorKey), findsOneWidget);
    expect(find.text(l10n.onboardingFinishFailed), findsOneWidget);
    expect(find.byType(OnboardingScreen), findsOneWidget);
    expect(progress(4, 4), findsOneWidget);
    expect(enabled(tester, OnboardingScreen.finishKey), isTrue);
    expect(await rows(tester), isEmpty);
    expect(container.read(settingsProvider).onboardingDone, isFalse);

    await tester.runAsync(
      () => db.customStatement('DROP TRIGGER fail_settings'),
    );
    await tapKey(tester, OnboardingScreen.finishKey);
    expect(find.byKey(OnboardingScreen.errorKey), findsNothing);
    expect(find.byType(AppShell), findsOneWidget);
    expect(
      await stored(tester),
      AppSettings(periodStartDay: 20, onboardingDone: true),
    );
  });

  testWidgets('the error clears when a new attempt starts', (tester) async {
    final gate = Completer<void>();
    var calls = 0;
    await pumpApp(
      tester,
      registrations: withExtraStep(
        write: () async {
          calls++;
          if (calls == 1) throw Exception('first fails');
          await gate.future;
        },
      ),
    );
    for (var i = 0; i < 4; i++) {
      await tapKey(tester, OnboardingScreen.nextKey);
    }
    await tapKey(tester, OnboardingScreen.finishKey);
    expect(find.byKey(OnboardingScreen.errorKey), findsOneWidget);

    await tester.tap(find.byKey(OnboardingScreen.finishKey));
    await tester.pump();
    expect(find.byKey(OnboardingScreen.errorKey), findsNothing);
    gate.complete();
    await tester.pumpAndSettle();
    expect(find.byType(AppShell), findsOneWidget);
  });

  testWidgets('while saving, Finish and Back are disabled and system Back is '
      'ignored', (tester) async {
    final gate = Completer<void>();
    await pumpApp(
      tester,
      registrations: withExtraStep(write: () => gate.future),
    );
    for (var i = 0; i < 4; i++) {
      await tapKey(tester, OnboardingScreen.nextKey);
    }
    await tester.tap(find.byKey(OnboardingScreen.finishKey));
    await tester.pump();
    expect(enabled(tester, OnboardingScreen.finishKey), isFalse);
    expect(enabled(tester, OnboardingScreen.backKey), isFalse);

    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(progress(5, 5), findsOneWidget);
    expect(exited(), isFalse);

    gate.complete();
    await tester.pumpAndSettle();
    expect(find.byType(AppShell), findsOneWidget);
  });

  testWidgets('system Back on step 3 returns to step 2 with the day kept', (
    tester,
  ) async {
    await pumpApp(tester);
    await startSetup(tester);
    await pickDay(tester, 15);
    await tapKey(tester, OnboardingScreen.nextKey);
    expect(progress(3, 4), findsOneWidget);

    await back(tester);
    expect(progress(2, 4), findsOneWidget);
    expect(rowValue(tester, PeriodDayStep.rowKey), '15');
    expect(exited(), isFalse);

    // The Back button does the same.
    await tapKey(tester, OnboardingScreen.nextKey);
    await tapKey(tester, OnboardingScreen.backKey);
    expect(progress(2, 4), findsOneWidget);
    expect(rowValue(tester, PeriodDayStep.rowKey), '15');
    expect(await rows(tester), isEmpty);
  });

  testWidgets('system Back on step 1 exits the app and writes nothing', (
    tester,
  ) async {
    await pumpApp(tester);
    await startSetup(tester);
    await pickDay(tester, 15);
    // Back from the period step returns to the restore step first.
    await back(tester);
    expect(progress(1, 4), findsOneWidget);
    expect(exited(), isFalse);
    await back(tester);
    expect(exited(), isTrue);
    expect(await rows(tester), isEmpty);
  });

  testWidgets('an extra step at order 15 shows third and its write joins '
      'the transaction', (tester) async {
    await pumpApp(tester, registrations: withExtraStep());
    expect(progress(1, 5), findsOneWidget);
    await startSetup(tester);
    expect(progress(2, 5), findsOneWidget);
    expect(find.text(l10n.onboardingPeriodTitle), findsOneWidget);
    await tapKey(tester, OnboardingScreen.nextKey);
    expect(progress(3, 5), findsOneWidget);
    expect(find.text('extra step'), findsOneWidget);
    await tapKey(tester, OnboardingScreen.nextKey);
    expect(find.text(l10n.onboardingCurrencyTitle), findsOneWidget);
    await tapKey(tester, OnboardingScreen.nextKey);
    expect(progress(5, 5), findsOneWidget);

    // A failing settings save rolls the step's write back too.
    await tester.runAsync(() => failSettingsWrites(db, key: 'theme'));
    await tapKey(tester, OnboardingScreen.finishKey);
    expect(find.byKey(OnboardingScreen.errorKey), findsOneWidget);
    expect(await rows(tester), isEmpty);

    await tester.runAsync(
      () => db.customStatement('DROP TRIGGER fail_settings'),
    );
    await tapKey(tester, OnboardingScreen.finishKey);
    expect(find.byType(AppShell), findsOneWidget);
    expect((await rows(tester)).map((r) => r.key), contains('probe'));
  });

  testWidgets('the theme step previews the pick before Finish', (tester) async {
    await pumpApp(tester);
    expect(app(tester).themeMode, ThemeMode.system);
    await startSetup(tester);
    await tapKey(tester, OnboardingScreen.nextKey);
    await tapKey(tester, OnboardingScreen.nextKey);

    await tapKey(tester, ThemeStep.choiceKey(ThemeChoice.amoled));
    expect(themeSelected(tester, ThemeChoice.amoled), isTrue);
    expect(app(tester).themeMode, ThemeMode.dark);
    expect(app(tester).darkTheme!.extension<AppColors>(), AppColors.amoled);

    await tapKey(tester, ThemeStep.choiceKey(ThemeChoice.light));
    expect(app(tester).themeMode, ThemeMode.light);
    expect(container.read(settingsProvider).theme, ThemeChoice.system);
    expect(await rows(tester), isEmpty);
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

    Future<void> checkGuidelines(WidgetTester tester) async {
      expect(tester.takeException(), isNull);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    }

    testWidgets('every step passes and does not overflow on a small phone', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      tester.view.devicePixelRatio = 3;
      tester.view.physicalSize = const Size(360 * 3, 740 * 3);
      addTearDown(tester.view.reset);
      await pumpApp(tester);
      await checkGuidelines(tester);
      await tapKey(tester, OnboardingScreen.nextKey);
      await checkGuidelines(tester);
      await tapKey(tester, OnboardingScreen.nextKey);
      await checkGuidelines(tester);
      await tapKey(tester, OnboardingScreen.nextKey);
      await checkGuidelines(tester);

      // The error state on the last step too.
      await tester.runAsync(() => failSettingsWrites(db));
      await tapKey(tester, OnboardingScreen.finishKey);
      expect(find.byKey(OnboardingScreen.errorKey), findsOneWidget);
      await checkGuidelines(tester);
      handle.dispose();
    });
  });
}
