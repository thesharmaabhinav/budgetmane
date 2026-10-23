// The celebration layout (entry stagger, `_fade`) and the confetti
// (`_Bit`, `_seedBits`, `_ConfettiPainter`) are ported from GymMane's
// lib/widgets/award_celebration.dart (AwardCelebration), GPLv3. The save
// card, signature, profile and gallery were left out. See CREDITS.md.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';

import '../../domain/game/model/catalog.dart';
import '../../l10n/app_localizations.dart';
import '../../state/celebration_queue.dart';
import '../theme/app_colors.dart';
import '../theme/app_tokens.dart';
import '../theme/app_typography.dart';
import '../theme/award_copy.dart';
import '../widgets/award_medal.dart';
import '../widgets/buttons/primary_button.dart';

/// The entry: scrim, medal scale and the staggered text.
const Duration _entry = Duration(milliseconds: 900);

/// One confetti fall.
const Duration _confetti = Duration(milliseconds: 5200);

/// How many confetti bits fall.
const int _bitCount = 84;

/// A medal's size in the summary's grid.
const double _summaryMedal = 88;

/// Shows [celebration] on the root navigator and completes when it is
/// dismissed: by the button, a tap anywhere, or back.
///
/// With animations on it is a full-screen overlay with a scaling medal and
/// confetti; with "Remove animations" a plain dialog with a static medal.
/// Either way it fires one heavy haptic and announces the award to
/// TalkBack.
Future<void> showAwardCelebration(
  BuildContext context,
  Celebration celebration,
) async {
  final l10n = AppLocalizations.of(context);
  final announcement = switch (celebration) {
    SingleCelebration(:final unlock) => l10n.gameAwardUnlockedSemantics(
      AwardCopy.title(l10n, unlock.awardId),
    ),
    SummaryCelebration(:final unlocks) => l10n.gameAwardsUnlockedSummary(
      unlocks.length,
    ),
  };
  final navigator = Navigator.of(context, rootNavigator: true);
  final reduceMotion = MediaQuery.disableAnimationsOf(context);

  HapticFeedback.heavyImpact();
  SemanticsService.sendAnnouncement(
    View.of(context),
    announcement,
    Directionality.of(context),
  );

  if (reduceMotion) {
    await showDialog<void>(
      context: context,
      useRootNavigator: true,
      barrierDismissible: true,
      animationStyle: AnimationStyle.noAnimation,
      builder: (_) => _StaticCelebration(celebration: celebration),
    );
    return;
  }
  await navigator.push(
    PageRouteBuilder<void>(
      opaque: false,
      transitionDuration: Duration.zero,
      reverseTransitionDuration: Duration.zero,
      pageBuilder: (_, _, _) => _AnimatedCelebration(celebration: celebration),
    ),
  );
}

/// Pops the celebration's route once, however many dismiss gestures land.
void _dismiss(BuildContext context) {
  final route = ModalRoute.of(context);
  if (route == null || !route.isCurrent) return;
  Navigator.of(context).pop();
}

