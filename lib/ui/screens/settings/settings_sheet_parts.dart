// The choice-sheet layout follows GymMane's lib/screens/settings_screen.dart
// (_choiceSheet), GPLv3. See CREDITS.md.
import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../theme/app_colors.dart';
import '../../theme/app_tokens.dart';
import '../../theme/app_typography.dart';

/// Bottom padding for a sheet's content: the gesture inset plus a margin.
EdgeInsets settingsSheetPadding(BuildContext context) => EdgeInsets.fromLTRB(
  AppSpacing.marginMobile,
  AppSpacing.s6,
  AppSpacing.marginMobile,
  AppSpacing.s4 + MediaQuery.viewPaddingOf(context).bottom,
);

/// A sheet's title, in `title`.
class SettingsSheetTitle extends StatelessWidget {
  const SettingsSheetTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(
      text,
      style: AppTypography.title.copyWith(color: context.colors.inkPrimary),
    ),
  );
}

/// One choice in a picker sheet: optional icon, label, optional detail and a
/// check on the [selected] one. At least 48dp tall.
class SettingsOptionRow extends StatelessWidget {
  const SettingsOptionRow({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
    this.detail,
  });

  final IconData? icon;
  final String label;

  /// Secondary text after the label, such as a currency name.
  final String? detail;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final icon = this.icon;
    final detail = this.detail;
    return Semantics(
      button: true,
      selected: selected,
      label: detail == null ? label : '$label, $detail',
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadius.md),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: AppSpacing.touchMin),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.s3,
                vertical: AppSpacing.s2,
              ),
              child: Row(
                children: [
                  if (icon != null) ...[
                    Icon(
                      icon,
                      size: AppIconSize.medium.value,
                      color: selected ? colors.ember : colors.inkSecondary,
                    ),
                    const SizedBox(width: AppSpacing.s3),
                  ],
                  Expanded(
                    child: Text.rich(
                      TextSpan(
                        text: label,
                        style: AppTypography.headline.copyWith(
                          color: colors.inkPrimary,
                        ),
                        children: [
                          if (detail != null)
                            TextSpan(
                              text: '  $detail',
                              style: AppTypography.body.copyWith(
                                color: colors.inkSecondary,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  if (selected) ...[
                    const SizedBox(width: AppSpacing.s2),
                    Icon(
                      PhosphorIconsFill.checkCircle,
                      size: AppIconSize.medium.value,
                      color: colors.ember,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
