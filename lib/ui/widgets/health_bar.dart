import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../domain/budget/model/bar_change.dart';
import '../../domain/budget/model/budget_card_data.dart';
import '../../domain/budget/model/hp_band.dart';
import '../../domain/money/model/money.dart';
import '../../l10n/app_localizations.dart';
import '../animation/damage_queue.dart';
import '../animation/damage_shake.dart';
import '../theme/app_colors.dart';
import '../theme/app_tokens.dart';
import '../theme/app_typography.dart';
import '../theme/category_icons.dart';
import '../theme/category_palette.dart';
import 'transaction_row.dart';

/// One budget's health bar: the category icon and name, a 14px pill, then
/// "HP / max HP" in `moneyRow` ("₹3,200 / ₹8,000").
///
/// - **Normal:** the fill is `max(hpRatio, 0)` of the usable width, in the
///   band's `hp-*` color.
/// - **Carry:** with `carried > 0`, the right `min(carried / limit, 1)` of
///   the track is a hatched ghost, and the fill uses the rest.
/// - **Debt (HP < 0):** the track is tinted `hp-debt`, a red segment grows
///   from the left by `min(|hpRatio|, 1)` of the whole width, and the label
///   reads "−₹1,200 debt".
/// - **Max HP 0 with no spend:** the whole track is the ghost, with
///   `budgetCarryCoversAll` beneath.
///
/// Increases animate over [AppMotion.hpFill]. Inside a [DamageScope] a drop
/// plays the damage animation the [DamageQueue] hands this bar: per hit the
/// fill snaps and the label rolls ([AppMotion.damageSnap]), a "−₹" number
/// rises and fades, the bar flashes `hp-debt`, the nearest [DamageShake]
/// shakes and a haptic fires; then an `hp-trail` holds and drains. A bar
/// whose drop waits its turn shows the drop's old values. Outside a scope a
/// decrease jumps. With animations disabled every change jumps, and a drop
/// shows its total statically. TalkBack reads one sentence of the current
/// data, for example "Food budget, ₹3,200 of ₹8,000 left, 40 percent,
/// healthy", with the percent rounded down so it never crosses a band edge.
/// When carried debt shrinks the bar, a note follows: the carried amount, or
/// `budgetCarryCoversAll` when it takes the whole bar.
class HealthBar extends StatefulWidget {
  const HealthBar({super.key, required this.data});

  /// Must have its period fields filled.
  final BudgetCardData data;

  /// The pill's height.
  static const double barHeight = 14;

  /// Opacity of the `hp-debt` tint over the track while in debt.
  static const double debtTintAlpha = 0.2;

  /// Opacity of the `hp-debt` flash of a damage hit.
  static const double flashAlpha = 0.35;

  /// How far a damage number rises while it fades.
  static const double damageRise = 24;

  /// Keys, for tests.
  static const Key barKey = ValueKey('healthBarPill');
  static const Key labelKey = ValueKey('healthBarLabel');
  static const Key coversAllKey = ValueKey('healthBarCoversAll');

  /// The sentence TalkBack reads for [data]'s bar, with its carry note.
  static String semanticsLabel(AppLocalizations l10n, BudgetCardData data) {
    final view = data.view;
    final hp = view.hp!;
    final maxHp = view.maxHp!;
    final limit = view.limit!;
    final carried = view.carried ?? Money(0, limit.currency);
    final locale = l10n.localeName;
    final inDebt = hp.amountMinor < 0;
    final coversAll = !inDebt && maxHp.amountMinor == 0;
    final hpText = formatMoney(hp, locale);
    final ghost = limit.amountMinor > 0 && carried.amountMinor > 0;
    // Floored, with a little slack for float error (0.29 * 100 is
    // 28.999...), so 0.396 reads 39 and never sounds like the healthy band.
    final percent = ((view.hpRatio ?? 0) * 100 + 1e-9).floor();
    final sentence = inDebt
        ? l10n.budgetDebtSemantics(data.category.name, hpText)
        : l10n.budgetBarSemantics(
            data.category.name,
            hpText,
            formatMoney(maxHp, locale),
            percent,
            l10n.budgetBand(data.band.name),
          );
    final note = coversAll
        ? l10n.budgetCarryCoversAll
        : !inDebt && ghost
        ? l10n.budgetCarriedSemantics(formatMoney(carried, locale))
        : null;
    return note == null
        ? sentence
        : l10n.budgetSemanticsWithNote(sentence, note);
  }