/// The text and medals of [celebration]. [fade] wraps each staggered piece
/// (from, to as fractions of the entry) and [medal] wraps the single medal.
List<Widget> _content(
  BuildContext context,
  Celebration celebration, {
  required double medalSize,
  Widget Function(double from, double to, Widget child)? fade,
  Widget Function(Widget medal)? medal,
}) {
  final l10n = AppLocalizations.of(context);
  final colors = context.colors;
  Widget f(double from, double to, Widget child) =>
      fade == null ? child : fade(from, to, child);
  final dismiss = PrimaryButton(
    label: l10n.gameAwardDismiss,
    autofocus: true,
    onPressed: () => _dismiss(context),
  );

  switch (celebration) {
    case SingleCelebration(:final unlock):
      final copy = AwardCopy.of(l10n, unlock.awardId);
      final disc = AwardMedal(awardId: unlock.awardId, size: medalSize);
      return [
        medal == null ? disc : medal(disc),
        const SizedBox(height: AppSpacing.s6),
        f(
          0.3,
          0.65,
          Text(
            l10n.gameAwardUnlocked.toUpperCase(),
            textAlign: TextAlign.center,
            style: AppTypography.labelCaps.copyWith(color: colors.inkSecondary),
          ),
        ),
        const SizedBox(height: AppSpacing.s3),
        f(
          0.38,
          0.75,
          Text(
            copy.title,
            textAlign: TextAlign.center,
            style: AppTypography.title.copyWith(color: colors.inkPrimary),
          ),
        ),
        const SizedBox(height: AppSpacing.s3),
        f(
          0.46,
          0.85,
          Text(
            copy.condition,
            textAlign: TextAlign.center,
            style: AppTypography.body.copyWith(color: colors.inkSecondary),
          ),
        ),
        const SizedBox(height: AppSpacing.s7),
        f(0.6, 1, dismiss),
      ];
    case SummaryCelebration(:final unlocks):
      return [
        f(
          0.1,
          0.5,
          Text(
            l10n.gameAwardsUnlockedSummary(unlocks.length),
            textAlign: TextAlign.center,
            style: AppTypography.title.copyWith(color: colors.inkPrimary),
          ),
        ),
        const SizedBox(height: AppSpacing.s6),
        f(
          0.2,
          0.7,
          Wrap(
            alignment: WrapAlignment.center,
            spacing: AppSpacing.s4,
            runSpacing: AppSpacing.s4,
            children: [
              for (final u in unlocks)
                SizedBox(
                  width: _summaryMedal + AppSpacing.s4,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AwardMedal(awardId: u.awardId, size: _summaryMedal),
                      const SizedBox(height: AppSpacing.s2),
                      ExcludeSemantics(
                        child: Text(
                          AwardCopy.title(l10n, u.awardId),
                          textAlign: TextAlign.center,
                          style: AppTypography.meta.copyWith(
                            color: colors.inkSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.s7),
        f(0.6, 1, dismiss),
      ];
  }
}

/// The catalog index that seeds the confetti.
int _seedOf(Celebration celebration) {
  final id = switch (celebration) {
    SingleCelebration(:final unlock) => unlock.awardId,
    SummaryCelebration(:final unlocks) => unlocks.first.awardId,
  };
  return math.max(0, GameCatalog.awardIds.indexOf(id));
}

/// The reduce-motion form: a plain dialog, no confetti, no scale.
class _StaticCelebration extends StatelessWidget {
  const _StaticCelebration({required this.celebration});

  final Celebration celebration;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final medal = math.min(size.width * 0.4, 160.0);
    return Dialog(
      backgroundColor: context.colors.surfaceRaised,
      // A tap on the dialog itself dismisses too, like the barrier.
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTap: () => _dismiss(context),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.s6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: _content(context, celebration, medalSize: medal),
          ),
        ),
      ),
    );
  }
}

/// The animated form: a full-screen scrim, the medal scaling in, confetti
/// and the staggered text.
class _AnimatedCelebration extends StatefulWidget {
  const _AnimatedCelebration({required this.celebration});

  final Celebration celebration;

  @override
  State<_AnimatedCelebration> createState() => _AnimatedCelebrationState();
}

class _AnimatedCelebrationState extends State<_AnimatedCelebration>
    with TickerProviderStateMixin {
  late final AnimationController _in = AnimationController(
    vsync: this,
    duration: _entry,
  )..forward();
  late final AnimationController _fall = AnimationController(
    vsync: this,
    duration: _confetti,
  )..forward();
  List<_Bit>? _bits;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _bits ??= _seedBits(_seedOf(widget.celebration), context.colors);
  }

  @override
  void dispose() {
    _in.dispose();
    _fall.dispose();
    super.dispose();
  }

  double _stagger(double start, double end) {
    final v = ((_in.value - start) / (end - start)).clamp(0.0, 1.0);
    return Curves.easeOutCubic.transform(v);
  }

  Widget _fade(double from, double to, Widget child) {
    final v = _stagger(from, to);
    return Opacity(
      opacity: v,
      child: Transform.translate(offset: Offset(0, 16 * (1 - v)), child: child),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final size = MediaQuery.sizeOf(context);
    final medal = math.min(
      math.min(size.width * 0.72, 300.0),
      size.height * 0.3,
    );
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onTap: () => _dismiss(context),
      child: Semantics(
        scopesRoute: true,
        explicitChildNodes: true,
        child: AnimatedBuilder(
          animation: _in,
          builder: (context, _) {
            final scrim = Curves.easeOut.transform(
              (_in.value * 2.2).clamp(0.0, 1.0),
            );
            return Material(
              color: colors.pageBg.withValues(alpha: 0.95 * scrim),
              child: Stack(
                children: [
                  Positioned.fill(
                    child: IgnorePointer(
                      child: ExcludeSemantics(
                        child: RepaintBoundary(
                          child: CustomPaint(
                            painter: _ConfettiPainter(_fall, _bits!),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned.fill(
                    child: SafeArea(
                      child: LayoutBuilder(
                        builder: (context, constraints) =>
                            SingleChildScrollView(
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppSpacing.s6,
                                vertical: AppSpacing.s4,
                              ),
                              child: ConstrainedBox(
                                constraints: BoxConstraints(
                                  minHeight: math.max(
                                    0,
                                    constraints.maxHeight - 2 * AppSpacing.s4,
                                  ),
                                ),
                                child: Center(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: _content(
                                      context,
                                      widget.celebration,
                                      medalSize: medal,
                                      fade: _fade,
                                      medal: (disc) => Center(
                                        child: Transform.scale(
                                          scale:
                                              0.74 + 0.26 * _stagger(0, 0.55),
                                          child: Opacity(
                                            opacity: _stagger(0, 0.3),
                                            child: disc,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _Bit {
  _Bit(
    this.x,
    this.delay,
    this.fall,
    this.sway,
    this.spin,
    this.w,
    this.h,
    this.color,
  );

  final double x;
  final double delay;
  final double fall;
  final double sway;
  final double spin;
  final double w;
  final double h;
  final Color color;
}

/// [_bitCount] bits seeded from catalog index [seed], in theme colors
/// (never `accent` or `brass`).
List<_Bit> _seedBits(int seed, AppColors colors) {
  final palette = [
    colors.ember,
    colors.info,
    colors.hpHealthy,
    colors.catShopping,
    colors.catBills,
    colors.catTravel,
    colors.catGroceries,
  ];
  final rnd = math.Random(seed * 7717 + 13);
  return List.generate(_bitCount, (_) {
    final strip = rnd.nextDouble() < 0.35;
    return _Bit(
      rnd.nextDouble(),
      rnd.nextDouble() * 0.30,
      0.34 + rnd.nextDouble() * 0.12,
      (rnd.nextDouble() - 0.5) * 0.16,
      (rnd.nextDouble() - 0.5) * 15,
      strip ? 5 : 8 + rnd.nextDouble() * 4,
      strip ? 16 + rnd.nextDouble() * 8 : 8 + rnd.nextDouble() * 4,
      palette[rnd.nextInt(palette.length)],
    );
  });
}

class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter(this.t, this.bits) : super(repaint: t);

  final Animation<double> t;
  final List<_Bit> bits;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint();
    for (final b in bits) {
      final life = (t.value - b.delay) / b.fall;
      if (life <= 0 || life >= 1.2) continue;
      final y = -0.08 + life * 1.22;
      final x = b.x + math.sin(life * 5.4 + b.x * 9) * b.sway;
      final fade = life < 0.05
          ? life / 0.05
          : (life > 0.86 ? (1 - (life - 0.86) / 0.14).clamp(0.0, 1.0) : 1.0);
      paint.color = b.color.withValues(alpha: fade);
      canvas
        ..save()
        ..translate(x * size.width, y * size.height)
        ..rotate(life * b.spin);
      canvas
        ..drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset.zero, width: b.w, height: b.h),
            const Radius.circular(1.6),
          ),
          paint,
        )
        ..restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter old) => false;
}
