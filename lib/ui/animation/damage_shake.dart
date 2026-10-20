import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../theme/app_tokens.dart';

/// Shakes [child] horizontally when a damage hit lands on a health bar
/// inside it: [AppMotion.damageShakeOffset] pixels, decaying to rest over
/// [AppMotion.damageShake]. Hit testing follows the moved child, and input
/// is never blocked.
///
/// A `HealthBar` shakes its nearest [DamageShake] ancestor (a `BudgetCard`
/// provides one), or itself when there is none.
class DamageShake extends StatefulWidget {
  const DamageShake({super.key, required this.child});

  final Widget child;

  /// The nearest [DamageShake] above [context], or null.
  static DamageShakeState? maybeOf(BuildContext context) =>
      context.findAncestorStateOfType<DamageShakeState>();

  /// Back-and-forth swings in one shake.
  static const int swings = 3;

  @override
  State<DamageShake> createState() => DamageShakeState();
}

class DamageShakeState extends State<DamageShake>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: AppMotion.damageShake,
  );

  /// Starts a shake, restarting one that is running.
  void shake() => _controller.forward(from: 0);

  /// The horizontal offset now, for tests.
  double get offset {
    final t = _controller.value;
    if (!_controller.isAnimating || t >= 1) return 0;
    return AppMotion.damageShakeOffset *
        (1 - t) *
        math.sin(t * DamageShake.swings * 2 * math.pi);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _controller,
    builder: (context, child) =>
        Transform.translate(offset: Offset(offset, 0), child: child),
    child: widget.child,
  );
}
