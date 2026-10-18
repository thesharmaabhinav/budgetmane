import 'package:budgetmane/main.dart';
import 'package:budgetmane/ui/shell/registrations.dart';
import 'package:budgetmane/ui/shell/app_shell.dart';
import 'package:budgetmane/ui/theme/app_colors.dart';
import 'package:budgetmane/ui/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/onboarded.dart';

void main() {
  final themes = {
    'light': (AppTheme.light, AppColors.light, Brightness.light),
    'dark': (AppTheme.dark, AppColors.dark, Brightness.dark),
    'amoled': (AppTheme.amoled, AppColors.amoled, Brightness.dark),
  };

  for (final MapEntry(key: name, value: (theme, colors, brightness))
      in themes.entries) {
    test('$name theme is built on its tokens', () {
      expect(theme.brightness, brightness, reason: name);
      expect(theme.extension<AppColors>(), same(colors));
      expect(theme.scaffoldBackgroundColor, colors.pageBg);
      expect(theme.colorScheme.primary, colors.ember);
      expect(theme.colorScheme.onPrimary, colors.onEmber);
      expect(theme.colorScheme.surface, colors.surfaceRaised);
      expect(theme.colorScheme.onSurface, colors.inkPrimary);
      expect(theme.colorScheme.secondary, colors.accent);
      expect(theme.colorScheme.onSecondary, colors.onEmber);
      expect(theme.colorScheme.onSurfaceVariant, colors.inkSecondary);
      expect(theme.colorScheme.surfaceTint, Colors.transparent);
      expect(theme.colorScheme.surfaceContainerLowest, colors.pageBg);
      expect(theme.colorScheme.surfaceContainerLow, colors.surfaceBase);
      expect(theme.colorScheme.surfaceContainer, colors.surfaceRaised);
      expect(theme.colorScheme.surfaceContainerHigh, colors.surfaceRaised2);
      expect(theme.colorScheme.surfaceContainerHighest, colors.surfaceRaised2);
      expect(theme.colorScheme.outline, colors.border);
      expect(theme.colorScheme.outlineVariant, colors.border);
      expect(theme.colorScheme.error, colors.hpDebt);
      expect(theme.colorScheme.onError, colors.onEmber);
      expect(theme.canvasColor, colors.pageBg);
      expect(theme.dividerColor, colors.border);
      expect(theme.splashColor, isNot(Colors.transparent));
      expect(theme.textTheme.bodyMedium!.fontSize, 16);
      expect(theme.textTheme.bodyMedium!.height, 1.45);
      expect(theme.textTheme.titleLarge!.fontSize, 22);
      expect(theme.textTheme.bodyMedium!.fontFamily, 'Nunito');
      expect(theme.textTheme.bodyMedium!.color, colors.inkPrimary);
      expect(theme.textTheme.displayLarge!.fontFamily, 'Nunito');
    });
  }

  testWidgets('the app wires light and dark with ThemeMode.system', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [onboardedSettingsOverride()],
        child: BudgetManeApp(registrations: buildRegistrations()),
      ),
    );
    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.themeMode, ThemeMode.system);
    expect(app.theme!.extension<AppColors>(), same(AppColors.light));
    expect(app.darkTheme!.extension<AppColors>(), same(AppColors.dark));
  });

  testWidgets('a dark platform brightness selects the dark tokens', (
    tester,
  ) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [onboardedSettingsOverride()],
        child: BudgetManeApp(registrations: buildRegistrations()),
      ),
    );
    await tester.pumpAndSettle();
    final context = tester.element(find.byType(AppShell));
    expect(context.colors, same(AppColors.dark));
  });
}
