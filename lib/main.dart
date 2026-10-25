import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

import 'data/backup/backup_service.dart';
import 'data/db/app_database.dart';
import 'data/errors/data_error.dart';
import 'domain/settings/model/app_settings.dart';
import 'l10n/app_localizations.dart';
import 'state/award_evaluator.dart';
import 'state/backup/restore_interrupted_provider.dart';
import 'state/categories/categories_provider.dart';
import 'state/database_provider.dart';
import 'state/onboarding/onboarding_draft_provider.dart';
import 'state/settings/settings_provider.dart';
import 'state/sms/sender_repository_provider.dart';
import 'state/sms/sms_capture_available_provider.dart';
import 'state/sms/sms_import_notifier.dart';
import 'state/sms/sms_sender_mirror_provider.dart';
import 'ui/animation/damage_queue.dart';
import 'ui/overlays/celebration_host.dart';
import 'ui/screens/backup/restore_interrupted_notice.dart';
import 'ui/screens/onboarding/onboarding_screen.dart';
import 'ui/screens/sms/sms_import_feedback.dart';
import 'ui/shell/app_shell.dart';
import 'ui/shell/registrations.dart';
import 'ui/shell/shell_entries.dart';
import 'ui/theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);

  // AD-11 startup recovery, before the database opens.
  var restoreInterrupted = false;
  try {
    restoreInterrupted = await BackupService.recoverOnLaunch(
      await AppDatabase.databaseFile(),
    );
  } on Object catch (error) {
    if (kDebugMode) debugPrint('Restore recovery failed: $error');
  }

  final (:container, :smsCapture) = await bootstrap(
    AppDatabase.open(),
    restoreInterrupted: restoreInterrupted,
  );

  runApp(
    UncontrolledProviderScope(
      container: container,
      child: BudgetManeApp(
        registrations: buildRegistrations(smsCapture: smsCapture),
      ),
    ),
  );
}

/// Builds the app's [ProviderContainer] over [db], seeds the categories when
/// the table is empty, adds the bank registry's missing sender rules, and
/// loads the stored settings before the first frame, so the stored theme
/// shows without a flash. A [DataError] while seeding, applying the registry
/// or loading is logged in debug builds only and leaves the defaults in place.
/// It then starts the sender mirror and `SmsImportNotifier`, which asks
/// Kotlin to recover the SMS listener and drains captured SMS after the first
/// mirror push, and keeps the award evaluator listened for the app's
/// lifetime, so awards unlock from every loaded game snapshot without any
/// caller touching it.
///
/// It also resolves the flavor flag (`flavorHasNotifyProvider`; a channel
/// error counts as `false`) and returns it as `smsCapture`, which gates the
/// SMS onboarding step.
///
/// The database sits in a [DatabaseSlot] (see [databaseSlotOverrides]), so
/// a backup restore can close [db] and swap in an instance from [reopen]
/// (which defaults to [AppDatabase.open]).
///
/// [restoreInterrupted] is `BackupService.recoverOnLaunch`'s result: when
/// true, the first screen tells the user the last restore didn't finish.
///
/// [overrides] are added after the database override; the app passes none.
/// The store-screenshot run (`integration_test/store_screenshots_test.dart`)
/// passes a fixed `clockProvider`.
Future<({ProviderContainer container, bool smsCapture})> bootstrap(
  AppDatabase db, {
  List<Override> overrides = const [],
  AppDatabase Function() reopen = AppDatabase.open,
  bool restoreInterrupted = false,
}) async {
  final container = ProviderContainer(
    overrides: [
      ...databaseSlotOverrides(DatabaseSlot(db, open: reopen)),
      ...overrides,
    ],
  );
  if (restoreInterrupted) {
    container.read(restoreInterruptedProvider.notifier).markInterrupted();
  }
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
  // Kept listened for the app's lifetime (a plain read would leave them
  // inactive, which pauses their subscriptions): the sender mirror first, so
  // it pushes as soon as its sources load, then the importer, which recovers
  // the listener at start and on resume and drains after the first push.
  // The award evaluator listens to the game snapshot from here on.
  container
    ..listen(smsSenderMirrorProvider, (_, _) {})
    ..listen(smsImportNotifierProvider, (_, _) {})
    ..listen(awardEvaluatorProvider, (_, _) {});
  var smsCapture = false;
  try {
    smsCapture = await container.read(flavorHasNotifyProvider.future);
  } on Object catch (error) {
    if (kDebugMode) debugPrint('SMS capture flavor flag failed: $error');
  }
  return (container: container, smsCapture: smsCapture);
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
      home: RestoreInterruptedNotice(
        child: onboarded
            ? SmsImportFeedback(
                child: DamageScope(
                  child: CelebrationHost(
                    child: AppShell(registrations: registrations),
                  ),
                ),
              )
            : OnboardingScreen(steps: registrations.onboarding.steps),
      ),
    );
  }
}
