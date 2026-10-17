import 'package:budgetmane/ui/theme/app_colors.dart';
import 'package:budgetmane/ui/theme/app_theme.dart';
import 'package:budgetmane/ui/theme/app_tokens.dart';
import 'package:budgetmane/ui/widgets/sheets/app_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late BuildContext launcher;

  Future<void> pumpHost(
    WidgetTester tester, {
    bool disableAnimations = false,
  }) => tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.dark,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(disableAnimations: disableAnimations),
        child: child!,
      ),
      home: Builder(
        builder: (context) {
          launcher = context;
          return const Scaffold();
        },
      ),
    ),
  );

  double? blurSigma(WidgetTester tester) {
    final filters = tester
        .widgetList<BackdropFilter>(find.byType(BackdropFilter))
        .where((f) => f.enabled);
    if (filters.isEmpty) return null;
    final match = RegExp(r'blur\(([\d.]+)')
        .firstMatch(filters.single.filter.toString());
    return double.parse(match!.group(1)!);
  }

  testWidgets('sheet uses surfaceRaised and xl top corners', (tester) async {
    await pumpHost(tester);
    showAppSheet<void>(
      context: launcher,
      builder: (_) => const SizedBox(height: 200, child: Text('body')),
    );
    await tester.pumpAndSettle();

    final sheet = tester.widget<BottomSheet>(find.byType(BottomSheet));
    expect(sheet.backgroundColor, AppColors.dark.surfaceRaised);
    expect(sheet.elevation, 0);
    expect(
      sheet.shape,
      const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
      ),
    );
    expect(find.text('body'), findsOneWidget);
  });

  testWidgets('enters in 300ms decelerate, exits in 200ms accelerate', (
    tester,
  ) async {
    await pumpHost(tester);
    final result = showAppSheet<String>(
      context: launcher,
      builder: (context) => TextButton(
        onPressed: () => Navigator.of(context).pop('done'),
        child: const Text('close'),
      ),
    );
    await tester.pump();

    final route = ModalRoute.of(tester.element(find.text('close')))!;
    expect(route, isA<AppSheetRoute<String>>());
    final sheetRoute = route as AppSheetRoute<String>;
    expect(sheetRoute.sheetAnimationStyle, same(kSheetAnimationStyle));
    expect(kSheetAnimationStyle.duration, AppMotion.sheetEnter);
    expect(kSheetAnimationStyle.curve, AppMotion.sheetEnterCurve);
    expect(kSheetAnimationStyle.reverseDuration, AppMotion.sheetExit);
    expect(kSheetAnimationStyle.reverseCurve, AppMotion.sheetExitCurve);
    expect(route.transitionDuration, const Duration(milliseconds: 300));
    expect(route.reverseTransitionDuration, const Duration(milliseconds: 200));
    expect(sheetRoute.modalBarrierColor, Colors.black.withValues(alpha: 0.32));

    await tester.pump(const Duration(milliseconds: 299));
    expect(route.animation!.status, AnimationStatus.forward);
    await tester.pump(const Duration(milliseconds: 2));
    expect(route.animation!.status, AnimationStatus.completed);

    await tester.tap(find.text('close'));
    await tester.pump();
    expect(route.animation!.status, AnimationStatus.reverse);
    await tester.pump(const Duration(milliseconds: 201));
    await tester.pump();
    expect(find.text('close'), findsNothing);
    expect(await result, 'done');
  });

  testWidgets('the scrim blur follows the route from 0 to 14 sigma', (
    tester,
  ) async {
    await pumpHost(tester);
    showAppSheet<void>(
      context: launcher,
      builder: (_) => const SizedBox(height: 100),
    );
    await tester.pump();
    expect(blurSigma(tester), isNull);

    await tester.pump(const Duration(milliseconds: 150));
    final mid = blurSigma(tester)!;
    expect(mid, greaterThan(0));
    expect(mid, lessThan(kSheetBlur));

    await tester.pumpAndSettle();
    expect(blurSigma(tester), kSheetBlur);

    Navigator.of(launcher).pop();
    await tester.pumpAndSettle();
    expect(blurSigma(tester), isNull);
  });

  testWidgets('tapping the scrim closes the sheet', (tester) async {
    await pumpHost(tester);
    showAppSheet<void>(
      context: launcher,
      builder: (_) => const SizedBox(height: 100, child: Text('body')),
    );
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.text('body'), findsNothing);
  });

  testWidgets('with isDismissible: false the scrim tap keeps it open', (
    tester,
  ) async {
    await pumpHost(tester);
    showAppSheet<void>(
      context: launcher,
      isDismissible: false,
      builder: (_) => const SizedBox(height: 100, child: Text('body')),
    );
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.text('body'), findsOneWidget);
  });

  testWidgets('Remove animations opens the sheet in a single pump', (
    tester,
  ) async {
    await pumpHost(tester, disableAnimations: true);
    showAppSheet<void>(
      context: launcher,
      builder: (_) => const SizedBox(height: 100, child: Text('body')),
    );
    await tester.pump();
    final route = ModalRoute.of(tester.element(find.text('body')))!;
    expect(route.animation!.status, AnimationStatus.completed);
    expect(blurSigma(tester), kSheetBlur);
  });
}
