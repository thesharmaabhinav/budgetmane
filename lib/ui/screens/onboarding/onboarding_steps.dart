import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../domain/settings/model/app_settings.dart';
import '../../../l10n/app_localizations.dart';
import '../../../state/onboarding/onboarding_draft_provider.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_tokens.dart';
import '../../theme/app_typography.dart';
import '../../widgets/rows/pref_row.dart';
import '../settings/currency_sheet.dart';
import '../settings/period_day_sheet.dart';
import '../settings/settings_sheet_parts.dart';
import '../settings/theme_sheet.dart';

/// A step's title (a TalkBack header) and one-line body above [control].
class OnboardingStepLayout extends StatelessWidget {
  const OnboardingStepLayout({
    super.key,
    required this.title,
    required this.body,
    required this.control,
  });

  final String title;
  final String body;
  final Widget control;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            title,
            style: AppTypography.title.copyWith(color: colors.inkPrimary),
          ),
        ),
        const SizedBox(height: AppSpacing.s2),
        Text(
          body,
          style: AppTypography.body.copyWith(color: colors.inkSecondary),
        ),
        const SizedBox(height: AppSpacing.s6),
        control,
      ],
    );
  }
}

/// Picks the period start day into the onboarding draft.
class PeriodDayStep extends ConsumerWidget {
  const PeriodDayStep({super.key});

  static const Key rowKey = ValueKey('onboardingPeriodDayRow');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final day = ref.watch(
      onboardingDraftProvider.select((s) => s.periodStartDay),
    );
    return OnboardingStepLayout(
      title: l10n.onboardingPeriodTitle,
      body: l10n.onboardingPeriodBody,
      control: PrefGroup(
        children: [
          PrefRow(
            key: rowKey,
            icon: PhosphorIconsRegular.calendarBlank,
            label: l10n.settingsPeriodStartDay,
            value: day.toString(),
            onTap: () async {
              final picked = await showPeriodDaySheet(context, current: day);
              if (picked == null || !context.mounted) return;
              ref
                  .read(onboardingDraftProvider.notifier)
                  .setPeriodStartDay(picked);
            },
          ),
        ],
      ),
    );
  }
}

/// Picks the default currency into the onboarding draft.
class CurrencyStep extends ConsumerWidget {
  const CurrencyStep({super.key});

  static const Key rowKey = ValueKey('onboardingCurrencyRow');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final code = ref.watch(
      onboardingDraftProvider.select((s) => s.defaultCurrency),
    );
    return OnboardingStepLayout(
      title: l10n.onboardingCurrencyTitle,
      body: l10n.onboardingCurrencyBody,
      control: PrefGroup(
        children: [
          PrefRow(
            key: rowKey,
            icon: PhosphorIconsRegular.coins,
            label: l10n.settingsDefaultCurrency,
            value: code,
            onTap: () async {
              final picked = await showCurrencySheet(context, current: code);
              if (picked == null || !context.mounted) return;
              ref
                  .read(onboardingDraftProvider.notifier)
                  .setDefaultCurrency(picked);
            },
          ),
        ],
      ),
    );
  }
}

/// Picks the theme into the onboarding draft; the app previews it at once.
class ThemeStep extends ConsumerWidget {
  const ThemeStep({super.key});

  /// The key of the row for [theme], for tests.
  static Key choiceKey(ThemeChoice theme) =>
      ValueKey('onboardingTheme${theme.name}');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final current = ref.watch(onboardingDraftProvider.select((s) => s.theme));
    return OnboardingStepLayout(
      title: l10n.onboardingThemeTitle,
      body: l10n.onboardingThemeBody,
      control: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.xl),
        child: ColoredBox(
          color: colors.surfaceRaised,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.s2),
            child: Column(
              children: [
                for (final theme in ThemeChoice.values)
                  SettingsOptionRow(
                    key: choiceKey(theme),
                    icon: themeChoiceIcon(theme),
                    label: themeChoiceLabel(l10n, theme),
                    selected: theme == current,
                    onTap: () => ref
                        .read(onboardingDraftProvider.notifier)
                        .setTheme(theme),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
