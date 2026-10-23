// The queue timing (first after 4s, the rest 6s apart) follows GymMane's
// lib/app/app_shell.dart (_queueCelebration), GPLv3. See CREDITS.md.
import 'dart:async';

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/game/model/award_unlock.dart';
import '../../state/backup/restoring_provider.dart';
import '../../state/celebration_queue.dart';
import 'award_celebration.dart';

/// Plays award celebrations over [child], one at a time, with no caller
/// asking for them.
///
/// When unseen unlocks appear it waits [firstCelebrationDelay] (or
/// [nextCelebrationDelay] after a dismissal in the same run), then shows
/// [nextCelebration] of the latest unseen list once nothing sits above the
/// host's route, no restore runs and the app is in the foreground.
/// Dismissing marks the shown awards seen.
class CelebrationHost extends ConsumerStatefulWidget {
  const CelebrationHost({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<CelebrationHost> createState() => _CelebrationHostState();
}

class _CelebrationHostState extends ConsumerState<CelebrationHost> {
  /// The latest unseen list, as the database last reported it.
  List<AwardUnlock> _received = const [];

  /// Ids dismissed while this host lived. A failed `markSeen` leaves them
  /// unseen in the database; they replay on the next launch, not now.
  final Set<String> _dismissed = {};
  Timer? _wait;
  late final AppLifecycleListener _lifecycle;

  /// The wait ended; the celebration shows as soon as nothing blocks it.
  bool _due = false;
  bool _showing = false;

  /// Whether a celebration was dismissed since the unseen list was last
  /// empty.
  bool _celebratedOne = false;

  @override
  void initState() {
    super.initState();
    ref.listenManual(unseenAwardsProvider, (_, next) {
      if (next case AsyncData(:final value)) _unseenChanged(value);
    }, fireImmediately: true);
    ref.listenManual(restoringProvider, (_, restoring) {
      if (!restoring) _tryShowAfterFrame();
    });
    _lifecycle = AppLifecycleListener(onResume: _tryShowAfterFrame);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Registers the dependency, so a route above the host closing lands
    // here again.
    if (ModalRoute.isCurrentOf(context) != false) _tryShowAfterFrame();
  }

  @override
  void dispose() {
    _wait?.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  /// The unlocks still to celebrate.
  List<AwardUnlock> get _unseen => [
    for (final u in _received)
      if (!_dismissed.contains(u.awardId)) u,
  ];

  void _unseenChanged(List<AwardUnlock> unseen) {
    _received = unseen;
    if (_unseen.isEmpty) {
      _wait?.cancel();
      _wait = null;
      _due = false;
      _celebratedOne = false;
      return;
    }
    _schedule();
  }

  void _schedule() {
    if (_showing || _due || _wait != null || _unseen.isEmpty) return;
    _wait = Timer(
      _celebratedOne ? nextCelebrationDelay : firstCelebrationDelay,
      () {
        _wait = null;
        _due = true;
        _tryShow();
      },
    );
  }

  void _tryShowAfterFrame() {
    if (!_due) return;
    SchedulerBinding.instance.addPostFrameCallback((_) => _tryShow());
    SchedulerBinding.instance.ensureVisualUpdate();
  }

  bool get _blocked =>
      !mounted ||
      ModalRoute.isCurrentOf(context) == false ||
      ref.read(restoringProvider) ||
      _backgrounded;

  /// Whether the app is not in the foreground (inactive, hidden or paused).
  static bool get _backgrounded {
    final state = WidgetsBinding.instance.lifecycleState;
    return state != null && state != AppLifecycleState.resumed;
  }

  Future<void> _tryShow() async {
    if (!_due || _showing || _blocked) return;
    final celebration = nextCelebration(_unseen);
    _due = false;
    if (celebration == null) return;
    _showing = true;
    final queue = ref.read(celebrationQueueProvider);
    try {
      await showAwardCelebration(context, celebration);
      _dismissed.addAll(celebration.awardIds);
      // Before the write: its emission may empty the list and reset the run.
      _celebratedOne = true;
      await queue.markSeen(celebration);
    } finally {
      _showing = false;
    }
    if (mounted) _schedule();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
