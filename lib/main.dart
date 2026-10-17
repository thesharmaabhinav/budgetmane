import 'package:flutter/material.dart';

import 'l10n/app_localizations.dart';
import 'ui/theme/app_theme.dart';

void main() {
  runApp(const BudgetManeApp());
}

/// Root widget. The theme follows the system until Settings (Story 1.8);
/// the shell arrives in Story 1.6.
class BudgetManeApp extends StatelessWidget {
  const BudgetManeApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: ThemeMode.system,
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
