import 'package:flutter/scheduler.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/budget/model/bar_change.dart';
import '../../l10n/app_localizations.dart';
import '../../state/budget/bar_changes_provider.dart';
import '../../state/budget/budgets_provider.dart';
import '../../state/sms/sms_import_notifier.dart';
import '../theme/app_tokens.dart';
import '../widgets/health_bar.dart';

/// A health bar the [DamageQueue] can play drops on.
abstract interface class DamageTarget {
  /// The budget whose drops this bar plays.
  String get budgetId;

  /// Laid out, ticking, on the current route and on screen.
  bool get isVisible;

  /// The bar's top edge in global coordinates: plays start top to bottom.
  double get globalTop;

  /// Whether a play is running on this bar.
  bool get isPlaying;

  /// Starts a play of [change], or retargets the running one from what the
  /// bar shows now. A change that is not a drop ends the running play.
  /// The bar calls [DamageQueue.playEnded] when the play is over.
  void play(BarChange change);

  /// The pending drop of this bar's budget appeared, changed or went away:
  /// the bar rebuilds to hold, or to show current values.
  void pendingChanged();
}

/// Holds the pending drops of each budget and plays them on visible bars:
/// top to bottom, [AppMotion.damageBarGap] apart, at most
/// [AppMotion.damageMaxAnimating] at once (a trail-only play counts too).
/// With animations disabled every play starts at once. Provided by a
/// [DamageScope].
abstract class DamageQueue {
  /// The queue of the nearest [DamageScope], or null outside one (the bar
  /// then keeps its plain behavior).
  static DamageQueue? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<_DamageQueueScope>()?.queue;

  void register(DamageTarget target);

  void unregister(DamageTarget target);

  /// The drop waiting for [budgetId]'s bar, not yet started.
  BarChange? pendingFor(String budgetId);

  /// A bar moved, appeared or became visible: pending drops may start.
  void visibilityChanged(DamageTarget target);

  /// [target]'s play is over: its slot is free.
  void playEnded(DamageTarget target);
}

/// Wraps the app shell: listens to [barChangesProvider], queues each drop
/// for its budget's bar until a visible bar plays it, drops stale ones
/// (the budget left the batch's active periods or changed period), and
/// announces each user-made change once through TalkBack with the bar's new
/// sentence. Scan-only changes stay silent. Nothing is persisted (AD-2).
///
/// An SMS drain imports one message per write, so each import arrives as its
/// own batch. While a drain runs (`SmsImportState.draining`), and for
/// [AppMotion.damageImportSettle] after it ends, a bar whose pending drop is
/// scan-only does not start: the drain's drops merge into one pending change
/// per bar (`mergePendingBarChanges`, at most five hits) and play as one
/// combo when the hold lifts. The hold never delays a user-made drop, nor a
/// retarget of a bar already playing.
class DamageScope extends ConsumerStatefulWidget {
  const DamageScope({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<DamageScope> createState() => _DamageScopeState();
}

class _DamageScopeState extends ConsumerState<DamageScope>
    with TickerProviderStateMixin
    implements DamageQueue {
  final Map<String, BarChange> _pending = {};
  final Set<DamageTarget> _targets = {};
  final Set<DamageTarget> _playing = {};

  /// Runs for [AppMotion.damageBarGap] after each start; no other bar
  /// starts meanwhile.
  late final AnimationController _gap =
      AnimationController(vsync: this, duration: AppMotion.damageBarGap)
        ..addStatusListener((status) {
          if (status == AnimationStatus.completed) _schedule();
        });

  /// Runs for [AppMotion.damageImportSettle] after a drain ends; scan-only
  /// drops stay held meanwhile. Preserved under reduced motion: it waits for
  /// the drain's last batch, it is not an animation.
  late final AnimationController _settle =
      AnimationController(
        vsync: this,
        duration: AppMotion.damageImportSettle,
        animationBehavior: AnimationBehavior.preserve,
      )..addStatusListener((status) {
        if (status == AnimationStatus.completed) _scheduleSoon();
      });

  /// Whether an SMS drain is running.
  bool _draining = false;

  bool _scheduled = false;

  /// Whether scan-only drops wait instead of starting.
  bool get _held => _draining || _settle.isAnimating;

  @override
  void initState() {
    super.initState();
    ref.listenManual(
      smsImportNotifierProvider.select((s) => s.draining),
      (_, draining) => _onDraining(draining),
      fireImmediately: true,
    );
  }

  @override
  void dispose() {
    _gap.dispose();
    _settle.dispose();
    super.dispose();
  }

  void _onDraining(bool draining) {
    if (draining == _draining) return;
    _draining = draining;
    if (draining) {
      // The hold continues; the settle starts again when this drain ends.
      _settle.stop();
    } else {
      _settle.forward(from: 0);
    }
  }

  @override
  void register(DamageTarget target) => _targets.add(target);

  @override
  void unregister(DamageTarget target) {
    _targets.remove(target);
    if (_playing.remove(target)) _scheduleSoon();
  }

  @override
  BarChange? pendingFor(String budgetId) {
    final change = _pending[budgetId];
    // A drop for a playing bar is a retarget, not something to hold.
    if (change == null || _isPlaying(budgetId)) return null;
    return change;
  }

  @override
  void visibilityChanged(DamageTarget target) => _scheduleSoon();

  @override
  void playEnded(DamageTarget target) {
    if (_playing.remove(target)) _scheduleSoon();
  }

  bool _isPlaying(String budgetId) =>
      _playing.any((t) => t.budgetId == budgetId);

  void _onBatch(BarChangeBatch batch) {
    final affected = <String>{};
    _pending.removeWhere((id, change) {
      final stale = batch.activePeriodStarts[id] != change.periodStartUtcMs;
      if (stale) affected.add(id);
      return stale;
    });
    for (final change in batch.changes) {
      final id = change.budgetId;
      final pending = _pending[id];
      // A playing bar takes every change of its budget, increases too.
      if (pending == null && !change.isDrop && !_isPlaying(id)) continue;
      final merged = pending == null
          ? change
          : mergePendingBarChanges(pending, change);
      if (merged.isDrop || _isPlaying(id)) {
        _pending[id] = merged;
      } else {
        _pending.remove(id);
      }
      affected.add(id);
    }
    // After the frame, so the cards read are the ones this batch produced:
    // inside this listener the card provider may not have caught up yet.
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (mounted) _announce(batch);
    });
    SchedulerBinding.instance.ensureVisualUpdate();
    _whenSafe(() {
      for (final target in [..._targets]) {
        if (affected.contains(target.budgetId)) target.pendingChanged();
      }
      _schedule();
    });
  }

