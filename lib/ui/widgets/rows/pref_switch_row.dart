import 'package:flutter/material.dart';

import '../../theme/app_colors.dart';
import '../../theme/app_tokens.dart';
import '../../theme/app_typography.dart';

/// A `PrefGroup` row with a trailing [Switch]: icon, label,
/// an optional [hint] beneath, and the switch. At least 48dp tall; it grows
/// with the text scale. Tapping anywhere toggles it.
///
/// TalkBack reads it as one switch with its label, hint and state; the
/// switch's thumb position, not only its colour, shows the state.
class PrefSwitchRow extends StatelessWidget {
  const PrefSwitchRow({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    required this.onChanged,
    this.hint,
    this.switchKey,
  });

  /// A Phosphor Regular glyph.
  final IconData icon;
  final String label;
  final String? hint;
  final bool value;

  /// Null disables the row.
  final ValueChanged<bool>? onChanged;

  /// The key of the [Switch] itself, for tests.
  final Key? switchKey;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final onChanged = this.onChanged;
    final hint = this.hint;
    return MergeSemantics(
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onChanged == null ? null : () => onChanged(!value),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: AppSpacing.touchMin),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.s4,
                vertical: AppSpacing.s2,
              ),
              child: Row(
                children: [
                  ExcludeSemantics(
                    child: Icon(
                      icon,
                      size: AppIconSize.small.value,
                      color: colors.inkSecondary,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.s3),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          label,
                          style: AppTypography.body.copyWith(
                            color: colors.inkPrimary,
                          ),
                        ),
                        if (hint != null) ...[
                          const SizedBox(height: AppSpacing.s1 / 2),
                          Text(
                            hint,
                            style: AppTypography.meta.copyWith(
                              color: colors.inkSecondary,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpacing.s3),
                  Switch(
                    key: switchKey,
                    value: value,
                    onChanged: onChanged,
                    activeThumbColor: colors.onEmber,
                    activeTrackColor: colors.ember,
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
