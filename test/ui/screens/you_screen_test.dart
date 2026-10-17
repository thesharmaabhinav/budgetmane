import 'package:budgetmane/state/registries/ordered_registry.dart';
import 'package:budgetmane/ui/screens/you/you_screen.dart';
import 'package:budgetmane/ui/shell/shell_entries.dart';
import 'package:budgetmane/ui/theme/app_theme.dart';
import 'package:budgetmane/ui/theme/app_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> pump(WidgetTester tester, OrderedRegistry<YouSection> s) =>
      tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Material(child: YouScreen(sections: s)),
        ),
      );

  testWidgets('sections registered out of order render sorted', (tester) async {
    final sections = OrderedRegistry<YouSection>()
      ..register(
        'backup',
        20,
        YouSection(id: 'backup', builder: (_) => const Text('backup')),
      )
      ..register(
        'settings',
        10,
        YouSection(id: 'settings', builder: (_) => const Text('settings')),
      );
    await pump(tester, sections);

    final names = [
      for (final t in tester.widgetList<Text>(find.byType(Text))) t.data,
    ];
    expect(names, ['settings', 'backup']);
  });

  testWidgets(
    'padding: status bar on top, margins on the sides, navClearance plus '
    'the gesture inset below',
    (tester) async {
      tester.view.viewPadding = const FakeViewPadding(top: 90, bottom: 60);
      tester.view.padding = const FakeViewPadding(top: 90, bottom: 60);
      addTearDown(tester.view.reset);
      await pump(tester, OrderedRegistry());

      final list = tester.widget<ListView>(find.byType(ListView));
      final padding = list.padding! as EdgeInsets;
      expect(padding.top, 90 / tester.view.devicePixelRatio);
      expect(padding.left, AppSpacing.marginMobile);
      expect(padding.right, AppSpacing.marginMobile);
      expect(
        (list.padding! as EdgeInsets).bottom,
        AppSpacing.navClearance + 60 / tester.view.devicePixelRatio,
      );
    },
  );
}
