import 'package:budgetmane/l10n/app_localizations.dart';
import 'package:budgetmane/ui/shell/app_shell.dart';
import 'package:budgetmane/ui/shell/registrations.dart';
import 'package:budgetmane/ui/shell/shell_entries.dart';
import 'package:budgetmane/ui/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Pumps [AppShell] the way `BudgetManeApp` does, with the default
/// registrations unless [registrations] is given.
Future<void> pumpShell(
  WidgetTester tester, {
  AppRegistrations? registrations,
  ThemeData? theme,
  bool disableAnimations = false,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: theme ?? AppTheme.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(disableAnimations: disableAnimations),
          child: child!,
        ),
        home: AppShell(registrations: registrations ?? buildRegistrations()),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// The English strings, for finders.
Future<AppLocalizations> english() =>
    AppLocalizations.delegate.load(const Locale('en'));
