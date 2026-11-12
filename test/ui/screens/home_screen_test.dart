import 'package:budgetmane/l10n/app_localizations.dart';
import 'package:budgetmane/state/registries/ordered_registry.dart';
import 'package:budgetmane/ui/screens/home/home_screen.dart';
import 'package:budgetmane/ui/shell/shell_entries.dart';
import 'package:budgetmane/ui/theme/app_theme.dart';
import 'package:budgetmane/ui/theme/app_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> pump(
    WidgetTester tester,
    SlotRegistry<HomeSlot, WidgetBuilder> slots,
  ) => tester.pumpWidget(
    // Home's pull-to-refresh and import progress read the SMS importer.
    ProviderScope(
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: AppTheme.light,
        home: Material(child: HomeScreen(slots: slots)),
      ),
    ),
  );

  testWidgets(
    'slots render in HomeSlot order whatever the registration order',
    (tester) async {
      final slots = SlotRegistry<HomeSlot, WidgetBuilder>();
      for (final slot in HomeSlot.values.reversed) {
        if (slot == HomeSlot.reviewPrompt) continue;
        slots.register(
          slot,
          (_) => SizedBox(height: 10, child: Text(slot.name)),
        );
      }
      await pump(tester, slots);

      final list = tester.widget<ListView>(find.byType(ListView));
      final children =
          (list.childrenDelegate as SliverChildListDelegate).children;
      expect(children, hasLength(5));
      final names = [
        for (final t in tester.widgetList<Text>(find.byType(Text))) t.data,
      ];
      expect(names, [
        'xpHeader',
        'healthCard',
        'backupReminder',
        'totals',
        'recent',
      ]);
    },
  );

  testWidgets('with no slots Home adds no widgets', (tester) async {
    await pump(tester, SlotRegistry());
    final list = tester.widget<ListView>(find.byType(ListView));
    expect(
      (list.childrenDelegate as SliverChildListDelegate).children,
      isEmpty,
    );
  });

  testWidgets(
    'padding: status bar on top, margins on the sides, fabClearance plus '
    'the gesture inset below',
    (tester) async {
      tester.view.viewPadding = const FakeViewPadding(top: 90, bottom: 72);
      tester.view.padding = const FakeViewPadding(top: 90, bottom: 72);
      addTearDown(tester.view.reset);
      await pump(tester, SlotRegistry());

      final list = tester.widget<ListView>(find.byType(ListView));
      final padding = list.padding! as EdgeInsets;
      expect(padding.top, 90 / tester.view.devicePixelRatio);
      expect(padding.left, AppSpacing.marginMobile);
      expect(padding.right, AppSpacing.marginMobile);
      final inset = 72 / tester.view.devicePixelRatio;
      expect(
        (list.padding! as EdgeInsets).bottom,
        AppSpacing.fabClearance + inset,
      );
    },
  );

  testWidgets(
    'the add FAB sits bottom-right, 24 from the edge and navClearance plus '
    'the gesture inset from the bottom',
    (tester) async {
      tester.view.viewPadding = const FakeViewPadding(bottom: 72);
      addTearDown(tester.view.reset);
      await pump(tester, SlotRegistry());

      final size = tester.getSize(find.byType(HomeScreen));
      final fab = tester.getRect(find.byKey(HomeScreen.fabKey));
      final inset = 72 / tester.view.devicePixelRatio;
      expect(fab.right, size.width - AppSpacing.s6);
      expect(fab.bottom, size.height - AppSpacing.navClearance - inset);
    },
  );
}
