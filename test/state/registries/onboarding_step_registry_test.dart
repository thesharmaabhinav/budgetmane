import 'package:budgetmane/state/registries/onboarding_step_registry.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('steps come back sorted by order with their writes', () async {
    final written = <String>[];
    final r = OnboardingStepRegistry<String>()
      ..register(
        OnboardingStep(
          id: 'sms',
          order: 20,
          widget: 'sms-widget',
          write: () async => written.add('sms'),
        ),
      )
      ..register(
        OnboardingStep(
          id: 'basics',
          order: 10,
          widget: 'basics-widget',
          write: () async => written.add('basics'),
        ),
      );

    final steps = r.steps;
    expect([for (final s in steps) s.id], ['basics', 'sms']);
    expect([for (final s in steps) s.widget], ['basics-widget', 'sms-widget']);

    for (final step in steps) {
      await step.write!();
    }
    expect(written, ['basics', 'sms']);
  });

  test('a step may have no write', () {
    final r = OnboardingStepRegistry<String>()
      ..register(const OnboardingStep(id: 'hello', order: 0, widget: 'w'));
    expect(r.steps.single.write, isNull);
  });

  test('a duplicate id or order throws ArgumentError', () {
    final r = OnboardingStepRegistry<String>()
      ..register(const OnboardingStep(id: 'a', order: 0, widget: 'w'));
    expect(
      () => r.register(const OnboardingStep(id: 'a', order: 1, widget: 'w')),
      throwsArgumentError,
    );
    expect(
      () => r.register(const OnboardingStep(id: 'b', order: 0, widget: 'w')),
      throwsArgumentError,
    );
  });
}