  /// Announces the new sentence of each bar a user-made change moved.
  void _announce(BarChangeBatch batch) {
    final made = [
      for (final c in batch.changes)
        if (c.userMade) c.budgetId,
    ];
    if (made.isEmpty || !mounted) return;
    final cards = ref.read(budgetCardsProvider).value;
    if (cards == null) return;
    final l10n = AppLocalizations.of(context);
    final view = View.of(context);
    final direction = Directionality.of(context);
    for (final id in made.toSet()) {
      final card = cards.where((c) => c.view.budget.id == id).firstOrNull;
      if (card == null) continue;
      SemanticsService.sendAnnouncement(
        view,
        HealthBar.semanticsLabel(l10n, card),
        direction,
      );
    }
  }

  /// Runs [action] now, or after the frame when called during one.
  void _whenSafe(VoidCallback action) {
    final phase = SchedulerBinding.instance.schedulerPhase;
    if (phase == SchedulerPhase.persistentCallbacks ||
        phase == SchedulerPhase.midFrameMicrotasks) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (mounted) action();
      });
      SchedulerBinding.instance.ensureVisualUpdate();
    } else {
      action();
    }
  }

  void _scheduleSoon() {
    if (_scheduled) return;
    _scheduled = true;
    _whenSafe(() {
      _scheduled = false;
      _schedule();
    });
  }

  /// Retargets playing bars, then starts the pending drops of visible bars
  /// top to bottom while the gap and the limit allow. While a drain holds,
  /// scan-only drops wait to merge into one combo.
  void _schedule() {
    if (!mounted) return;
    final reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;

    for (final target in [..._playing]) {
      final change = _pending.remove(target.budgetId);
      if (change != null) target.play(change);
    }

    final held = _held;
    final waiting = [
      for (final t in _targets)
        if (_pending[t.budgetId] case final change?
            when !t.isPlaying && t.isVisible && (change.userMade || !held))
          t,
    ]..sort((a, b) => a.globalTop.compareTo(b.globalTop));
    final started = <String>{};
    for (final target in waiting) {
      final id = target.budgetId;
      if (started.contains(id)) continue;
      if (!reduced &&
          (_gap.isAnimating ||
              _playing.length >= AppMotion.damageMaxAnimating)) {
        break;
      }
      final change = _pending.remove(id);
      if (change == null) continue;
      started.add(id);
      _playing.add(target);
      target.play(change);
      // The other bars of this budget now show current values.
      for (final other in [..._targets]) {
        if (other != target && other.budgetId == id) other.pendingChanged();
      }
      if (!reduced) _gap.forward(from: 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<BarChangeBatch>(barChangesProvider, (_, next) => _onBatch(next));
    return _DamageQueueScope(queue: this, child: widget.child);
  }
}

class _DamageQueueScope extends InheritedWidget {
  const _DamageQueueScope({required this.queue, required super.child});

  final DamageQueue queue;

  @override
  bool updateShouldNotify(_DamageQueueScope old) => old.queue != queue;
}
