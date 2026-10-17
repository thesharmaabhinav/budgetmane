// Ported from GymMane's lib/widgets/glass.dart (GlassSurface), GPLv3.
// See CREDITS.md.
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Peak opacity of the white sheen at the top edge, light and dark.
const double _sheenLight = 0.3;
const double _sheenDark = 0.07;

/// Where the sheen fades out, as a fraction of the height.
const double _sheenStop = 0.6;

/// Opacity and width of the hairline border, light and dark.
const double _hairlineLight = 0.5;
const double _hairlineDark = 0.08;
const double _hairlineWidth = 0.8;

/// Frosted glass: blurs what is behind it, lays [tint] over it, then a white
/// top sheen and a hairline border. No shadow.
class GlassSurface extends StatelessWidget {
  const GlassSurface({
    super.key,
    required this.child,
    required this.radius,
    required this.blur,
    required this.tint,
  });

  final Widget child;
  final double radius;

  /// Backdrop blur sigma.
  final double blur;

  /// Already-translucent fill, for example `AppColors.navBg`.
  final Color tint;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final shape = BorderRadius.circular(radius);
    return ClipRRect(
      borderRadius: shape,
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: DecoratedBox(
          decoration: BoxDecoration(borderRadius: shape, color: tint),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: shape,
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.white.withValues(
                    alpha: dark ? _sheenDark : _sheenLight,
                  ),
                  Colors.white.withValues(alpha: 0),
                ],
                stops: const [0, _sheenStop],
              ),
              border: Border.all(
                color: Colors.white.withValues(
                  alpha: dark ? _hairlineDark : _hairlineLight,
                ),
                width: _hairlineWidth,
              ),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}
