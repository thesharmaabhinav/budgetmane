import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/app_localizations.dart';
import '../../../state/sms/review_count_provider.dart';
import '../../shell/registrations.dart';
import '../../shell/shell_navigation.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_tokens.dart';
import '../../theme/app_typography.dart';

/// Home's `reviewPrompt` slot: a `surface-raised` card reading "3 messages
/// need a look." then "Review ›", which opens the Inbox tab. TalkBack reads
/// it as one button.
///
/// It renders nothing while nothing waits, while the count loads, or when
/// it fails to load.
class ReviewPrompt extends ConsumerWidget {
  const ReviewPrompt({super.key});

  /// Key of the card, for tests.
  static const Key cardKey = ValueKey('homeReviewPrompt');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reviewCount = ref.watch(reviewCountProvider);
    final count = reviewCount.value ?? 0;
    if (reviewCount.hasError || count <= 0) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final prompt = l10n.smsReviewPrompt(count);
    void open() => ShellNavigation.maybeOf(context)?.selectTab(TabId.inbox);

    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.s4),
      child: Semantics(
        key: cardKey,
        container: true,
        button: true,
        label: l10n.smsReviewPromptSemantics(prompt),
        excludeSemantics: true,
        onTap: open,
        child: Material(
          color: colors.surfaceRaised,
          borderRadius: BorderRadius.circular(AppRadius.xl),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: open,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: AppSpacing.touchMin),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.s5,
                  vertical: AppSpacing.s4,
                ),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: AppSpacing.s3,
                  runSpacing: AppSpacing.s1,
                  children: [
                    Text(
                      prompt,
                      style: AppTypography.body.copyWith(
                        color: colors.inkPrimary,
                      ),
                    ),
                    Text(
                      l10n.smsReviewPromptAction,
                      style: AppTypography.body.copyWith(
                        color: colors.inkPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
