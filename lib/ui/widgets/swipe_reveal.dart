import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_tokens.dart';
import '../theme/app_typography.dart';

/// A row that an end-to-start swipe slides aside to reveal one labeled
/// action button (icon and text, at least 48dp).
///
/// The swipe never acts: on release the row snaps open or closed, and only a
/// tap on the revealed button runs [onAction]. Tapping the open row closes
/// it. Unlike `Dismissible`, nothing happens on release.
///
/// The drag and its semantics scroll actions are hidden from TalkBack; give
/// the row a custom semantics action for [onAction] instead.
class SwipeReveal extends StatefulWidget {
  const SwipeReveal({
    super.key,
    required this.child,
    required this.actionLabel,
    required this.actionIcon,
    required this.onAction,
    this.actionKey,
    this.peekOnMount = false,
  });

  /// The width of the revealed button at a text scale of 1, before it is
  /// capped at half the row.
  static const double actionWidth = 96;

  /// How far [peekOnMount] slides the row open, as a share of the button.
  static const double peekFraction = 0.6;

  /// A release faster than this, in logical pixels per second, snaps in its
  /// direction whatever the position.
  static const double flingVelocity = 700;

  final Widget child;
  final String actionLabel;
  final IconData actionIcon;
  final VoidCallback onAction;

  /// Key of the revealed button, for tests.
  final Key? actionKey;

  /// Slide partly open and back once after the first frame, as a hint,
  /// unless animations are disabled.
  final bool peekOnMount;

  @override
  State<SwipeReveal> createState() => SwipeRevealState();
}

class SwipeRevealState extends State<SwipeReveal>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: AppMotion.reveal,
  );

  /// The revealed button's width, from the last layout.
  double _revealWidth = SwipeReveal.actionWidth;

  /// Whether any of the button shows.
  bool get isOpen => _controller.value > 0;

  @override
  void initState() {
    super.initState();
    if (widget.peekOnMount) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || MediaQuery.disableAnimationsOf(context)) return;
        unawaited(_peek());
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Snaps fully open.
  void open() => _snapTo(1);

  /// Snaps closed.
  void close() => _snapTo(0);

  void _snapTo(double target) {
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = target;
      return;
    }
    unawaited(
      _controller
          .animateTo(target, curve: AppMotion.revealCurve)
          .orCancel
          .catchError((Object _) {}),
    );
  }

  Future<void> _peek() async {
    final half = AppMotion.swipeHint ~/ 2;
    try {
      await _controller
          .animateTo(
            SwipeReveal.peekFraction,
            duration: half,
            curve: Curves.easeOut,
          )
          .orCancel;
      await _controller
          .animateTo(0, duration: half, curve: Curves.easeIn)
          .orCancel;
    } on TickerCanceled {
      // A drag took over; it decides where the row ends up.
    }
  }

  /// +1 when a positive horizontal delta opens the row (right-to-left
  /// text), -1 otherwise.
  double get _openSign =>
      Directionality.of(context) == TextDirection.rtl ? 1 : -1;

  void _onDragStart(DragStartDetails _) => _controller.stop();

  void _onDragUpdate(DragUpdateDetails details) {
    final delta = details.primaryDelta ?? 0;
    _controller.value = (_controller.value + _openSign * delta / _revealWidth)
        .clamp(0.0, 1.0);
  }

  void _onDragEnd(DragEndDetails details) {
    final velocity = _openSign * (details.primaryVelocity ?? 0);
    if (velocity.abs() > SwipeReveal.flingVelocity) {
      _snapTo(velocity > 0 ? 1 : 0);
    } else {
      _snapTo(_controller.value >= 0.5 ? 1 : 0);
    }
  }

  void _onAction() {
    close();
    widget.onAction();
  }

  @override
  Widget build(BuildContext context) {
    final scaled = MediaQuery.textScalerOf(context)
        .scale(SwipeReveal.actionWidth);
    return LayoutBuilder(
      builder: (context, constraints) {
        _revealWidth = math.max(
          AppSpacing.touchMin + AppSpacing.s2,
          math.min(scaled, constraints.maxWidth / 2),
        );
        return GestureDetector(
          excludeFromSemantics: true,
          onHorizontalDragStart: _onDragStart,
          onHorizontalDragUpdate: _onDragUpdate,
          onHorizontalDragEnd: _onDragEnd,
          child: AnimatedBuilder(
            animation: _controller,
            child: widget.child,
            builder: (context, child) {
              final offset = _controller.value * _revealWidth;
              final rtl = Directionality.of(context) == TextDirection.rtl;
              return Stack(
                children: [
                  Transform.translate(
                    offset: Offset(rtl ? offset : -offset, 0),
                    child: child,
                  ),
                  if (offset > 0) ...[
                    PositionedDirectional(
                      top: 0,
                      bottom: 0,
                      start: 0,
                      end: offset,
                      // Excluded so TalkBack sees only the row and the
                      // button; the row's own tap is covered while open.
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        excludeFromSemantics: true,
                        onTap: close,
                      ),
                    ),
                    PositionedDirectional(
                      top: 0,
                      bottom: 0,
                      end: 0,
                      width: offset,
                      child: ClipRect(
                        child: OverflowBox(
                          alignment: AlignmentDirectional.centerStart,
                          minWidth: _revealWidth,
                          maxWidth: _revealWidth,
                          child: _RevealedAction(
                            key: widget.actionKey,
                            label: widget.actionLabel,
                            icon: widget.actionIcon,
                            onTap: _onAction,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              );
            },
          ),
        );
      },
    );
  }
}

/// The destructive button behind the row: `hp-debt` with `on-ember` icon
/// and label, at least 48dp in each direction.
class _RevealedAction extends StatelessWidget {
  const _RevealedAction({
    super.key,
    required this.label,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsetsDirectional.only(start: AppSpacing.s2),
        child: Material(
          color: colors.hpDebt,
          borderRadius: BorderRadius.circular(AppRadius.md),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minHeight: AppSpacing.touchMin,
                minWidth: AppSpacing.touchMin,
              ),
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.s1),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      icon,
                      size: AppIconSize.small.value,
                      color: colors.onEmber,
                    ),
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          label,
                          maxLines: 1,
                          style: AppTypography.meta.copyWith(
                            color: colors.onEmber,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
