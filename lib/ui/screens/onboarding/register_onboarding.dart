import '../../../state/registries/onboarding_step_registry.dart';
import '../../shell/registrations.dart';
import '../../shell/shell_entries.dart';
import 'onboarding_steps.dart';

/// Stable ids of the core onboarding steps.
abstract final class OnboardingStepId {
  static const String periodStartDay = 'periodStartDay';
  static const String defaultCurrency = 'defaultCurrency';
  static const String theme = 'theme';
}

/// The core onboarding steps: period start day, default currency, theme.
/// Their values live in the onboarding draft, which the onboarding command
/// saves on Finish, so they need no `write`.
void registerOnboarding(AppRegistrations r) {
  r.onboarding.register(
    OnboardingStep(
      id: OnboardingStepId.periodStartDay,
      order: OnboardingOrder.periodStartDay,
      widget: (_) => const PeriodDayStep(),
    ),
  );
  r.onboarding.register(
    OnboardingStep(
      id: OnboardingStepId.defaultCurrency,
      order: OnboardingOrder.defaultCurrency,
      widget: (_) => const CurrencyStep(),
    ),
  );
  r.onboarding.register(
    OnboardingStep(
      id: OnboardingStepId.theme,
      order: OnboardingOrder.theme,
      widget: (_) => const ThemeStep(),
    ),
  );
}
