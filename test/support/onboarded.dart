import 'package:budgetmane/data/db/app_database.dart';
import 'package:budgetmane/domain/settings/model/app_settings.dart';
import 'package:budgetmane/state/database_provider.dart';
import 'package:budgetmane/state/settings/settings_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

/// Stores `onboardingDone: true` in the database behind [container] and
/// loads the settings, so `BudgetManeApp` opens on Home.
///
/// Only the `onboardingDone` row is written, so a test can still tell
/// whether a later save wrote the other fields. Run it outside the widget
/// test's fake async zone (in `setUp`, or inside `tester.runAsync`).
Future<void> markOnboarded(ProviderContainer container) async {
  final db = container.read(databaseProvider);
  await db
      .into(db.settings)
      .insert(
        SettingsCompanion.insert(key: 'onboardingDone', valueJson: 'true'),
      );
  await container.read(settingsProvider.notifier).load();
  assert(container.read(settingsProvider).onboardingDone);
}

/// For a `ProviderScope` with no database: settings that start onboarded.
Override onboardedSettingsOverride() =>
    settingsProvider.overrideWith(_OnboardedSettings.new);

class _OnboardedSettings extends SettingsNotifier {
  @override
  AppSettings build() => AppSettings(onboardingDone: true);
}
