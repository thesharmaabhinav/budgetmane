import 'package:flutter/material.dart';

import '../../theme/app_colors.dart';
import '../../theme/app_tokens.dart';
import '../../theme/app_typography.dart';

/// The primary action: an ember pill, 52dp tall, with `onEmber` text.
class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
  });

  static const double height = 52;

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: colors.ember,
        foregroundColor: colors.onEmber,
        disabledBackgroundColor: colors.mutedFill,
        disabledForegroundColor: colors.inkTertiary,
        minimumSize: const Size(AppSpacing.touchMin, height),
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s6),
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
