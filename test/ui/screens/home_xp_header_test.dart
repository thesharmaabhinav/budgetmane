import 'package:budgetmane/domain/game/model/xp_header_data.dart';
import 'package:budgetmane/l10n/app_localizations.dart';
import 'package:budgetmane/state/game/xp_header_provider.dart';
import 'package:budgetmane/ui/screens/home/home_screen.dart';
import 'package:budgetmane/ui/screens/home/register_xp_header.dart';
import 'package:budgetmane/ui/screens/home/xp_header.dart';
import 'package:budgetmane/ui/shell/registrations.dart';
import 'package:budgetmane/ui/shell/shell_entries.dart';
import 'package:budgetmane/ui/theme/app_colors.dart';
import 'package:budgetmane/ui/theme/app_theme.dart';
import 'package:budgetmane/ui/widgets/level_badge.dart';
import 'package:budgetmane/ui/widgets/xp_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/contrast.dart';
import '../shell/shell_harness.dart' show english;

/// The header data a test sets.
class _Header extends Notifier<AsyncValue<XpHeaderData>> {
  _Header(this._initial);

  final AsyncValue<XpHeaderData> _initial;

  @override
  AsyncValue<XpHeaderData> build() => _initial;

  void set(AsyncValue<XpHeaderData> value) => state = value;
}

XpHeaderData header(int level, int into, int next, [int streak = 0]) =>
    XpHeaderData(
      level: level,
      xpIntoLevel: into,
      xpForNextLevel: next,
      logStreak: streak,
    );

