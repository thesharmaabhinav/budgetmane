import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/errors/data_error.dart';
import '../domain/errors/model/domain_error.dart';
import '../domain/game/model/catalog.dart';
import '../domain/game/model/game_snapshot.dart';
import '../domain/game/rules/awards.dart';
import '../domain/game/rules/xp.dart';
import 'clock_provider.dart';
import 'game/award_repository_provider.dart';
import 'game_snapshot_provider.dart';

/// The award evaluator (FR29–FR30, AD-8): the single award listener on
/// [gameSnapshotProvider] and the only caller of `AwardRepository.unlock`.
///
/// Each loaded snapshot schedules an evaluation; loading states are ignored,
/// and an error schedules nothing and drops the last loaded snapshot, so no
/// evaluation runs until the next one loads. An evaluation reads the unlocked ids (and stops when every
/// catalog award is unlocked), computes `eligibleAwards` on the latest
/// snapshot, and unlocks the newly satisfied ids at [clockProvider]'s real
/// "now". Unlocks are sticky: nothing is revoked when a condition stops
/// holding. A `StateError` or `DomainError` from the rules or a `DataError`
/// from the repository is logged in debug builds, and the next emission
/// retries.
///
/// Evaluations never overlap: emissions during one collapse into a single
/// rerun on the latest snapshot. [pause] and [resume] nest, for Epic 6's
/// restore.
///
/// It must stay listened (`bootstrap` does), and no notifier, command or
/// repository calls it.
final awardEvaluatorProvider = NotifierProvider<AwardEvaluator, void>(
  AwardEvaluator.new,
);

class AwardEvaluator extends Notifier<void> {
  int _pauses = 0;
  bool _rerun = false;
  GameSnapshot? _latest;

  /// Completes when the in-flight evaluation finishes; null when none runs.
  Completer<void>? _running;

  @override
  void build() {
    ref.listen<AsyncValue<GameSnapshot>>(gameSnapshotProvider, (_, next) {
      if (next case AsyncData(:final value)) {
        _latest = value;
        _schedule();
      } else if (next is AsyncError) {
        // Never evaluate an older snapshot after a failed one, for example
        // the pre-restore one against the restored unlocks (AD-11).
        _latest = null;
      }
    }, fireImmediately: true);
  }

  /// Pauses evaluation. Pauses nest: each needs its own [resume].
  ///
  /// The returned future completes once any in-flight evaluation has
  /// finished, at once when none is running.
  Future<void> pause() {
    _pauses++;
    return _running?.future ?? Future<void>.value();
  }

  /// Undoes one [pause]; ignored when not paused. The last resume schedules
  /// exactly one evaluation on the latest snapshot.
  void resume() {
    if (_pauses == 0) return;
    _pauses--;
    if (_pauses == 0) _schedule();
  }

  void _schedule() {
    if (_pauses > 0 || !ref.mounted) return;
    if (_running != null) {
      _rerun = true;
      return;
    }
    unawaited(_run());
  }

  Future<void> _run() async {
    final running = _running = Completer<void>();
    try {
      do {
        _rerun = false;
        await _evaluate();
        if (!ref.mounted) return;
      } while (_rerun && _pauses == 0);
    } finally {
      _rerun = false;
      _running = null;
      running.complete();
    }
  }

  Future<void> _evaluate() async {
    try {
      final repository = ref.read(awardRepositoryProvider);
      final unlocked = {
        for (final unlock in await repository.all()) unlock.awardId,
      };
      if (!ref.mounted) return;
      if (GameCatalog.awardIds.every(unlocked.contains)) return;

      final snapshot = _latest;
      if (snapshot == null) return;
      final eligible = eligibleAwards(
        snapshot,
        totalXp(snapshot, snapshot.nowUtcMs),
      );
      final fresh = [
        for (final id in eligible)
          if (!unlocked.contains(id)) id,
      ];
      if (fresh.isEmpty) return;
      await repository.unlock(fresh, ref.read(clockProvider).nowUtcMs());
    } on StateError catch (error) {
      if (kDebugMode) debugPrint('Award evaluation failed: $error');
    } on DomainError catch (error) {
      if (kDebugMode) debugPrint('Award evaluation failed: $error');
    } on DataError catch (error) {
      if (kDebugMode) debugPrint('Award unlocks failed to save: $error');
    }
  }
}
