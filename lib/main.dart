import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'l10n/app_localizations.dart';
import 'ui/shell/app_shell.dart';
import 'ui/shell/registrations.dart';
import 'ui/shell/shell_entries.dart';
import 'ui/theme/app_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  runApp(
    ProviderScope(child: BudgetManeApp(registrations: buildRegistrations())),
  );
}

/// Root widget. The theme follows the system until Settings (Story 1.8).
class BudgetManeApp extends StatelessWidget {
  const BudgetManeApp({super.key, required this.registrations});

  /// Built once in [main]; the shell reads them when it starts.
  final AppRegistrations registrations;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: ThemeMode.system,
      home: AppShell(registrations: registrations),
    );
  }
}
