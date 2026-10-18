import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../l10n/app_localizations.dart';
import '../../../state/commands/onboarding_command.dart';
import '../../../state/registries/onboarding_step_registry.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_tokens.dart';
import '../../theme/app_typography.dart';
import '../../widgets/buttons/primary_button.dart';
import '../../widgets/buttons/secondary_button.dart';

/// First-run onboarding: pages through [steps] in order, with Back and
/// Next, and Finish on the last step, which runs the onboarding command.
///
/// It knows nothing about specific steps: each step's widget edits the
/// onboarding draft, and its optional write runs inside the command.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key, required this.steps});

  /// Every registered step, lowest order first.
  final List<OnboardingStep<WidgetBuilder>> steps;

  /// Keys, for tests.
  static const Key progressKey = ValueKey('onboardingProgress');
  static const Key nextKey = ValueKey('onboardingNext');
  static const Key backKey = ValueKey('onboardingBack');
  static const Key finishKey = ValueKey('onboardingFinish');
  static const Key errorKey = ValueKey('onboardingError');

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  int _index = 0;
  bool _saving = false;
  bool _failed = false;

  bool get _isLast => _index == widget.steps.length - 1;

  void _next() => setState(() => _index++);

  void _back() {
    if (_saving || _index == 0) return;
    setState(() {
      _index--;
      _failed = false;
    });
  }

  Future<void> _finish() async {
    setState(() {
      _saving = true;
      _failed = false;
    });
    try {
      await ref.read(onboardingCommandProvider).complete([
        for (final step in widget.steps) ?step.write,
      ]);
    } on Exception {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final step = widget.steps[_index];
    final isLast = _isLast;

    return PopScope(
      canPop: _index == 0 && !_saving,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        backgroundColor: colors.pageBg,
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.marginMobile,
                  AppSpacing.s6,
                  AppSpacing.marginMobile,
                  AppSpacing.s4,
                ),
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    l10n.onboardingProgress(_index + 1, widget.steps.length),
                    key: OnboardingScreen.progressKey,
                    style: AppTypography.meta.copyWith(
                      color: colors.inkSecondary,
                    ),
                  ),
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  key: ValueKey(step.id),
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.marginMobile,
                  ),
                  child: Builder(builder: step.widget),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.marginMobile,
                  AppSpacing.s4,
                  AppSpacing.marginMobile,
                  AppSpacing.s4,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_failed) ...[
                      Semantics(
                        liveRegion: true,
                        child: Row(
                          key: OnboardingScreen.errorKey,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              PhosphorIconsRegular.warningCircle,
                              size: AppIconSize.small.value,
                              color: colors.hpDebt,
                            ),
                            const SizedBox(width: AppSpacing.s2),
                            Expanded(
                              child: Text(
                                l10n.onboardingFinishFailed,
                                style: AppTypography.body.copyWith(
                                  color: colors.inkPrimary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.s3),
                    ],
                    Row(
                      children: [
                        if (_index > 0) ...[
                          Expanded(
                            child: SecondaryButton(
                              key: OnboardingScreen.backKey,
                              label: l10n.onboardingBack,
                              onPressed: _saving ? null : _back,
                            ),
                          ),
                          const SizedBox(width: AppSpacing.s3),
                        ],
                        Expanded(
                          child: PrimaryButton(
                            key: isLast
                                ? OnboardingScreen.finishKey
                                : OnboardingScreen.nextKey,
                            label: isLast
                                ? l10n.onboardingFinish
                                : l10n.onboardingNext,
                            onPressed: _saving
                                ? null
                                : (isLast ? _finish : _next),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
