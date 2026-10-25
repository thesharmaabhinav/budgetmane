import '../../../state/registries/onboarding_step_registry.dart';
import '../../shell/registrations.dart';
import '../../shell/shell_entries.dart';
import 'restore_onboarding_step.dart';

/// The restore onboarding step's id.
const String kRestoreOnboardingStepId = 'restore';

/// Adds onboarding's first step, which offers "Restore a backup" before
/// setup starts. A restore stores its own settings, so it has no `write`.
void registerRestoreOnboarding(AppRegistrations r) => r.onboarding.register(
  OnboardingStep(
    id: kRestoreOnboardingStepId,
    order: OnboardingOrder.restore,
    widget: (_) => const RestoreOnboardingStep(),
  ),
);
