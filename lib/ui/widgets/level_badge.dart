import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../l10n/app_localizations.dart';
import '../theme/app_colors.dart';
import '../theme/app_tokens.dart';
import '../theme/app_typography.dart';

/// The level number in `display` on an `ember` circle. The circle is at
/// least [minDiameter] across and grows with the text, so it holds the
/// number at large text scales.
///
/// When [level] rises the badge pulses, scaling 1.0 → [pulseScale] → 1.0
/// over [AppMotion.levelUp]. It never pulses on its first build, on a level
/// drop, or with animations disabled.
class LevelBadge extends StatefulWidget {
  const LevelBadge({super.key, required this.level});

  final int level;

  /// The smallest diameter: two digits of `display` fit inside.
  static const double minDiameter = 56;

  /// The peak scale of the level-up pulse.
  static const double pulseScale = 1.15;

  /// Keys, for tests.
  static const Key circleKey = ValueKey('levelBadgeCircle');

  @override
  State<LevelBadge> createState() => LevelBadgeState();
}

class LevelBadgeState extends State<LevelBadge>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: AppMotion.levelUp,
  );

  static final Animatable<double> _pulse = TweenSequence<double>([
    TweenSequenceItem(
      tween: Tween(
        begin: 1.0,
        end: LevelBadge.pulseScale,
      ).chain(CurveTween(curve: Curves.easeIn)),
      weight: 1,
    ),
    TweenSequenceItem(
      tween: Tween(
        begin: LevelBadge.pulseScale,
        end: 1.0,
      ).chain(CurveTween(curve: Curves.easeOut)),
      weight: 1,
    ),
  ]);

  /// The badge's scale now, for tests.
  @visibleForTesting
  double get scale =>
      _controller.isAnimating ? _pulse.evaluate(_controller) : 1.0;

  @override
  void didUpdateWidget(LevelBadge oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.level > oldWidget.level &&
        !MediaQuery.disableAnimationsOf(context)) {
      _controller.forward(from: 0);
    } else if (widget.level < oldWidget.level) {
      _controller.reset();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final text = NumberFormat.decimalPattern(l10n.localeName)
        .format(widget.level);
    final style = AppTypography.display.copyWith(color: colors.onEmber);
    final textScaler = MediaQuery.textScalerOf(context);
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: Directionality.of(context),
      textScaler: textScaler,
      maxLines: 1,
    )..layout();
    final diameter = math.max(
      LevelBadge.minDiameter,
      math.max(painter.width, painter.height) + 2 * AppSpacing.s2,
    );
    painter.dispose();

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) => Transform.scale(scale: scale, child: child),
      child: SizedBox.square(
        key: LevelBadge.circleKey,
        dimension: diameter,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: colors.ember,
            shape: BoxShape.circle,
          ),
          child: Center(
            child: Text(text, style: style, maxLines: 1, softWrap: false),
          ),
        ),
      ),
    );
  }
}