  @override
  State<HealthBar> createState() => _HealthBarState();
}

class _HealthBarState extends State<HealthBar>
    with TickerProviderStateMixin
    implements DamageTarget {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: AppMotion.hpFill,
    value: 1,
  );
  late Animation<double> _ratio = AlwaysStoppedAnimation(_target);

  /// Runs once per damage play, over its whole length.
  late final AnimationController _playClock = AnimationController(vsync: this)
    ..addListener(_onPlayTick)
    ..addStatusListener((status) {
      if (status == AnimationStatus.completed) _endPlay();
    });

  /// Times the static "−₹" total shown with animations disabled.
  late final AnimationController _staticClock =
      AnimationController(vsync: this, duration: AppMotion.damageStaticNumber)
        ..addStatusListener((status) {
          if (status == AnimationStatus.completed && mounted) {
            setState(() => _staticDamage = null);
          }
        });

  /// Shakes this bar when no [DamageShake] is above it.
  final GlobalKey<DamageShakeState> _ownShake = GlobalKey();

  DamageQueue? _queue;
  ScrollPosition? _position;
  _Play? _play;
  _Hold? _hold;
  Money? _staticDamage;

  double get _target => widget.data.view.hpRatio ?? 0;

  @override
  String get budgetId => widget.data.view.budget.id;

  @override
  bool get isPlaying => _play != null;

  @override
  bool get isVisible {
    if (!mounted || _queue == null) return false;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return false;
    if (!TickerMode.valuesOf(context).enabled) return false;
    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) return false;
    final rect = MatrixUtils.transformRect(
      box.getTransformTo(null),
      Offset.zero & box.size,
    );
    return rect.overlaps(Offset.zero & MediaQuery.sizeOf(context));
  }

  @override
  double get globalTop {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) {
      return double.infinity;
    }
    return box.localToGlobal(Offset.zero).dy;
  }

  @override
  void pendingChanged() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final queue = DamageQueue.maybeOf(context);
    if (!identical(queue, _queue)) {
      _queue?.unregister(this);
      _queue = queue;
      queue?.register(this);
    }
    final position = queue == null
        ? null
        : Scrollable.maybeOf(context)?.position;
    if (!identical(position, _position)) {
      _position?.removeListener(_onScroll);
      _position = position;
      position?.addListener(_onScroll);
    }
  }

  @override
  void didUpdateWidget(HealthBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    final old = oldWidget.data;
    if (old.view.budget.id != budgetId && _play != null) {
      _stopPlay();
      _queue?.playEnded(this);
    }
    final target = _target;
    if (_play != null) {
      // The play owns what is shown; it ends on the current value.
      _controller.stop();
      _ratio = AlwaysStoppedAnimation(target);
      return;
    }
    final shown = _ratio.value;
    final queue = _queue;
    final oldHp = old.view.hp!;
    final newHp = widget.data.view.hp!;
    if (queue != null &&
        _hold == null &&
        old.view.budget.id == budgetId &&
        newHp.amountMinor < oldHp.amountMinor &&
        queue.pendingFor(budgetId) == null) {
      // The batch explaining this drop may land after this rebuild: hold
      // the old values for one frame, then jump if nothing came.
      _hold = _Hold(
        ratio: shown,
        hp: oldHp,
        maxHp: old.view.maxHp!,
        band: old.band,
      );
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _hold != null) setState(() => _hold = null);
      });
    }
    if (target == shown) return;
    if (target > shown && !MediaQuery.disableAnimationsOf(context)) {
      _ratio = Tween(begin: shown, end: target).animate(
        CurvedAnimation(parent: _controller, curve: AppMotion.hpFillCurve),
      );
      _controller.forward(from: 0);
    } else {
      _controller.stop();
      _ratio = AlwaysStoppedAnimation(target);
    }
  }

  @override
  void play(BarChange change) {
    if (!mounted) return;
    _hold = null;
    final reduced = MediaQuery.disableAnimationsOf(context);
    final current = _play;
    final t = _elapsed;

    if (!change.isDrop) {
      // An increase ends the play and fills from what is shown.
      final shown = current?.fillAt(t) ?? _ratio.value;
      _stopPlay();
      if (reduced || change.toRatio <= shown) {
        _ratio = AlwaysStoppedAnimation(change.toRatio);
      } else {
        _ratio = Tween(begin: shown, end: change.toRatio).animate(
          CurvedAnimation(parent: _controller, curve: AppMotion.hpFillCurve),
        );
        _controller.forward(from: 0);
      }
      _queue?.playEnded(this);
      setState(() {});
      return;
    }

    if (reduced) {
      _stopPlay();
      _controller.stop();
      _ratio = AlwaysStoppedAnimation(change.toRatio);
      if (change.hits.isNotEmpty) {
        _staticDamage = change.damage;
        _staticClock.forward(from: 0);
        _haptic(heavy: change.hits.any((h) => h.crossesBelowZero));
      }
      _queue?.playEnded(this);
      setState(() {});
      return;
    }

    _controller.stop();
    final fill = current?.fillAt(t) ?? change.fromRatio;
    final play = _Play(
      change: change,
      startRatio: fill,
      startTrail: current == null
          ? change.fromRatio
          : (current.trailAt(t) ?? fill),
      startHp: current?.hpAt(t) ?? change.fromHp,
      band: current?.bandAt(t) ?? change.fromBand,
    );
    _play = play;
    _playClock.duration = Duration(milliseconds: play.totalMs);
    _playClock.forward(from: 0);
    _onPlayTick();
    setState(() {});
  }

  /// Milliseconds into the running play.
  double get _elapsed {
    final play = _play;
    return play == null ? 0 : _playClock.value * play.totalMs;
  }

  /// Fires the haptic and shake of the next hit once its start has passed:
  /// at most one per tick, so a janky frame never bursts them.
  void _onPlayTick() {
    final play = _play;
    if (play == null || !mounted) return;
    final t = _elapsed;
    if (play.fired < play.hits.length && t >= play.startOf(play.fired)) {
      final hit = play.hits[play.fired++];
      _haptic(heavy: hit.crossesBelowZero);
      (DamageShake.maybeOf(context) ?? _ownShake.currentState)?.shake();
    }
  }

  void _haptic({required bool heavy}) {
    if (heavy) {
      HapticFeedback.heavyImpact();
    } else {
      HapticFeedback.mediumImpact();
    }
  }

  void _stopPlay() {
    _play = null;
    _playClock.stop();
  }

  void _endPlay() {
    if (_play == null) return;
    _stopPlay();
    _ratio = AlwaysStoppedAnimation(_target);
    _queue?.playEnded(this);
    if (mounted) setState(() {});
  }

  bool _scrollCheckScheduled = false;

  /// A scroll moves the bar at the next layout: check after that frame.
  void _onScroll() {
    if (_scrollCheckScheduled) return;
    _scrollCheckScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scrollCheckScheduled = false;
      _checkVisibility();
    });
  }

  /// Tells the queue when a bar with a pending drop is on screen, and ends
  /// a play whose bar left the screen.
  void _checkVisibility() {
    final queue = _queue;
    if (!mounted || queue == null) return;
    final visible = isVisible;
    if (_play != null) {
      if (!visible) _endPlay();
      return;
    }
    if (visible && queue.pendingFor(budgetId) != null) {
      queue.visibilityChanged(this);
    }
  }

  @override
  void dispose() {
    _queue?.unregister(this);
    _position?.removeListener(_onScroll);
    _controller.dispose();
    _playClock.dispose();
    _staticClock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final data = widget.data;
    final view = data.view;
    final category = data.category;
    final hp = view.hp!;
    final maxHp = view.maxHp!;
    final limit = view.limit!;
    final carried = view.carried ?? Money(0, limit.currency);
    final locale = l10n.localeName;
    final inDebt = hp.amountMinor < 0;
    final coversAll = !inDebt && maxHp.amountMinor == 0;

    final ghost = limit.amountMinor <= 0 || carried.amountMinor <= 0
        ? 0.0
        : math.min(carried.amountMinor / limit.amountMinor, 1.0);
    final semantics = HealthBar.semanticsLabel(l10n, data);
    final tint = CategoryPalette.resolve(category.colorToken)
        .resolve(Theme.of(context).brightness);

    final queue = _queue;
    if (queue != null) {
      // Visibility moves with layout, tabs and routes: depend on them and
      // check after each frame this bar builds in.
      ModalRoute.of(context);
      TickerMode.valuesOf(context);
      WidgetsBinding.instance.addPostFrameCallback((_) => _checkVisibility());
    }

    final damageStyle = AppTypography.headline.copyWith(
      color: colors.debit,
      fontFeatures: AppTypography.moneyRow.fontFeatures,
    );

    Widget pillAndLabel(BuildContext context, Widget? _) {
      final play = _play;
      final pending = play == null ? queue?.pendingFor(budgetId) : null;
      final hold = _hold;
      final t = _elapsed;
      double fill;
      double? trail;
      var flash = 0.0;
      HpBand band;
      Money shownHp;
      Money shownMax;
      final numbers = <Widget>[];
      if (play != null) {
        fill = play.fillAt(t);
        trail = play.trailAt(t);
        flash = play.flashAt(t);
        band = play.bandAt(t);
        shownHp = play.hpAt(t);
        shownMax = play.change.maxHp;
        for (var i = 0; i < play.hits.length; i++) {
          final p =
              (t - play.startOf(i)) / AppMotion.damageNumber.inMilliseconds;
          if (p < 0 || p >= 1) continue;
          numbers.add(
            _DamageNumber(
              key: ValueKey('healthBarDamage$i'),
              text: l10n.budgetDamage(formatMoney(play.hits[i].amount, locale)),
              style: damageStyle,
              rise: HealthBar.damageRise * Curves.easeOut.transform(p),
              opacity: 1 - Curves.easeIn.transform(p),
            ),
          );
        }
      } else if (pending != null) {
        fill = pending.fromRatio;
        band = pending.fromBand;
        shownHp = pending.fromHp;
        shownMax = pending.maxHp;
      } else if (hold != null) {
        fill = hold.ratio;
        band = hold.band;
        shownHp = hold.hp;
        shownMax = hold.maxHp;
      } else {
        fill = _ratio.value;
        band = data.band;
        shownHp = hp;
        shownMax = maxHp;
      }
      final staticDamage = _staticDamage;
      if (staticDamage != null) {
        numbers.add(
          _DamageNumber(
            key: const ValueKey('healthBarDamageStatic'),
            text: l10n.budgetDamage(formatMoney(staticDamage, locale)),
            style: damageStyle,
            rise: 0,
            opacity: 1,
          ),
        );
      }

      final hpText = formatMoney(shownHp, locale);
      final label = shownHp.amountMinor < 0
          ? l10n.budgetDebtLabel(hpText)
          : l10n.budgetHpLabel(hpText, formatMoney(shownMax, locale));
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: HealthBar.barHeight,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(
                  child: CustomPaint(
                    key: HealthBar.barKey,
                    size: const Size.fromHeight(HealthBar.barHeight),
                    painter: HealthBarPainter(
                      ratio: fill,
                      ghost: ghost,
                      band: band,
                      colors: colors,
                      trail: trail,
                      flash: flash,
                    ),
                  ),
                ),
                ...numbers,
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.s2),
          Text(
            label,
            key: HealthBar.labelKey,
            style: AppTypography.moneyRow.copyWith(color: colors.inkPrimary),
          ),
        ],
      );
    }

    Widget bar = Semantics(
      container: true,
      label: semantics,
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                CategoryIcons.resolve(category.iconKey).regular,
                size: AppIconSize.small.value,
                color: tint,
              ),
              const SizedBox(width: AppSpacing.s2),
              Expanded(
                child: Text(
                  category.name,
                  style: AppTypography.headline.copyWith(
                    color: colors.inkPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.s2),
          AnimatedBuilder(
            animation: Listenable.merge([_ratio, _playClock, _staticClock]),
            builder: pillAndLabel,
          ),
          if (coversAll) ...[
            const SizedBox(height: AppSpacing.s1),
            Text(
              l10n.budgetCarryCoversAll,
              key: HealthBar.coversAllKey,
              style: AppTypography.meta.copyWith(color: colors.inkSecondary),
            ),
          ],
        ],
      ),
    );
    if (queue != null && DamageShake.maybeOf(context) == null) {
      bar = DamageShake(key: _ownShake, child: bar);
    }
    return bar;
  }
}

