import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_tokens.dart';
import '../theme/app_typography.dart';

/// An imported transaction's original SMS text, as received: the `raw`
/// monospace style in `ink-primary` on a `surface-raised-2` block. The
/// text wraps; nothing is cut.
class RawSmsBlock extends StatelessWidget {
  const RawSmsBlock({super.key, required this.body});

  /// The raw SMS body.
  final String body;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surfaceRaised2,
        borderRadius: BorderRadius.circular(AppRadius.sm),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.s3),
        child: Text(
          body,
          style: AppTypography.raw.copyWith(color: colors.inkPrimary),
        ),
      ),
    );
  }
}