void main() {
  late AppLocalizations l10n;

  setUpAll(() async => l10n = await english());

  late NotifierProvider<_Header, AsyncValue<XpHeaderData>> source;

  /// Home with the real `xpHeader` registration, fed [initial], and a
  /// stand-in health card below it.
  Future<void> openHome(
    WidgetTester tester,
    AsyncValue<XpHeaderData> initial, {
    bool disableAnimations = false,
    bool withHealthCard = false,
  }) async {
    source = NotifierProvider<_Header, AsyncValue<XpHeaderData>>(
      () => _Header(initial),
    );
    final r = AppRegistrations();
    registerXpHeader(r);
    if (withHealthCard) {
      r.homeSlots.register(
        HomeSlot.healthCard,
        (_) => const SizedBox(key: ValueKey('healthCard'), height: 40),
      );
    }
    await tester.pumpWidget(
      ProviderScope(
        overrides: [xpHeaderProvider.overrideWith((ref) => ref.watch(source))],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          theme: AppTheme.light,
          builder: (context, app) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(disableAnimations: disableAnimations),
            child: app!,
          ),
          home: Material(child: HomeScreen(slots: r.homeSlots)),
        ),
      ),
    );
    await tester.pump();
  }

  Future<void> setHeader(WidgetTester tester, XpHeaderData data) async {
    final container = ProviderScope.containerOf(
      tester.element(find.byType(HomeScreen)),
    );
    container.read(source.notifier).set(AsyncData(data));
    await tester.pump();
  }

  String progress(WidgetTester tester) =>
      tester.widget<Text>(find.byKey(XpHeader.progressKey)).data!;

  double fraction(WidgetTester tester) =>
      (tester.widget<CustomPaint>(find.byKey(XpBar.barKey)).painter!
              as XpBarPainter)
          .fraction;

  double badgeScale(WidgetTester tester) =>
      tester.state<LevelBadgeState>(find.byType(LevelBadge)).scale;

  group('semanticsLabel', () {
    test('streak 0 drops the streak clause', () {
      expect(
        XpHeader.semanticsLabel(l10n, header(1, 0, 100)),
        'Level 1, 0 of 100 XP to level 2',
      );
    });
    test('streak 1 is singular', () {
      expect(
        XpHeader.semanticsLabel(l10n, header(8, 400, 800, 1)),
        'Level 8, 400 of 800 XP to level 9, 1-day logging streak',
      );
    });
    test('streak 12', () {
      expect(
        XpHeader.semanticsLabel(l10n, header(8, 400, 800, 12)),
        'Level 8, 400 of 800 XP to level 9, 12-day logging streak',
      );
    });
    test('thousands are grouped', () {
      expect(
        XpHeader.semanticsLabel(l10n, header(10, 100, 1000)),
        'Level 10, 100 of 1,000 XP to level 11',
      );
    });
  });

  testWidgets('level 8: badge 8, "400 / 800 XP", flame 12, one TalkBack '
      'node', (tester) async {
    final handle = tester.ensureSemantics();
    await openHome(tester, AsyncData(header(8, 400, 800, 12)));
    expect(
      find.descendant(of: find.byType(LevelBadge), matching: find.text('8')),
      findsOneWidget,
    );
    expect(progress(tester), '400 / 800 XP');
    final streak = find.byKey(XpHeader.streakKey);
    expect(streak, findsOneWidget);
    expect(
      find.descendant(of: streak, matching: find.text('12')),
      findsOneWidget,
    );
    expect(fraction(tester), closeTo(0.5, 1e-9));
    expect(
      find.bySemanticsLabel(
        'Level 8, 400 of 800 XP to level 9, 12-day logging streak',
      ),
      findsOneWidget,
    );
    final style = tester.widget<Text>(find.byKey(XpHeader.progressKey)).style!;
    expect(style.color, AppColors.light.inkSecondary);
    handle.dispose();
  });

  testWidgets('a fresh user: badge 1, "0 / 100 XP", empty bar, no streak', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await openHome(tester, AsyncData(header(1, 0, 100)));
    expect(
      find.descendant(of: find.byType(LevelBadge), matching: find.text('1')),
      findsOneWidget,
    );
    expect(progress(tester), '0 / 100 XP');
    expect(fraction(tester), 0);
    expect(find.byKey(XpHeader.streakKey), findsNothing);
    expect(
      find.bySemanticsLabel('Level 1, 0 of 100 XP to level 2'),
      findsOneWidget,
    );
    handle.dispose();
  });

  testWidgets('streak 1 reads "1-day logging streak"', (tester) async {
    final handle = tester.ensureSemantics();
    await openHome(tester, AsyncData(header(2, 10, 200, 1)));
    expect(
      find.bySemanticsLabel(
        'Level 2, 10 of 200 XP to level 3, 1-day logging streak',
      ),
      findsOneWidget,
    );
    handle.dispose();
  });

  testWidgets('thousands: "100 / 1,000 XP"', (tester) async {
    await openHome(tester, AsyncData(header(10, 100, 1000)));
    expect(progress(tester), '100 / 1,000 XP');
  });

  testWidgets('XP up: the bar animates 0.50 → 0.55, no pulse', (tester) async {
    await openHome(tester, AsyncData(header(8, 400, 800)));
    await setHeader(tester, header(8, 440, 800));
    expect(progress(tester), '440 / 800 XP');
    await tester.pump(const Duration(milliseconds: 200));
    expect(fraction(tester), inExclusiveRange(0.5, 0.55));
    expect(badgeScale(tester), 1);
    await tester.pump(const Duration(milliseconds: 200));
    expect(fraction(tester), closeTo(0.55, 1e-9));
  });

  testWidgets('level up: the bar wraps to the new fraction and the badge '
      'pulses', (tester) async {
    await openHome(tester, AsyncData(header(8, 750, 800)));
    await setHeader(tester, header(9, 50, 900));
    await tester.pump(const Duration(milliseconds: 450));
    expect(badgeScale(tester), greaterThan(1));
    expect(fraction(tester), closeTo(50 / 900, 1e-9));
    await tester.pump(const Duration(milliseconds: 450));
    expect(badgeScale(tester), 1);
    expect(
      find.descendant(of: find.byType(LevelBadge), matching: find.text('9')),
      findsOneWidget,
    );
  });

  testWidgets('correction down: badge shows 8, no pulse, no message', (
    tester,
  ) async {
    await openHome(tester, AsyncData(header(9, 50, 900)));
    final texts = tester.widgetList(find.byType(Text)).length;
    await setHeader(tester, header(8, 750, 800));
    await tester.pump(const Duration(milliseconds: 200));
    expect(badgeScale(tester), 1);
    await tester.pump(const Duration(milliseconds: 200));
    expect(fraction(tester), closeTo(0.9375, 1e-9));
    expect(
      find.descendant(of: find.byType(LevelBadge), matching: find.text('8')),
      findsOneWidget,
    );
    expect(tester.widgetList(find.byType(Text)).length, texts);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('reduce motion: the bar jumps and the badge does not pulse', (
    tester,
  ) async {
    await openHome(
      tester,
      AsyncData(header(8, 400, 800)),
      disableAnimations: true,
    );
    await setHeader(tester, header(8, 440, 800));
    expect(fraction(tester), closeTo(0.55, 1e-9));
    await setHeader(tester, header(9, 50, 900));
    expect(fraction(tester), closeTo(50 / 900, 1e-9));
    expect(badgeScale(tester), 1);
  });

  testWidgets('loading renders nothing', (tester) async {
    await openHome(tester, const AsyncLoading());
    expect(find.byType(XpHeader, skipOffstage: false), findsOneWidget);
    expect(find.byType(LevelBadge), findsNothing);
    expect(find.byType(XpBar), findsNothing);
    expect(
      tester.getSize(find.byType(XpHeader, skipOffstage: false)).height,
      0,
    );
  });

  testWidgets('an error renders nothing', (tester) async {
    await openHome(tester, AsyncError(StateError('boom'), StackTrace.empty));
    expect(tester.takeException(), isNull);
    expect(find.byType(LevelBadge), findsNothing);
    expect(
      tester.getSize(find.byType(XpHeader, skipOffstage: false)).height,
      0,
    );
  });

  testWidgets('the header renders first on Home, above the health card', (
    tester,
  ) async {
    expect(buildRegistrations().homeSlots[HomeSlot.xpHeader], isNotNull);
    await openHome(
      tester,
      AsyncData(header(8, 400, 800, 12)),
      withHealthCard: true,
    );
    final xp = tester.getRect(find.byType(XpHeader));
    final card = tester.getRect(find.byKey(const ValueKey('healthCard')));
    expect(xp.bottom, lessThanOrEqualTo(card.top));
  });

  test('the fill reaches 3:1 on its track and the meta text 4.5:1 on the '
      'page in every theme', () {
    for (final colors in [AppColors.light, AppColors.dark, AppColors.amoled]) {
      expect(
        contrastRatio(colors.accent, colors.mutedFill),
        greaterThanOrEqualTo(3),
      );
      expect(
        contrastRatio(colors.inkSecondary, colors.pageBg),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        contrastRatio(colors.inkPrimary, colors.pageBg),
        greaterThanOrEqualTo(3),
      );
      // The level number is display-size large text.
      expect(
        contrastRatio(colors.onEmber, colors.ember),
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

    testWidgets('no overflow, the badge grows, guidelines pass', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      tester.view.devicePixelRatio = 3;
      tester.view.physicalSize = const Size(360 * 3, 740 * 3);
      addTearDown(tester.view.reset);
      await openHome(tester, AsyncData(header(10, 999, 1000, 120)));
      expect(tester.takeException(), isNull);
      final badge = tester.getSize(find.byKey(LevelBadge.circleKey));
      expect(badge.width, greaterThan(LevelBadge.minDiameter));
      final xp = tester.getRect(find.byType(XpHeader));
      for (final key in [XpHeader.progressKey, XpHeader.streakKey]) {
        final r = tester.getRect(find.byKey(key));
        expect(r.right, lessThanOrEqualTo(xp.right + 0.01));
      }
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      handle.dispose();
    });
  });
}
