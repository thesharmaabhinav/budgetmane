import 'package:budgetmane/l10n/app_localizations.dart';
import 'package:budgetmane/main.dart';
import 'package:budgetmane/ui/shell/registrations.dart';
import 'package:budgetmane/ui/screens/home/home_screen.dart';
import 'package:budgetmane/ui/shell/app_shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/onboarded.dart';

void main() {
  testWidgets('title comes from AppLocalizations and the shell shows Home', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [onboardedSettingsOverride()],
        child: BudgetManeApp(registrations: buildRegistrations()),
      ),
    );
    await tester.pumpAndSettle();

    final context = tester.element(find.byType(AppShell));
    final l10n = AppLocalizations.of(context);

    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.onGenerateTitle!(context), l10n.appTitle);
    expect(find.byType(Title), findsOneWidget);
    expect(tester.widget<Title>(find.byType(Title)).title, l10n.appTitle);
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.text(l10n.appTabHome), findsOneWidget);
  });
}
