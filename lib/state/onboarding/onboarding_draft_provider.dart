import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/settings/model/app_settings.dart';
import '../settings/settings_provider.dart';

/// The settings picked during first-run onboarding, held in memory until the
/// onboarding command saves them on Finish.
final onboardingDraftProvider =
    NotifierProvider<OnboardingDraftNotifier, AppSettings>(
      OnboardingDraftNotifier.new,
    );

/// Edits the onboarding draft. Nothing here writes to the database.
class OnboardingDraftNotifier extends Notifier<AppSettings> {
  /// Starts from the current (loaded) settings.
  @override
  AppSettings build() => ref.read(settingsProvider);

  /// Throws `InvalidPeriodStartDayError` outside 1–31.
  void setPeriodStartDay(int day) =>
      state = state.copyWith(periodStartDay: day);

  /// Throws `InvalidCurrencyError` for a code not in the ISO-4217 table.
  void setDefaultCurrency(String code) =>
      state = state.copyWith(defaultCurrency: code);

  void setTheme(ThemeChoice theme) => state = state.copyWith(theme: theme);
}
