import 'dart:async';

import 'package:budgetmane/data/db/app_database.dart';
import 'package:budgetmane/data/repositories/award_repository.dart';
import 'package:budgetmane/data/errors/data_error.dart';
import 'package:budgetmane/data/repositories/settings_repository.dart';
import 'package:budgetmane/domain/game/model/award_unlock.dart';
import 'package:budgetmane/domain/game/model/catalog.dart';
import 'package:budgetmane/l10n/app_localizations.dart';
import 'package:budgetmane/main.dart';
import 'package:budgetmane/state/categories/categories_provider.dart';
import 'package:budgetmane/state/clock_provider.dart';
import 'package:budgetmane/state/database_provider.dart';
import 'package:budgetmane/state/game/award_repository_provider.dart';
import 'package:budgetmane/state/settings/settings_provider.dart';
import 'package:budgetmane/ui/screens/awards/awards_preview_section.dart';
import 'package:budgetmane/ui/screens/awards/awards_screen.dart';
import 'package:budgetmane/ui/screens/you/progress_section.dart';
import 'package:budgetmane/ui/screens/you/you_screen.dart';
import 'package:budgetmane/ui/shell/registrations.dart';
import 'package:budgetmane/ui/theme/app_colors.dart';
import 'package:budgetmane/ui/theme/app_theme.dart';
import 'package:budgetmane/ui/widgets/award_medal.dart';
import 'package:budgetmane/ui/widgets/new_dot.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../data/repositories/settings_repository_test.dart'
    show failSettingsWrites;
import '../../support/contrast.dart';
import '../../support/fixed_clock.dart';
import '../../support/onboarded.dart';
import '../../support/still_clock_tick.dart';
import '../../support/test_database.dart';
import '../shell/shell_harness.dart' show english;

/// 2026-10-23 15:00 UTC; the clock's zone is UTC.
final _now = DateTime.utc(2026, 10, 23, 15).millisecondsSinceEpoch;

/// 2026-10-23 12:00 UTC.
final _morning = DateTime.utc(2026, 10, 23, 12).millisecondsSinceEpoch;

