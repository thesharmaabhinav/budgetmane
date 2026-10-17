import 'package:budgetmane/ui/theme/app_colors.dart';
import 'package:budgetmane/ui/theme/app_theme.dart';
import 'package:budgetmane/ui/widgets/buttons/add_fab.dart';
import 'package:budgetmane/ui/widgets/buttons/primary_button.dart';
import 'package:budgetmane/ui/widgets/buttons/secondary_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

void main() {
  final themes = {
    'light': (AppTheme.light, AppColors.light),
    'dark': (AppTheme.dark, AppColors.dark),
    'amoled': (AppTheme.amoled, AppColors.amoled),
  };

  Future<void> pump(WidgetTester tester, ThemeData theme, Widget child) =>
      tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(body: Center(child: child)),
        ),
      );

  Material materialOf(WidgetTester tester, Type button) => tester
      .widgetList<Material>(
        find.descendant(
          of: find.byType(button),
          matching: find.byType(Material),
        ),
      )
      .first;

  for (final MapEntry(key: name, value: (theme, colors)) in themes.entries) {
    group(name, () {
      testWidgets('primary button: ember pill, 52 tall, onEmber text', (
        tester,
      ) async {
        var taps = 0;
        await pump(
          tester,
          theme,
          PrimaryButton(label: 'Save', onPressed: () => taps++),
        );
        final material = materialOf(tester, PrimaryButton);
        expect(material.color, colors.ember);
        expect(material.shape, isA<StadiumBorder>());
        expect(material.elevation, 0);
        final text = tester.widget<Text>(find.text('Save'));
        final style = DefaultTextStyle.of(tester.element(find.text('Save')))
            .style
            .merge(text.style);
        expect(style.color, colors.onEmber);
        expect(
          tester
              .getSize(
                find.descendant(
                  of: find.byType(PrimaryButton),
                  matching: find.byType(Material),
                ),
              )
              .height,
          PrimaryButton.height,
        );
        final hit = tester.getSize(find.byType(PrimaryButton));
        expect(hit.width, greaterThanOrEqualTo(48));
        expect(hit.height, greaterThanOrEqualTo(48));
        await tester.tap(find.byType(PrimaryButton));
        expect(taps, 1);
      });

      testWidgets('secondary button: surfaceRaised2 pill, 48 tall', (
        tester,
      ) async {
        var taps = 0;
        await pump(
          tester,
          theme,
          SecondaryButton(label: 'Edit', onPressed: () => taps++),
        );
        final material = materialOf(tester, SecondaryButton);
        expect(material.color, colors.surfaceRaised2);
        expect(material.shape, isA<StadiumBorder>());
        expect(material.elevation, 0);
        final style = DefaultTextStyle.of(tester.element(find.text('Edit')))
            .style;
        expect(style.color, colors.inkPrimary);
        final size = tester.getSize(find.byType(SecondaryButton));
        expect(size.height, 48);
        expect(size.width, greaterThanOrEqualTo(48));
        await tester.tap(find.byType(SecondaryButton));
        expect(taps, 1);
      });

      testWidgets('disabled buttons use mutedFill and inkTertiary', (
        tester,
      ) async {
        for (final (type, button) in [
          (PrimaryButton, const PrimaryButton(label: 'Off', onPressed: null)),
          (
            SecondaryButton,
            const SecondaryButton(label: 'Off', onPressed: null),
          ),
        ]) {
          await pump(tester, theme, button);
          expect(materialOf(tester, type).color, colors.mutedFill);
          final style = DefaultTextStyle.of(tester.element(find.text('Off')))
              .style;
          expect(style.color, colors.inkTertiary, reason: '$type');
        }
      });

      testWidgets('FAB: 56dp ember circle, Phosphor plus, emberShadow', (
        tester,
      ) async {
        var taps = 0;
        await pump(
          tester,
          theme,
          AddFab(semanticLabel: 'Add', onPressed: () => taps++),
        );
        expect(tester.getSize(find.byType(AddFab)), const Size.square(56));
        final material = tester.widget<Material>(
          find.descendant(
            of: find.byType(AddFab),
            matching: find.byType(Material),
          ),
        );
        expect(material.color, colors.ember);
        expect(material.shape, isA<CircleBorder>());
        expect(material.elevation, 0);

        final container = tester.widget<Container>(
          find.descendant(
            of: find.byType(AddFab),
            matching: find.byType(Container),
          ),
        );
        final shadows = (container.decoration! as BoxDecoration).boxShadow!;
        expect(shadows, hasLength(1));
        expect(shadows.single.color, colors.emberShadow);

        final icon = tester.widget<Icon>(find.byType(Icon));
        expect(icon.icon, PhosphorIconsRegular.plus);
        expect(icon.color, colors.onEmber);
        expect(icon.size, 24);

        expect(find.bySemanticsLabel('Add'), findsOneWidget);
        final handle = tester.ensureSemantics();
        expect(
          tester.getSemantics(find.byType(AddFab)),
          matchesSemantics(
            label: 'Add',
            isButton: true,
            hasTapAction: true,
            hasEnabledState: true,
            isEnabled: true,
          ),
        );
        handle.dispose();
        await tester.tap(find.byType(AddFab));
        expect(taps, 1);
      });
    });
  }

  testWidgets('every button meets the Android tap-target guideline', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              PrimaryButton(label: 'Save', onPressed: () {}),
              const SizedBox(height: 8),
              SecondaryButton(label: 'Edit', onPressed: () {}),
              const SizedBox(height: 8),
              AddFab(semanticLabel: 'Add', onPressed: () {}),
            ],
          ),
        ),
      ),
    );
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    handle.dispose();
  });
}
