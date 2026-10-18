import 'package:flutter/material.dart';

import '../../theme/app_colors.dart';
import '../../theme/app_tokens.dart';
import '../../theme/app_typography.dart';

/// A secondary action: a `surfaceRaised2` pill, 48dp tall, with
/// `inkPrimary` text, or [foregroundColor] (for example `hpDebt` on a
/// destructive action).
class SecondaryButton extends StatelessWidget {
  const SecondaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.foregroundColor,
  });

  static const double height = AppSpacing.touchMin;

  final String label;
  final VoidCallback? onPressed;
  final Color? foregroundColor;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: colors.surfaceRaised2,
        foregroundColor: foregroundColor ?? colors.inkPrimary,
        disabledBackgroundColor: colors.mutedFill,
        disabledForegroundColor: colors.inkTertiary,
        minimumSize: const Size(AppSpacing.touchMin, height),
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s5),
        shape: const StadiumBorder(),
        elevation: 0,
        shadowColor: Colors.transparent,
        textStyle: AppTypography.headline,
        tapTargetSize: MaterialTapTargetSize.padded,
        animationDuration: AppMotion.press,
      ),
      child: Text(label),
    );
  }
}
