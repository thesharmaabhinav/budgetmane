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
  /// Starts from the current (loaded) settings, with `readSms` off: only
  /// "Turn on SMS capture" sets it during onboarding.
  @override
  AppSettings build() => ref.read(settingsProvider).copyWith(readSms: false);

  /// Throws `InvalidPeriodStartDayError` outside 1–31.
  void setPeriodStartDay(int day) =>
      state = state.copyWith(periodStartDay: day);

  /// Throws `InvalidCurrencyError` for a code not in the ISO-4217 table.
  void setDefaultCurrency(String code) =>
      state = state.copyWith(defaultCurrency: code);

  void setTheme(ThemeChoice theme) => state = state.copyWith(theme: theme);

  /// Set when "Turn on SMS capture" is tapped; from then until the command
  /// commits, the sender mirror pushes the registry keys (AD-9 Mirror). It
  /// lives only in memory, so an abandoned onboarding pushes nothing.
  void setReadSms(bool value) => state = state.copyWith(readSms: value);

  void setAutoAdd(bool value) => state = state.copyWith(autoAdd: value);
}
