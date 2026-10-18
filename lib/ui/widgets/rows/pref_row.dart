// The group and row layout follows GymMane's lib/screens/settings_screen.dart
// (_group, _prefRow), GPLv3. See CREDITS.md.
import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../theme/app_colors.dart';
import '../../theme/app_tokens.dart';
import '../../theme/app_typography.dart';

/// A tappable preference or link row: icon, label, optional value and a
/// trailing caret. At least [minHeight] tall; it grows with the text scale.
///
/// TalkBack reads it as one button, "label, value".
class PrefRow extends StatelessWidget {
  const PrefRow({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.value,
  });

  static const double minHeight = 52;

  /// A Phosphor Regular glyph.
  final IconData icon;
  final String label;

  /// The current value, shown right-aligned in `ink-secondary`.
  final String? value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final value = this.value;
    return Semantics(
      button: true,
      label: value == null ? label : '$label, $value',
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: minHeight),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.s4,
                vertical: AppSpacing.s2,
              ),
              child: Row(
                children: [
                  Icon(
                    icon,
                    size: AppIconSize.small.value,
                    color: colors.inkSecondary,
                  ),
                  const SizedBox(width: AppSpacing.s3),
                  Expanded(
                    flex: 3,
                    child: Text(
                      label,
                      style: AppTypography.body.copyWith(
                        color: colors.inkPrimary,
                      ),
                    ),
                  ),
                  if (value != null) ...[
                    const SizedBox(width: AppSpacing.s3),
                    Flexible(
                      flex: 2,
                      child: Text(
                        value,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.end,
                        style: AppTypography.meta.copyWith(
                          color: colors.inkSecondary,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(width: AppSpacing.s2),
                  Icon(
                    PhosphorIconsRegular.caretRight,
                    size: AppIconSize.small.value,
                    color: colors.inkSecondary,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A rounded `surface-raised` card of [PrefRow]s, with an optional
/// `label-caps` header above it.
class PrefGroup extends StatelessWidget {
  const PrefGroup({super.key, this.label, required this.children});

  /// Shown in capitals above the card.
  final String? label;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final label = this.label;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (label != null)
          Padding(
            padding: const EdgeInsets.only(
              left: AppSpacing.s4,
              bottom: AppSpacing.s2,
            ),
            child: Semantics(
              header: true,
              child: Text(
                label.toUpperCase(),
                style: AppTypography.labelCaps.copyWith(
                  color: colors.inkSecondary,
                ),
              ),
            ),
          ),
        ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.xl),
          child: ColoredBox(
            color: colors.surfaceRaised,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.s2),
              child: Column(children: children),
            ),
          ),
        ),
      ],
    );
  }
}
