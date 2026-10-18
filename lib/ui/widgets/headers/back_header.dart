// The layout follows GymMane's lib/screens/settings_screen.dart, GPLv3.
// See CREDITS.md.
import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../theme/app_colors.dart';
import '../../theme/app_tokens.dart';
import '../../theme/app_typography.dart';

/// A back button and the screen title, for screens pushed onto a tab.
class BackHeader extends StatelessWidget {
  const BackHeader({super.key, required this.title});

  final String title;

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
      ],
    );
  }
}
