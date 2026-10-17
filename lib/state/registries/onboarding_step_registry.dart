import 'ordered_registry.dart';

/// A step's persistence work, run by the onboarding command (Story 1.14).
///
/// It takes no arguments so the command can run every step's write inside
/// one zone-scoped `db.transaction`.
typedef OnboardingWrite = Future<void> Function();

/// One onboarding step: its screen content [widget] (a widget builder in
/// `ui/`) and an optional [write].
class OnboardingStep<W> {
  const OnboardingStep({
    required this.id,
    required this.order,
    required this.widget,
    this.write,
  });

  final String id;
  final int order;
  final W widget;
  final OnboardingWrite? write;
}

/// The onboarding steps later epics add (SMS in Epic 3, Restore in Epic 6)
/// without editing the onboarding screen or command.
class OnboardingStepRegistry<W> {
  final OrderedRegistry<OnboardingStep<W>> _steps = OrderedRegistry();

  /// Adds [step]. Throws an [ArgumentError] on a duplicate id or order.
  void register(OnboardingStep<W> step) =>
      _steps.register(step.id, step.order, step);

  /// Every step, lowest order first, writes included.
  List<OnboardingStep<W>> get steps => _steps.entries;
}