/// The old values a bar shows for one frame after an unexplained drop.
final class _Hold {
  const _Hold({
    required this.ratio,
    required this.hp,
    required this.maxHp,
    required this.band,
  });

  final double ratio;
  final Money hp;
  final Money maxHp;
  final HpBand band;
}

/// One damage play's timeline, in milliseconds from its start. It only
/// tweens between the values its [change] carries.
final class _Play {
  _Play({
    required this.change,
    required this.startRatio,
    required this.startTrail,
    required this.startHp,
    required this.band,
  });

  final BarChange change;

  /// The fill, trail and HP shown when the play started.
  final double startRatio;
  final double startTrail;
  final Money startHp;

  /// The fill's band until the trail ends.
  final HpBand band;

  /// How many hits have fired their haptic and shake.
  int fired = 0;

  List<DamageHit> get hits => change.hits;

  static final int _snap = AppMotion.damageSnap.inMilliseconds;
  static final int _gap = AppMotion.damageComboGap.inMilliseconds;
  static final int _hold = AppMotion.damageTrailHold.inMilliseconds;
  static final int _drain = AppMotion.damageTrailDrain.inMilliseconds;
  static final int _number = AppMotion.damageNumber.inMilliseconds;
  static final int _flash = AppMotion.damageFlash.inMilliseconds;

