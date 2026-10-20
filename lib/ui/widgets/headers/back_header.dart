// The layout follows GymMane's lib/screens/settings_screen.dart, GPLv3.
// See CREDITS.md.
import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../theme/app_colors.dart';
import '../../theme/app_tokens.dart';
import '../../theme/app_typography.dart';

/// A back button and the screen title, for screens pushed onto a tab, with
/// an optional [trailing] action at the end.
class BackHeader extends StatelessWidget {
  const BackHeader({super.key, required this.title, this.trailing});

  final String title;

  /// An action after the title, such as a `TextButton`; it takes at most
  /// half the room left beside the back button.
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Row(
      children: [
        IconButton(
          onPressed: () => Navigator.of(context).maybePop(),
          tooltip: MaterialLocalizations.of(context).backButtonTooltip,
          icon: Icon(
            PhosphorIconsRegular.caretLeft,
            size: AppIconSize.medium.value,
            color: colors.inkPrimary,
          ),
        ),
        const SizedBox(width: AppSpacing.s1),
        Expanded(
          child: Semantics(
            header: true,
            child: Text(
              title,
              style: AppTypography.title.copyWith(color: colors.inkPrimary),
            ),
          ),
        ),
        if (trailing case final trailing?) ...[
          const SizedBox(width: AppSpacing.s2),
          // Shares the row with the title, so large text wraps, not
          // overflows.
          Flexible(child: trailing),
        ],
      ],
    );
  }
}
