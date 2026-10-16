import 'package:flutter/material.dart';

import 'l10n/app_localizations.dart';

void main() {
  runApp(const BudgetManeApp());
}

/// Root widget. Theme tokens arrive in Story 1.5 and the shell in Story 1.6.
class BudgetManeApp extends StatelessWidget {
  const BudgetManeApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      theme: ThemeData(fontFamily: 'Nunito'),
      home: const _PlaceholderHome(),
    );
  }
}

class _PlaceholderHome extends StatelessWidget {
  const _PlaceholderHome();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(child: Text(AppLocalizations.of(context).appPlaceholder)),
    );
  }
}