  int startOf(int hit) => hit * _gap;

  int get _lastStart => hits.isEmpty ? 0 : startOf(hits.length - 1);
  int get _trailStart => _lastStart + _hold;
  int get _trailEnd => _trailStart + _drain;

  /// `(hits − 1) × 250 + 1200`, or the trail alone without hits.
  int get totalMs =>
      hits.isEmpty ? _trailEnd : math.max(_lastStart + _number, _trailEnd);

  /// The hit snapping at [t], the last one started.
  int _hitAt(double t) =>
      (t / _gap).floor().clamp(0, math.max(hits.length - 1, 0));

  double _snapAt(double t, int hit) =>
      ((t - startOf(hit)) / _snap).clamp(0.0, 1.0);

  double fillAt(double t) {
    if (hits.isEmpty) {
      return lerpDouble(startRatio, change.toRatio, _snapAt(t, 0))!;
    }
    final i = _hitAt(t);
    final from = i == 0 ? startRatio : hits[i - 1].ratioAfter;
    return lerpDouble(from, hits[i].ratioAfter, _snapAt(t, i))!;
  }

  /// The HP the label rolls through.
  Money hpAt(double t) {
    Money roll(Money from, Money to, double p) => Money(
      (from.amountMinor + (to.amountMinor - from.amountMinor) * p).round(),
      to.currency,
    );
    if (hits.isEmpty) return roll(startHp, change.toHp, _snapAt(t, 0));
    final i = _hitAt(t);
    final from = i == 0 ? startHp : hits[i - 1].hpAfter;
    return roll(from, hits[i].hpAfter, _snapAt(t, i));
  }