void main() {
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
    clock = MutableClock(_now);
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

  /// Unlocks [ids] at [at], already celebrated, so no overlay plays.
  Future<void> unlockSeen(List<String> ids, int at) async {
    final repository = AwardRepository(db);
    await repository.unlock(ids, at);
    await repository.markSeen(ids, at);
  }

  /// [unlockSeen] while the app is running: each write in its own real-async
  /// slice, with frames between so the watching streams catch up.
  Future<void> unlockLive(WidgetTester tester, List<String> ids, int at) async {
    final repository = AwardRepository(db);
    await tester.runAsync(() => repository.unlock(ids, at));
    await tester.pump();
    await tester.runAsync(() => repository.markSeen(ids, at));
    await tester.pump();
  }

  void useTallView(WidgetTester tester) {
    tester.view.devicePixelRatio = 2;
    tester.view.physicalSize = const Size(400 * 2, 3600 * 2);
    addTearDown(tester.view.reset);
  }

  /// Lets the database and its streams catch up.
  Future<void> settleDb(WidgetTester tester) async {
    for (var i = 0; i < 3; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();
  }

  Future<void> openYou(WidgetTester tester) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: BudgetManeApp(registrations: buildRegistrations()),
      ),
    );
    await settleDb(tester);
    await tester.tap(find.text(l10n.appTabYou));
    await settleDb(tester);
  }

  Future<void> openShelf(WidgetTester tester) async {
    await tester.tap(find.byKey(AwardsPreviewSection.cardKey));
    await settleDb(tester);
    expect(find.byType(AwardsScreen), findsOneWidget);
  }

  Future<void> back(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await settleDb(tester);
    expect(find.byType(AwardsScreen), findsNothing);
  }

  Finder inPreview(Finder f) =>
      find.descendant(of: find.byType(AwardsPreviewSection), matching: f);

  Finder inShelf(Finder f) =>
      find.descendant(of: find.byType(AwardsScreen), matching: f);

  List<String> previewMedals(WidgetTester tester) => [
    for (final m in tester.widgetList<AwardMedal>(
      inPreview(find.byType(AwardMedal)),
    ))
      m.awardId,
  ];

  Future<int?> storedOpenedAt(WidgetTester tester) async =>
      (await tester.runAsync(() => SettingsRepository(db).load()))!
          .awardsShelfOpenedAt;

  testWidgets('You: Progress first, Awards second, above Categories', (
    tester,
  ) async {
    useTallView(tester);
    await openYou(tester);
    final progress = tester.getRect(find.byType(ProgressSection));
    final awards = tester.getRect(find.byType(AwardsPreviewSection));
    final categories = tester.getRect(find.text(l10n.appYouCategories));
    expect(progress.bottom, lessThanOrEqualTo(awards.top));
    expect(awards.bottom, lessThanOrEqualTo(categories.top));
    expect(find.byType(YouScreen), findsOneWidget);
  });

  testWidgets('a fresh user: "0 of 18 unlocked", 4 locked medals, no dots', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    useTallView(tester);
    await openYou(tester);
    expect(
      tester.widget<Text>(find.byKey(AwardsPreviewSection.countKey)).data,
      '0 of 18 unlocked',
    );
    expect(previewMedals(tester), GameCatalog.awardIds.take(4).toList());
    expect(
      tester
          .widgetList<AwardMedal>(inPreview(find.byType(AwardMedal)))
          .every((m) => m.locked),
      isTrue,
    );
    expect(find.byType(NewDot), findsNothing);
    expect(find.bySemanticsLabel('Awards, 0 of 18 unlocked'), findsOneWidget);
    final card = tester.getSize(find.byKey(AwardsPreviewSection.cardKey));
    expect(card.height, greaterThanOrEqualTo(48));
    handle.dispose();
  });

  testWidgets('never opened: 2 unlocks are NEW in the preview and on the '
      'first visit; opening records now; back and reopen shows no dots', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    useTallView(tester);
    await tester.runAsync(
      () => unlockSeen(['first-log', 'first-budget'], _morning),
    );
    await openYou(tester);
    expect(inPreview(find.byType(NewDot)), findsNWidgets(2));
    expect(
      find.bySemanticsLabel('Awards, 2 of 18 unlocked, 2 new'),
      findsOneWidget,
    );
    expect(await storedOpenedAt(tester), isNull);

    await openShelf(tester);
    expect(inShelf(find.byType(NewDot)), findsNWidgets(2));
    expect(
      find.bySemanticsLabel('First log, unlocked Oct 23, 2026, new'),
      findsOneWidget,
    );
    expect(container.read(settingsProvider).awardsShelfOpenedAt, _now);
    expect(await storedOpenedAt(tester), _now);

    // The write landed, yet this visit keeps its dots.
    await tester.pump(const Duration(seconds: 1));
    expect(inShelf(find.byType(NewDot)), findsNWidgets(2));

    await back(tester);
    expect(find.byType(NewDot), findsNothing);
    expect(find.bySemanticsLabel('Awards, 2 of 18 unlocked'), findsOneWidget);

    clock.now = _now + 1000;
    await openShelf(tester);
    expect(find.byType(NewDot), findsNothing);
    expect(
      find.bySemanticsLabel('First log, unlocked Oct 23, 2026'),
      findsOneWidget,
    );
    expect(await storedOpenedAt(tester), _now + 1000);
    handle.dispose();
  });

  testWidgets('a later unlock is NEW in the preview and on the next visit', (
    tester,
  ) async {
    useTallView(tester);
    await tester.runAsync(() => unlockSeen(['first-log'], _morning));
    await openYou(tester);
    await openShelf(tester);
    await back(tester);
    expect(find.byType(NewDot), findsNothing);

    await unlockLive(tester, ['survivor'], _now + 5000);
    await settleDb(tester);
    expect(inPreview(find.byType(NewDot)), findsOneWidget);
    expect(previewMedals(tester).first, 'survivor');

    clock.now = _now + 10000;
    await openShelf(tester);
    final survivor = find.byKey(AwardsScreen.tileKey('survivor'));
    expect(
      find.descendant(of: survivor, matching: find.byType(NewDot)),
      findsOneWidget,
    );
    expect(inShelf(find.byType(NewDot)), findsOneWidget);
  });

  testWidgets('an unlock while the shelf is open shows unlocked and NEW', (
    tester,
  ) async {
    useTallView(tester);
    await tester.runAsync(() => unlockSeen(['first-log'], _morning));
    await openYou(tester);
    await openShelf(tester);
    await back(tester);
    clock.now = _now + 1000;
    await openShelf(tester);
    expect(find.byType(NewDot), findsNothing);

    await unlockLive(tester, ['survivor'], _now + 2000);
    await settleDb(tester);
    final survivor = find.byKey(AwardsScreen.tileKey('survivor'));
    expect(
      find.descendant(
        of: survivor,
        matching: find.text(l10n.gameAwardUnlockedOn('Oct 23, 2026')),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(of: survivor, matching: find.byType(NewDot)),
      findsOneWidget,
    );
  });

  testWidgets('the preview never writes awardsShelfOpenedAt', (tester) async {
    useTallView(tester);
    await tester.runAsync(() => unlockSeen(['first-log'], _morning));
    await openYou(tester);
    for (var i = 0; i < 5; i++) {
      await tester.tap(find.text(l10n.appTabHome));
      await settleDb(tester);
      await tester.tap(find.text(l10n.appTabYou));
      await settleDb(tester);
    }
    expect(container.read(settingsProvider).awardsShelfOpenedAt, isNull);
    expect(await storedOpenedAt(tester), isNull);
    expect(inPreview(find.byType(NewDot)), findsOneWidget);
  });

  testWidgets('3 unlocked, 15 locked: 18 tiles in catalog order, dates and '
      'desaturated locked medals with their condition', (tester) async {
    final handle = tester.ensureSemantics();
    useTallView(tester);
    await tester.runAsync(
      () => unlockSeen(['first-log', 'survivor', 'level-5'], _morning),
    );
    await openYou(tester);
    await openShelf(tester);

    final tiles = tester.widgetList<AwardTile>(find.byType(AwardTile));
    expect([for (final t in tiles) t.item.awardId], GameCatalog.awardIds);
    for (final id in ['first-log', 'survivor', 'level-5']) {
      final tile = find.byKey(AwardsScreen.tileKey(id));
      expect(
        find.descendant(of: tile, matching: find.text('Unlocked Oct 23, 2026')),
        findsOneWidget,
        reason: id,
      );
      expect(
        find.descendant(of: tile, matching: find.byType(ColorFiltered)),
        findsNothing,
      );
      expect(
        tester
            .widget<AwardMedal>(
              find.descendant(of: tile, matching: find.byType(AwardMedal)),
            )
            .locked,
        isFalse,
      );
    }
    final firstBudget = find.byKey(AwardsScreen.tileKey('first-budget'));
    expect(
      find.descendant(
        of: firstBudget,
        matching: find.text(l10n.gameAwardFirstBudgetCondition),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(of: firstBudget, matching: find.byType(ColorFiltered)),
      findsOneWidget,
    );
    expect(
      tester
          .widget<AwardMedal>(
            find.descendant(of: firstBudget, matching: find.byType(AwardMedal)),
          )
          .locked,
      isTrue,
    );
    expect(
      find.bySemanticsLabel('First budget, locked, Created your first budget'),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel('Survivor, unlocked Oct 23, 2026, new'),
      findsOneWidget,
    );
    handle.dispose();
  });

  testWidgets('5 unlocked: the preview shows the 4 newest, newest first', (
    tester,
  ) async {
    useTallView(tester);
    await tester.runAsync(() async {
      await unlockSeen(['level-5'], _morning - 5);
      await unlockSeen(['first-log'], _morning - 4);
      await unlockSeen(['survivor'], _morning - 3);
      await unlockSeen(['first-budget'], _morning - 2);
      await unlockSeen(['untouched'], _morning - 1);
    });
    await openYou(tester);
    expect(previewMedals(tester), [
      'untouched',
      'first-budget',
      'survivor',
      'first-log',
    ]);
    expect(
      tester.widget<Text>(find.byKey(AwardsPreviewSection.countKey)).data,
      '5 of 18 unlocked',
    );
  });

  testWidgets('1 unlocked: the preview pads with locked medals in catalog '
      'order', (tester) async {
    useTallView(tester);
    await tester.runAsync(() => unlockSeen(['survivor'], _morning));
    await openYou(tester);
    expect(previewMedals(tester), [
      'survivor',
      'first-log',
      'first-budget',
      'first-sms',
    ]);
  });

  testWidgets('a retired-award row is ignored', (tester) async {
    useTallView(tester);
    await tester.runAsync(() async {
      await unlockSeen(['first-log'], _morning);
      // A retired id, written straight to the throwaway test database.
      await db.customStatement(
        "INSERT INTO award_unlocks (award_id, unlocked_at, seen_at) "
        "VALUES ('retired-award', $_morning, $_morning)",
      );
    });
    await openYou(tester);
    expect(
      tester.widget<Text>(find.byKey(AwardsPreviewSection.countKey)).data,
      '1 of 18 unlocked',
    );
    expect(previewMedals(tester), isNot(contains('retired-award')));
    await openShelf(tester);
    expect(find.byType(AwardTile), findsNWidgets(18));
  });

  testWidgets('equal unlockedAt: the preview keeps catalog order', (
    tester,
  ) async {
    useTallView(tester);
    await tester.runAsync(
      () => unlockSeen(['survivor', 'first-log', 'level-5'], _morning),
    );
    await openYou(tester);
    expect(previewMedals(tester), [
      'first-log',
      'survivor',
      'level-5',
      'first-budget',
    ]);
  });

  for (final (name, stream) in [
    (
      'in error',
      () => Stream<List<AwardUnlock>>.error(
        DataError(Exception('disk'), StackTrace.empty),
      ),
    ),
    ('never emitting', () => StreamController<List<AwardUnlock>>().stream),
  ]) {
    testWidgets('unlocks $name: opening the shelf leaves '
        'awardsShelfOpenedAt unchanged', (tester) async {
      final scoped = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(db),
          stillClockTickOverride(),
          clockProvider.overrideWithValue(clock),
          awardRepositoryProvider.overrideWithValue(_WatchAll(db, stream)),
        ],
      );
      addTearDown(scoped.dispose);
      await tester.runAsync(scoped.read(settingsProvider.notifier).load);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: scoped,
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            theme: AppTheme.light,
            home: const AwardsScreen(),
          ),
        ),
      );
      await settleDb(tester);
      expect(tester.takeException(), isNull);
      expect(find.byType(AwardTile), findsNothing);
      expect(scoped.read(settingsProvider).awardsShelfOpenedAt, isNull);
      expect(await storedOpenedAt(tester), isNull);
    });
  }

  testWidgets('a failed save still renders the shelf', (tester) async {
    useTallView(tester);
    await tester.runAsync(() => unlockSeen(['first-log'], _morning));
    await tester.runAsync(() => failSettingsWrites(db));
    await openYou(tester);
    await openShelf(tester);
    expect(tester.takeException(), isNull);
    expect(find.byType(AwardTile), findsNWidgets(18));
    expect(inShelf(find.byType(NewDot)), findsOneWidget);
    expect(container.read(settingsProvider).awardsShelfOpenedAt, isNull);
  });

  testWidgets('NewDot: 10px accent circle that reads "new"', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: AppTheme.light,
        home: const Center(child: NewDot()),
      ),
    );
    expect(tester.getSize(find.byType(NewDot)), const Size.square(10));
    expect(find.bySemanticsLabel('new'), findsOneWidget);
    final box = tester.widget<DecoratedBox>(
      find.descendant(
        of: find.byType(NewDot),
        matching: find.byType(DecoratedBox),
      ),
    );
    expect((box.decoration as BoxDecoration).color, AppColors.light.accent);
    handle.dispose();
  });

  test('the accent dot reaches 3:1 on surfaceRaised and pageBg in every '
      'theme', () {
    for (final colors in [AppColors.light, AppColors.dark, AppColors.amoled]) {
      expect(
        contrastRatio(colors.accent, colors.surfaceRaised),
        greaterThanOrEqualTo(3),
      );
      expect(
        contrastRatio(colors.accent, colors.pageBg),
        greaterThanOrEqualTo(3),
      );
    }
  });

  group('at a text scale of 2.0 on a 360dp phone', () {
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
      await expectLater(tester, meetsGuideline(textContrastGuideline));
    }

    testWidgets('You and Awards pass and do not overflow', (tester) async {
      final handle = tester.ensureSemantics();
      tester.view.devicePixelRatio = 3;
      tester.view.physicalSize = const Size(360 * 3, 740 * 3);
      addTearDown(tester.view.reset);
      await tester.runAsync(
        () =>
            unlockSeen(['first-log', 'period-streak-12', 'level-30'], _morning),
      );
      await openYou(tester);
      await checkGuidelines(tester);

      await openShelf(tester);
      await checkGuidelines(tester);
      // Scroll through every tile.
      await tester.scrollUntilVisible(
        find.byKey(AwardsScreen.tileKey(GameCatalog.awardIds.last)),
        300,
        scrollable: inShelf(find.byType(Scrollable)).first,
      );
      await tester.pumpAndSettle();
      await checkGuidelines(tester);
      handle.dispose();
    });
  });
}

/// An [AwardRepository] whose [watchAll] is [_stream].
class _WatchAll extends AwardRepository {
  _WatchAll(super.db, this._stream);

  final Stream<List<AwardUnlock>> Function() _stream;

  @override
  Stream<List<AwardUnlock>> watchAll() => _stream();
}
