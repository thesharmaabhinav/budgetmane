// Ported from GymMane's lib/theme/app_theme.dart, GPLv3. See CREDITS.md.
import 'package:flutter/material.dart';

import 'app_colors.dart';
import 'app_typography.dart';

/// The three BudgetMane themes, each carrying its [AppColors] extension.
abstract final class AppTheme {
  static ThemeData get light => _build(Brightness.light, AppColors.light);
  static ThemeData get dark => _build(Brightness.dark, AppColors.dark);
  static ThemeData get amoled => _build(Brightness.dark, AppColors.amoled);

  static ThemeData _build(Brightness brightness, AppColors colors) {
    final base = ThemeData(
      brightness: brightness,
      useMaterial3: true,
      fontFamily: AppTypography.family,
    );
    return base.copyWith(
      scaffoldBackgroundColor: colors.pageBg,
      canvasColor: colors.pageBg,
      colorScheme: base.colorScheme.copyWith(
        primary: colors.ember,
        onPrimary: colors.onEmber,
        secondary: colors.accent,
        onSecondary: colors.onEmber,
        surface: colors.surfaceRaised,
        onSurface: colors.inkPrimary,
        onSurfaceVariant: colors.inkSecondary,
        surfaceTint: Colors.transparent,
        surfaceContainerLowest: colors.pageBg,
        surfaceContainerLow: colors.surfaceBase,
        surfaceContainer: colors.surfaceRaised,
        surfaceContainerHigh: colors.surfaceRaised2,
        surfaceContainerHighest: colors.surfaceRaised2,
        outline: colors.border,
        outlineVariant: colors.border,
        error: colors.hpDebt,
        onError: colors.onEmber,
      ),
      textTheme: base.textTheme
          .copyWith(
            displaySmall: AppTypography.display,
            titleLarge: AppTypography.title,
            titleMedium: AppTypography.headline,
            bodyLarge: AppTypography.body,
            bodyMedium: AppTypography.body,
            bodySmall: AppTypography.meta,
            labelSmall: AppTypography.labelCaps,
          )
          .apply(
            fontFamily: AppTypography.family,
            bodyColor: colors.inkPrimary,
            displayColor: colors.inkPrimary,
          ),
      dividerColor: colors.border,
      extensions: [colors],
    );
  }
}
