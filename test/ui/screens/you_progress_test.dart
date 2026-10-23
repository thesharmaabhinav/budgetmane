import 'package:budgetmane/domain/game/model/award_shelf_item.dart';
import 'package:budgetmane/domain/game/model/xp_header_data.dart';
import 'package:budgetmane/domain/game/model/you_progress_data.dart';
import 'package:budgetmane/l10n/app_localizations.dart';
import 'package:budgetmane/state/game/awards_shelf_provider.dart';
import 'package:budgetmane/state/game/xp_header_provider.dart';
import 'package:budgetmane/ui/screens/awards/register_awards.dart';
import 'package:budgetmane/ui/screens/you/progress_section.dart';
import 'package:budgetmane/ui/screens/you/you_screen.dart';
import 'package:budgetmane/ui/shell/shell_entries.dart';
import 'package:budgetmane/ui/theme/app_theme.dart';
import 'package:budgetmane/ui/widgets/level_badge.dart';
import 'package:budgetmane/ui/widgets/xp_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fixed_clock.dart';

YouProgressData progress(
  int level,
  int into,
  int next,
  int total, [
  int streak = 0,
]) => YouProgressData(
  header: XpHeaderData(
    level: level,
    xpIntoLevel: into,
    xpForNextLevel: next,
    logStreak: streak,
  ),
  totalXp: total,
);

void main() {
  /// The You tab with the real `registerAwards` sections, the progress fed
  /// [value] and no unlocks.
  Future<void> openYou(
    WidgetTester tester,
    AsyncValue<YouProgressData> value,
  ) async {
    final r = AppRegistrations();
    registerAwards(r);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          youProgressProvider.overrideWithValue(value),
          awardsPreviewProvider.overrideWithValue(
            AsyncData<List<AwardShelfItem>>(
              shelfItems(const [], openedAt: null, clock: FixedClock(0)),
            ),
          ),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          theme: AppTheme.light,
          home: Material(child: YouScreen(sections: r.youSections)),
        ),
      ),
    );
    await tester.pump();
  }

  String text(WidgetTester tester, Key key) =>
      tester.widget<Text>(find.byKey(key)).data!;

  testWidgets('a fresh user: badge 1, "0 / 100 XP", "0 XP total", no '
      'streak line', (tester) async {
    final handle = tester.ensureSemantics();
    await openYou(tester, AsyncData(progress(1, 0, 100, 0)));
    expect(
      find.descendant(of: find.byType(LevelBadge), matching: find.text('1')),
      findsOneWidget,
    );
    expect(text(tester, ProgressSection.progressKey), '0 / 100 XP');
    expect(text(tester, ProgressSection.totalKey), '0 XP total');
    expect(find.byKey(ProgressSection.streakKey), findsNothing);
    expect(
      find.bySemanticsLabel('Level 1, 0 of 100 XP to level 2, 0 XP total'),
      findsOneWidget,
    );
    handle.dispose();
  });

  testWidgets('3200 XP, streak 12: badge 8, "400 / 800 XP", "3,200 XP '
      'total", "12-day logging streak"', (tester) async {
    final handle = tester.ensureSemantics();
    await openYou(tester, AsyncData(progress(8, 400, 800, 3200, 12)));
    expect(
      find.descendant(of: find.byType(LevelBadge), matching: find.text('8')),
      findsOneWidget,
    );
    expect(find.byType(XpBar), findsOneWidget);
    expect(text(tester, ProgressSection.progressKey), '400 / 800 XP');
    expect(text(tester, ProgressSection.totalKey), '3,200 XP total');
    expect(
      find.descendant(
        of: find.byKey(ProgressSection.streakKey),
        matching: find.text('12-day logging streak'),
      ),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel(
        'Level 8, 400 of 800 XP to level 9, 12-day logging streak, '
        '3,200 XP total',
      ),
      findsOneWidget,
    );
    handle.dispose();
  });

  testWidgets('Progress renders above the awards preview', (tester) async {
    await openYou(tester, AsyncData(progress(8, 400, 800, 3200, 12)));
    final progressRect = tester.getRect(find.byType(ProgressSection));
    final awards = tester.getRect(find.text('Awards'));
    expect(progressRect.bottom, lessThanOrEqualTo(awards.top));
  });

  testWidgets('loading renders nothing', (tester) async {
    await openYou(tester, const AsyncLoading());
    expect(find.byType(LevelBadge), findsNothing);
    expect(
      tester.getSize(find.byType(ProgressSection, skipOffstage: false)).height,
      0,
    );
  });

  testWidgets('an error renders nothing', (tester) async {
    await openYou(tester, AsyncError(StateError('boom'), StackTrace.empty));
    expect(tester.takeException(), isNull);
    expect(find.byType(LevelBadge), findsNothing);
    expect(
      tester.getSize(find.byType(ProgressSection, skipOffstage: false)).height,
      0,
    );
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

    testWidgets('no overflow, guidelines pass', (tester) async {
      final handle = tester.ensureSemantics();
      tester.view.devicePixelRatio = 3;
      tester.view.physicalSize = const Size(360 * 3, 740 * 3);
      addTearDown(tester.view.reset);
      await openYou(tester, AsyncData(progress(30, 2999, 3000, 1234567, 365)));
      expect(tester.takeException(), isNull);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      handle.dispose();
    });
  });
}