  /// Null once the trail has drained.
  double? trailAt(double t) {
    if (t >= _trailEnd) return null;
    if (t < _trailStart) return startTrail;
    final p = AppMotion.damageTrailDrainCurve.transform(
      (t - _trailStart) / _drain,
    );
    return lerpDouble(startTrail, change.toRatio, p);
  }

  double flashAt(double t) {
    for (var i = 0; i < hits.length; i++) {
      final d = t - startOf(i);
      if (d >= 0 && d < _flash) return HealthBar.flashAlpha;
    }
    return 0;
  }

  HpBand bandAt(double t) => t < _trailEnd ? band : change.toBand;
}

/// A "−₹450" floating off the right end of the bar. Hidden from TalkBack
/// and from taps.
class _DamageNumber extends StatelessWidget {
  const _DamageNumber({
    super.key,
    required this.text,
    required this.style,
    required this.rise,
    required this.opacity,
  });

  final String text;
  final TextStyle style;
  final double rise;
  final double opacity;

  @override
  Widget build(BuildContext context) => Positioned(
    right: 0,
    bottom: HealthBar.barHeight + AppSpacing.s1 + rise,
    child: IgnorePointer(
      child: ExcludeSemantics(
        child: Opacity(
          opacity: opacity.clamp(0.0, 1.0),
          child: Text(text, style: style),
        ),
      ),
    ),
  );
}

