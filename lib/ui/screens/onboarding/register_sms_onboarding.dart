import '../../../state/registries/onboarding_step_registry.dart';
import '../../shell/registrations.dart';
import '../../shell/shell_entries.dart';
import 'sms_step.dart';

/// The SMS onboarding step's id.
const String kSmsOnboardingStepId = 'sms';

/// Adds the SMS step between default currency and theme. `buildRegistrations`
/// calls it only on notify flavors. Its values (`readSms`, `autoAdd`) live in
/// the onboarding draft, so it has no `write`.
void registerSmsOnboarding(AppRegistrations r) => r.onboarding.register(
  OnboardingStep(
    id: kSmsOnboardingStepId,
    order: OnboardingOrder.sms,
    widget: (_) => const SmsStep(),
  ),
);
