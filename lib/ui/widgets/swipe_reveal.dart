import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_tokens.dart';
import '../theme/app_typography.dart';

/// One button a [SwipeReveal] uncovers: [icon] over [label] in [foreground]
/// on [background]. [key] is the button's, for tests.
class SwipeRevealAction {
  const SwipeRevealAction({
    required this.label,
    required this.icon,
    required this.onTap,
    required this.background,
    required this.foreground,
    this.key,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final Color background;
  final Color foreground;
  final Key? key;
}

/// A row that an end-to-start swipe slides aside to reveal one or two
/// labeled action buttons (icon and text, each at least 48dp), in the order
/// of [actions] from the start side.
///
/// The swipe never acts: on release the row snaps open or closed, and only a
/// tap on a revealed button runs its `onTap`. Tapping the open row closes
/// it. Unlike `Dismissible`, nothing happens on release.
///
/// The drag and its semantics scroll actions are hidden from TalkBack; give
/// the row its own semantics action or buttons for each action instead.
class SwipeReveal extends StatefulWidget {
  const SwipeReveal({
    super.key,
    required this.child,
    required this.actions,
    this.peekOnMount = false,
  }) : assert(actions.length == 1 || actions.length == 2, 'one or two actions');

  /// The width of each revealed button at a text scale of 1, before all of
  /// them together are capped at half the row.
  static const double actionWidth = 96;

  /// How far [peekOnMount] slides the row open, as a share of the buttons.
  static const double peekFraction = 0.6;

  /// A release faster than this, in logical pixels per second, snaps in its
  /// direction whatever the position.
  static const double flingVelocity = 700;

  final Widget child;

  /// The revealed buttons, one or two.
  final List<SwipeRevealAction> actions;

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

  /// The revealed buttons' total width, from the last layout.
  double _revealWidth = SwipeReveal.actionWidth;

  /// Whether any of the buttons shows.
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

  void _onAction(SwipeRevealAction action) {
    close();
    action.onTap();
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.actions.length;
    final scaled =
        MediaQuery.textScalerOf(context).scale(SwipeReveal.actionWidth) * count;
    return LayoutBuilder(
      builder: (context, constraints) {
        _revealWidth = math.max(
          (AppSpacing.touchMin + AppSpacing.s2) * count,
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
                      // buttons; the row's own tap is covered while open.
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
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              for (final action in widget.actions)
                                Expanded(
                                  child: _RevealedAction(
                                    key: action.key,
                                    action: action,
                                    onTap: () => _onAction(action),
                                  ),
                                ),
                            ],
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

/// One button behind the row, in its action's colors, at least 48dp in
/// each direction.
class _RevealedAction extends StatelessWidget {
  const _RevealedAction({super.key, required this.action, required this.onTap});

  final SwipeRevealAction action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: action.label,
      excludeSemantics: true,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsetsDirectional.only(start: AppSpacing.s2),
        child: Material(
          color: action.background,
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
                      action.icon,
                      size: AppIconSize.small.value,
                      color: action.foreground,
                    ),
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          action.label,
                          maxLines: 1,
                          style: AppTypography.meta.copyWith(
                            color: action.foreground,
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
