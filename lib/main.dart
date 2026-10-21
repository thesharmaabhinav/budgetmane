import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'data/db/app_database.dart';
import 'data/errors/data_error.dart';
import 'domain/settings/model/app_settings.dart';
import 'l10n/app_localizations.dart';
import 'state/categories/categories_provider.dart';
import 'state/database_provider.dart';
import 'state/onboarding/onboarding_draft_provider.dart';
import 'state/settings/settings_provider.dart';
import 'state/sms/sender_repository_provider.dart';
import 'state/sms/sms_import_notifier.dart';
import 'ui/animation/damage_queue.dart';
import 'ui/screens/onboarding/onboarding_screen.dart';
import 'ui/shell/app_shell.dart';
import 'ui/shell/registrations.dart';
import 'ui/shell/shell_entries.dart';
import 'ui/theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);

  final container = await bootstrap(AppDatabase.open());

  runApp(
    UncontrolledProviderScope(
      container: container,
      child: BudgetManeApp(registrations: buildRegistrations()),
    ),
  );
}

/// Builds the app's [ProviderContainer] over [db], seeds the categories when
/// the table is empty, adds the bank registry's missing sender rules, and
/// loads the stored settings before the first frame, so the stored theme
/// shows without a flash. A [DataError] while seeding, applying the registry
/// or loading is logged in debug builds only and leaves the defaults in place.
/// It then creates `SmsImportNotifier`, which asks Kotlin to recover the SMS
/// listener.
Future<ProviderContainer> bootstrap(AppDatabase db) async {
  final container = ProviderContainer(
    overrides: [databaseProvider.overrideWithValue(db)],
  );
  try {
    await container.read(categoryRepositoryProvider).seedIfEmpty();
  } on DataError catch (error) {
    if (kDebugMode) debugPrint('Categories failed to seed: $error');
  }
  try {
    await container.read(senderRepositoryProvider).applyRegistry();
  } on DataError catch (error) {
    if (kDebugMode) debugPrint('Sender rules failed to apply: $error');
  }
  try {
    await container.read(settingsProvider.notifier).load();
  } on DataError catch (error) {
    if (kDebugMode) debugPrint('Settings failed to load: $error');
  }
  // Created once here, so listener recovery runs at start (and on resume).
  container.read(smsImportNotifierProvider);
  return container;
}

/// Root widget. Until [AppSettings.onboardingDone] it shows the onboarding
/// steps, with the theme previewing the onboarding draft; after it, Home,
/// with the theme following the stored [AppSettings.theme].
class BudgetManeApp extends ConsumerWidget {
  const BudgetManeApp({super.key, required this.registrations});

  /// Built once in [main]; the shell reads them when it starts.
  final AppRegistrations registrations;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final onboarded = ref.watch(
      settingsProvider.select((s) => s.onboardingDone),
    );
    final theme = onboarded
        ? ref.watch(settingsProvider.select((s) => s.theme))
        : ref.watch(onboardingDraftProvider.select((s) => s.theme));
    return MaterialApp(
      onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      theme: AppTheme.light,
      darkTheme: theme == ThemeChoice.amoled ? AppTheme.amoled : AppTheme.dark,
      themeMode: switch (theme) {
        ThemeChoice.system => ThemeMode.system,
        ThemeChoice.light => ThemeMode.light,
        ThemeChoice.dark || ThemeChoice.amoled => ThemeMode.dark,
      },
      home: onboarded
          ? DamageScope(child: AppShell(registrations: registrations))
          : OnboardingScreen(steps: registrations.onboarding.steps),
    );
  }
}
