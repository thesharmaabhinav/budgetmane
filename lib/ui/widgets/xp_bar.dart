import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_tokens.dart';

/// A 6px XP bar: an `accent` fill on a `muted-fill` track, showing how far
/// [xpIntoLevel] is through [xpForNextLevel].
///
/// The bar tracks a continuous position, `level + xpIntoLevel /
/// xpForNextLevel`, and paints its fractional part. Every change animates
/// from the position shown to the new one over [AppMotion.xpFill], in either
/// direction, so a level-up fills through full and wraps to the new level's
/// fraction, and a correction down wraps back the other way. A change
/// mid-animation retargets from what is shown. With animations disabled the
/// bar jumps. Landing exactly on a level shows that level's fraction: empty.
///
/// The bar carries no text; its parent says the numbers.
class XpBar extends StatefulWidget {
  const XpBar({
    super.key,
    required this.level,
    required this.xpIntoLevel,
    required this.xpForNextLevel,
  }) : assert(xpForNextLevel > 0),
       assert(xpIntoLevel >= 0 && xpIntoLevel < xpForNextLevel);

  final int level;
  final int xpIntoLevel;

  /// Must be above 0.
  final int xpForNextLevel;

  /// The bar's height.
  static const double barHeight = 6;

  /// Keys, for tests.
  static const Key barKey = ValueKey('xpBarPaint');

  /// The continuous position of [level] plus the share of [xpForNextLevel]
  /// in [xpIntoLevel].
  static double positionOf(int level, int xpIntoLevel, int xpForNextLevel) =>
      level + xpIntoLevel / xpForNextLevel;

  @override
  State<XpBar> createState() => _XpBarState();
}

class _XpBarState extends State<XpBar> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: AppMotion.xpFill,
    value: 1,
  );

  late double _from = _target;
  late double _to = _target;

  double get _target =>
      XpBar.positionOf(widget.level, widget.xpIntoLevel, widget.xpForNextLevel);

  /// The position shown now.
  double get _shown => lerpDouble(
    _from,
    _to,
    AppMotion.xpFillCurve.transform(_controller.value),
  )!;

  @override
  void didUpdateWidget(XpBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    final target = _target;
    if (target == _to) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 1;
      _from = target;
      _to = target;
      return;
    }
    // Span at most one level, so a big jump wraps the bar once, not many
    // times in 400ms.
    _from = _shown.clamp(target - 1, target + 1).toDouble();
    _to = target;
    _controller.forward(from: 0);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return SizedBox(
      height: XpBar.barHeight,
      width: double.infinity,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final p = _shown;
          return CustomPaint(
            key: XpBar.barKey,
            size: const Size.fromHeight(XpBar.barHeight),
            painter: XpBarPainter(fraction: p - p.floor(), colors: colors),
          );
        },
      ),
    );
  }
}

/// Paints an [XpBar]: the `muted-fill` track and an `accent` fill from the
/// left over [fraction] of the width, with pill corners.
class XpBarPainter extends CustomPainter {
  const XpBarPainter({required this.fraction, required this.colors});

  /// The share of the track filled, in [0, 1).
  final double fraction;

  final AppColors colors;

  @override
  void paint(Canvas canvas, Size size) {
    final radius = Radius.circular(math.min(AppRadius.full, size.height / 2));
    final track = RRect.fromRectAndRadius(Offset.zero & size, radius);
    canvas.save();
    canvas.clipRRect(track);
    canvas.drawRect(Offset.zero & size, Paint()..color = colors.mutedFill);
    final fillWidth = size.width * fraction.clamp(0.0, 1.0);
    if (fillWidth > 0) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(0, 0, fillWidth, size.height),
          radius,
        ),
        Paint()..color = colors.accent,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(XpBarPainter old) =>
      old.fraction != fraction || old.colors != colors;
}