/// Paints the pill of a [HealthBar] at [ratio], the shown `hpRatio` (which
/// moves during an increase or damage animation), with the damage [trail]
/// and [flash] when a hit plays.
class HealthBarPainter extends CustomPainter {
  const HealthBarPainter({
    required this.ratio,
    required this.ghost,
    required this.band,
    required this.colors,
    this.trail,
    this.flash = 0,
  });

  /// The `hpRatio` drawn, in [-1, 1].
  final double ratio;

  /// The share of the track, from the right, given to the carry ghost, in
  /// [0, 1]. Not drawn while [ratio] is below 0.
  final double ghost;

  /// The band that colors a fill at or above 0.
  final HpBand band;

  final AppColors colors;

  /// The `hpRatio` the `hp-trail` segment reaches, drawn under the fill on
  /// the same geometry; null when there is no trail.
  final double? trail;

  /// The opacity of the `hp-debt` flash over the track; 0 when none.
  final double flash;

  /// Gap between the ghost's hatch lines.
  static const double hatchSpacing = 6;

  /// Width of a ghost hatch line.
  static const double hatchStroke = 2;

  /// The fill's share of the whole track width: `max(ratio, 0)` of the
  /// usable width when not in debt, else `min(|ratio|, 1)`.
  double get fillShare => _shareOf(ratio);

  /// The trail's share of the whole track width, on the fill's geometry; 0
  /// without a trail.
  double get trailShare {
    final t = trail;
    return t == null ? 0 : _shareOf(t);
  }

  double _shareOf(double r) =>
      r < 0 ? math.min(-r, 1.0) : math.max(r, 0) * (1 - ghost.clamp(0.0, 1.0));

  /// The ghost's share of the whole track width; 0 in debt.
  double get ghostShare => ratio < 0 ? 0 : ghost.clamp(0.0, 1.0);

  /// The fill color: `hp-debt` in debt, else the [band]'s color.
  Color get fillColor => ratio < 0
      ? colors.hpDebt
      : switch (band) {
          HpBand.healthy => colors.hpHealthy,
          HpBand.low => colors.hpLow,
          // Rising out of debt: the fill is still drawn at or above 0.
          HpBand.debt => colors.hpLow,
        };

  @override
  void paint(Canvas canvas, Size size) {
    final radius = Radius.circular(size.height / 2);
    final track = RRect.fromRectAndRadius(Offset.zero & size, radius);
    canvas.save();
    canvas.clipRRect(track);
    canvas.drawRect(Offset.zero & size, Paint()..color = colors.mutedFill);

    if (ratio < 0) {
      canvas.drawRect(
        Offset.zero & size,
        Paint()
          ..color = colors.hpDebt.withValues(alpha: HealthBar.debtTintAlpha),
      );
    }

    final ghostWidth = size.width * ghostShare;
    if (ghostWidth > 0) {
      final ghostRect = Rect.fromLTWH(
        size.width - ghostWidth,
        0,
        ghostWidth,
        size.height,
      );
      canvas.save();
      canvas.clipRect(ghostRect);
      final hatch = Paint()
        ..color = colors.inkSecondary.withValues(alpha: 0.5)
        ..strokeWidth = hatchStroke;
      for (
        var x = ghostRect.left - size.height;
        x < ghostRect.right;
        x += hatchSpacing
      ) {
        canvas.drawLine(
          Offset(x, size.height),
          Offset(x + size.height, 0),
          hatch,
        );
      }
      canvas.restore();
    }

    final trailWidth = size.width * trailShare;
    if (trailWidth > 0) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(0, 0, trailWidth, size.height),
          radius,
        ),
        Paint()..color = colors.hpTrail,
      );
    }

    final fillWidth = size.width * fillShare;
    if (fillWidth > 0) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(0, 0, fillWidth, size.height),
          radius,
        ),
        Paint()..color = fillColor,
      );
    }

    if (flash > 0) {
      canvas.drawRect(
        Offset.zero & size,
        Paint()..color = colors.hpDebt.withValues(alpha: flash),
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(HealthBarPainter old) =>
      old.ratio != ratio ||
      old.ghost != ghost ||
      old.band != band ||
      old.colors != colors ||
      old.trail != trail ||
      old.flash != flash;
}
