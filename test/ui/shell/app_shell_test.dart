import 'package:budgetmane/l10n/app_localizations.dart';
import 'package:budgetmane/ui/screens/home/home_screen.dart';
import 'package:budgetmane/ui/screens/you/you_screen.dart';
import 'package:budgetmane/ui/shell/app_shell.dart';
import 'package:budgetmane/ui/shell/glass_surface.dart';
import 'package:budgetmane/ui/shell/nav_pill.dart';
import 'package:budgetmane/ui/shell/registrations.dart';
import 'package:budgetmane/ui/shell/shell_entries.dart';
import 'package:budgetmane/ui/shell/shell_insets.dart';
import 'package:budgetmane/ui/theme/app_colors.dart';
import 'package:budgetmane/ui/theme/app_theme.dart';
import 'package:budgetmane/ui/theme/app_tokens.dart';
import 'package:budgetmane/ui/theme/app_typography.dart';
import 'package:budgetmane/ui/widgets/sheets/app_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'shell_harness.dart';

void main() {
  late AppLocalizations l10n;
  late List<MethodCall> platformCalls;

  setUpAll(() async => l10n = await english());

  setUp(() {
    platformCalls = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          platformCalls.add(call);
          return null;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  bool exited() => platformCalls.any((c) => c.method == 'SystemNavigator.pop');

  Finder inPill(Finder f) =>
      find.descendant(of: find.byType(NavPill), matching: f);

  Future<void> back(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
  }

  Future<void> pushOnYou(WidgetTester tester) async {
    await tester.tap(find.text(l10n.appTabYou));
    await tester.pumpAndSettle();
    Navigator.of(tester.element(find.byType(YouScreen)))
        .push(MaterialPageRoute<void>(builder: (_) => const Text('detail')));
    await tester.pumpAndSettle();
    expect(find.text('detail'), findsOneWidget);
  }

  testWidgets('default pill: Home then You, active Fill in ember, inactive '
      'Regular in inkSecondary, nav-label text', (tester) async {
    await pumpShell(tester);
    const colors = AppColors.light;

    final home = tester.getCenter(inPill(find.text(l10n.appTabHome)));
    final you = tester.getCenter(inPill(find.text(l10n.appTabYou)));
    expect(home.dx, lessThan(you.dx));

    final homeIcon = tester.widget<Icon>(
      inPill(find.byIcon(PhosphorIconsFill.house)),
    );
    expect(homeIcon.color, colors.ember);
    expect(find.byIcon(PhosphorIconsRegular.house), findsNothing);
    final youIcon = tester.widget<Icon>(
      inPill(find.byIcon(PhosphorIconsRegular.user)),
    );
    expect(youIcon.color, colors.inkSecondary);
    expect(find.byIcon(PhosphorIconsFill.user), findsNothing);

    for (final (label, color) in [
      (l10n.appTabHome, colors.ember),
      (l10n.appTabYou, colors.inkSecondary),
    ]) {
      final style = tester.widget<Text>(inPill(find.text(label))).style!;
      expect(style.fontFamily, AppTypography.navLabel.fontFamily);
      expect(style.fontSize, AppTypography.navLabel.fontSize);
      expect(style.fontWeight, AppTypography.navLabel.fontWeight);
      expect(style.color, color);
    }

    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.byType(YouScreen), findsNothing);
  });

  testWidgets('tapping You selects it and swaps the icons', (tester) async {
    await pumpShell(tester);
    await tester.tap(find.text(l10n.appTabYou));
    await tester.pumpAndSettle();

    expect(find.byType(YouScreen), findsOneWidget);
    expect(find.byType(HomeScreen), findsNothing);
    expect(inPill(find.byIcon(PhosphorIconsFill.user)), findsOneWidget);
    expect(inPill(find.byIcon(PhosphorIconsRegular.house)), findsOneWidget);
  });

  group('back', () {
    testWidgets('with a sheet open closes only the sheet', (tester) async {
      await pumpShell(tester);
      await pushOnYou(tester);
      showAppSheet<void>(
        context: tester.element(find.text('detail')),
        builder: (_) => const SizedBox(height: 100, child: Text('sheet')),
      );
      await tester.pumpAndSettle();

      await back(tester);

      expect(find.text('sheet'), findsNothing);
      expect(find.text('detail'), findsOneWidget);
      expect(inPill(find.byIcon(PhosphorIconsFill.user)), findsOneWidget);
      expect(exited(), isFalse);
    });

    testWidgets('on a pushed route pops to the tab root', (tester) async {
      await pumpShell(tester);
      await pushOnYou(tester);

      await back(tester);

      expect(find.text('detail'), findsNothing);
      expect(find.byType(YouScreen), findsOneWidget);
      expect(inPill(find.byIcon(PhosphorIconsFill.user)), findsOneWidget);
      expect(exited(), isFalse);
    });

    testWidgets('at a tab root switches to Home', (tester) async {
      await pumpShell(tester);
      await tester.tap(find.text(l10n.appTabYou));
      await tester.pumpAndSettle();

      await back(tester);

      expect(find.byType(HomeScreen), findsOneWidget);
      expect(find.byType(YouScreen), findsNothing);
      expect(inPill(find.byIcon(PhosphorIconsFill.house)), findsOneWidget);
      expect(exited(), isFalse);
    });

    testWidgets('at the Home root exits the app', (tester) async {
      await pumpShell(tester);
      await back(tester);
      expect(exited(), isTrue);
    });
  });

  testWidgets('a tab keeps its stack across tab switches', (tester) async {
    await pumpShell(tester);
    await pushOnYou(tester);

    await tester.tap(find.text(l10n.appTabHome));
    await tester.pumpAndSettle();
    expect(find.text('detail'), findsNothing);
    expect(find.byType(HomeScreen), findsOneWidget);

    await tester.tap(find.text(l10n.appTabYou));
    await tester.pumpAndSettle();
    expect(find.text('detail'), findsOneWidget);
  });

  testWidgets('the pill hides while the keyboard is open', (tester) async {
    addTearDown(tester.view.reset);
    await pumpShell(tester);
    expect(find.byType(NavPill), findsOneWidget);

    tester.view.viewInsets = const FakeViewPadding(bottom: 900);
    await tester.pumpAndSettle();
    expect(find.byType(NavPill), findsNothing);

    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    expect(find.byType(NavPill), findsOneWidget);
  });

  testWidgets('content clears the pill and the pill sits above the gesture '
      'inset', (tester) async {
    tester.view.viewPadding = const FakeViewPadding(bottom: 72);
    tester.view.padding = const FakeViewPadding(bottom: 72);
    addTearDown(tester.view.reset);
    await pumpShell(tester);

    final inset = 72 / tester.view.devicePixelRatio;
    final screenHeight =
        tester.view.physicalSize.height / tester.view.devicePixelRatio;
    final list = tester.widget<ListView>(
      find.descendant(
        of: find.byType(HomeScreen),
        matching: find.byType(ListView),
      ),
    );
    // Home carries the FAB, so it reserves fabClearance instead.
    expect(
      (list.padding! as EdgeInsets).bottom,
      AppSpacing.fabClearance + inset,
    );
    expect(
      ShellInsets.scrollBottom(tester.element(find.byType(HomeScreen))),
      AppSpacing.navClearance + inset,
    );

    final pill = tester.getRect(find.byType(NavPill));
    expect(pill.bottom, lessThanOrEqualTo(screenHeight - inset));
    expect(pill.bottom, screenHeight - inset - kNavPillMargin);
    expect(pill.height, kNavPillHeight);
    final fab = tester.getRect(find.byKey(HomeScreen.fabKey));
    expect(fab.bottom, lessThanOrEqualTo(pill.top));
    expect(
      screenHeight - pill.top,
      lessThanOrEqualTo(AppSpacing.navClearance + inset),
    );
  });

  group('blob', () {
    double blobLeft(WidgetTester tester) =>
        tester.getTopLeft(find.byKey(NavPill.blobKey)).dx;

    testWidgets('slides to the new tab over kNavBlobSlide', (tester) async {
      await pumpShell(tester);
      final start = blobLeft(tester);

      await tester.tap(find.text(l10n.appTabYou));
      await tester.pump();
      final blob = tester.widget<AnimatedPositioned>(
        find.byKey(NavPill.blobKey),
      );
      expect(blob.duration, kNavBlobSlide);

      await tester.pump(kNavBlobSlide ~/ 2);
      final mid = blobLeft(tester);
      await tester.pumpAndSettle();
      final end = blobLeft(tester);

      expect(end, greaterThan(start));
      expect(mid, greaterThan(start));
      expect(mid, lessThan(end));
      final you = tester.getCenter(inPill(find.text(l10n.appTabYou))).dx;
      final blobCenter = tester.getCenter(find.byKey(NavPill.blobKey)).dx;
      expect(blobCenter, moreOrLessEquals(you, epsilon: 0.01));
    });

    testWidgets('jumps when animations are removed', (tester) async {
      await pumpShell(tester, disableAnimations: true);
      final start = blobLeft(tester);

      await tester.tap(find.text(l10n.appTabYou));
      await tester.pump();
      final blob = tester.widget<AnimatedPositioned>(
        find.byKey(NavPill.blobKey),
      );
      expect(blob.duration, Duration.zero);
      await tester.pump();
      final jumped = blobLeft(tester);
      await tester.pumpAndSettle();
      expect(jumped, greaterThan(start));
      expect(jumped, blobLeft(tester));
    });

    for (final (name, theme, colors, alpha) in [
      ('light', AppTheme.light, AppColors.light, kNavBlobAlphaLight),
      ('dark', AppTheme.dark, AppColors.dark, kNavBlobAlphaDark),
    ]) {
      testWidgets('is inkPrimary at $alpha alpha in $name', (tester) async {
        await pumpShell(tester, theme: theme);
        final box = tester.widget<DecoratedBox>(
          find.descendant(
            of: find.byKey(NavPill.blobKey),
            matching: find.byType(DecoratedBox),
          ),
        );
        final decoration = box.decoration as BoxDecoration;
        expect(decoration.color, colors.inkPrimary.withValues(alpha: alpha));
        expect(decoration.borderRadius, BorderRadius.circular(kNavBlobRadius));
        final pill = tester.getRect(find.byType(NavPill));
        final blob = tester.getRect(find.byKey(NavPill.blobKey));
        expect(blob.top - pill.top, kNavBlobInset);
        expect(pill.bottom - blob.bottom, kNavBlobInset);
      });
    }
  });

  testWidgets('the pill has no drop shadow', (tester) async {
    await pumpShell(tester);
    final boxes = tester.widgetList<DecoratedBox>(
      find.descendant(
        of: find.byType(NavPill),
        matching: find.byType(DecoratedBox),
      ),
    );
    for (final box in boxes) {
      final d = box.decoration;
      if (d is BoxDecoration) expect(d.boxShadow, isNull);
    }
  });

  testWidgets('nav items meet the tap-target guidelines', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpShell(tester);
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

    for (final label in [l10n.appTabHome, l10n.appTabYou]) {
      final size = tester.getSize(
        find
            .ancestor(
              of: inPill(find.text(label)),
              matching: find.byType(GestureDetector),
            )
            .first,
      );
      expect(size.width, greaterThanOrEqualTo(AppSpacing.touchMin));
      expect(size.height, greaterThanOrEqualTo(AppSpacing.touchMin));
    }

    expect(
      tester.getSemantics(find.bySemanticsLabel(l10n.appTabHome)),
      isSemantics(isButton: true, isSelected: true, hasTapAction: true),
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel(l10n.appTabYou)),
      isSemantics(isButton: true, isSelected: false, hasTapAction: true),
    );
    handle.dispose();
  });

  testWidgets('content registered through AppRegistrations shows in the '
      'shell', (tester) async {
    // buildRegistrations() fills every Home slot, so probe a bare Home.
    final r = AppRegistrations();
    registerHome(r);
    registerYou(r);
    r
      ..homeSlots.register(HomeSlot.xpHeader, (_) => const Text('slot probe'))
      ..addYouSection(
        10,
        YouSection(id: 'probe', builder: (_) => const Text('probe')),
      );
    await pumpShell(tester, registrations: r);
    expect(find.text('slot probe'), findsOneWidget);
    expect(find.text('probe'), findsNothing);

    await tester.tap(find.text(l10n.appTabYou));
    await tester.pumpAndSettle();
    expect(find.text('probe'), findsOneWidget);
    expect(find.text('slot probe'), findsNothing);
  });

  for (final (name, theme, colors, icons) in [
    ('light', AppTheme.light, AppColors.light, Brightness.dark),
    ('dark', AppTheme.dark, AppColors.dark, Brightness.light),
  ]) {
    testWidgets('$name: transparent system bars with $icons icons', (
      tester,
    ) async {
      await pumpShell(tester, theme: theme);
      final style = tester
          .widget<AnnotatedRegion<SystemUiOverlayStyle>>(
            find.descendant(
              of: find.byType(AppShell),
              matching: find.byType(AnnotatedRegion<SystemUiOverlayStyle>),
            ),
          )
          .value;
      expect(style.statusBarColor, Colors.transparent);
      expect(style.systemNavigationBarColor, Colors.transparent);
      expect(style.systemNavigationBarDividerColor, Colors.transparent);
      expect(style.statusBarIconBrightness, icons);
      expect(style.systemNavigationBarIconBrightness, icons);
    });

    testWidgets('$name: the pill glass is navBg at kNavPillBlur', (
      tester,
    ) async {
      await pumpShell(tester, theme: theme);
      final glass = tester.widget<GlassSurface>(
        find.descendant(
          of: find.byType(NavPill),
          matching: find.byType(GlassSurface),
        ),
      );
      expect(glass.tint, colors.navBg);
      expect(glass.blur, kNavPillBlur);
    });
  }

  test('tab orders leave room for the later tabs', () {
    expect(
      [
        TabOrder.home,
        TabOrder.budgets,
        TabOrder.inbox,
        TabOrder.insights,
        TabOrder.you,
      ],
      [0, 10, 20, 30, 40],
    );
    final tabs = buildRegistrations().tabs.entries;
    expect(
      [for (final t in tabs) t.id],
      [TabId.home, TabId.budgets, TabId.inbox, TabId.insights, TabId.you],
    );
  });
}
