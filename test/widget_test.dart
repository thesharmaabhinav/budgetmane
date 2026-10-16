import 'package:budgetmane/l10n/app_localizations.dart';
import 'package:budgetmane/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('title and placeholder come from AppLocalizations', (
    tester,
  ) async {
    await tester.pumpWidget(const BudgetManeApp());
    await tester.pumpAndSettle();

    final context = tester.element(find.byType(Scaffold));
    final l10n = AppLocalizations.of(context);

    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.onGenerateTitle!(context), l10n.appTitle);
    expect(find.byType(Title), findsOneWidget);
    expect(tester.widget<Title>(find.byType(Title)).title, l10n.appTitle);
    expect(find.text(l10n.appPlaceholder), findsOneWidget);
  });
}
