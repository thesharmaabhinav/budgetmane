import 'dart:async';

import 'package:budgetmane/data/db/app_database.dart';
import 'package:budgetmane/data/errors/data_error.dart';
import 'package:budgetmane/data/repositories/award_repository.dart';
import 'package:budgetmane/domain/budget/model/budget.dart';
import 'package:budgetmane/domain/errors/model/money_overflow_error.dart';
import 'package:budgetmane/domain/game/model/award_unlock.dart';
import 'package:budgetmane/domain/game/model/catalog.dart';
import 'package:budgetmane/domain/game/model/game_snapshot.dart';
import 'package:budgetmane/domain/ledger/model/transaction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_direction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_origin.dart';
import 'package:budgetmane/domain/ledger/model/transaction_status.dart';
import 'package:budgetmane/domain/money/model/money.dart';
import 'package:budgetmane/domain/settings/model/app_settings.dart';
import 'package:budgetmane/state/award_evaluator.dart';
import 'package:budgetmane/state/clock_provider.dart';
import 'package:budgetmane/state/database_provider.dart';
import 'package:budgetmane/state/game/award_repository_provider.dart';
import 'package:budgetmane/state/game_snapshot_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fixed_clock.dart';
import '../support/test_database.dart';

int istMs(int y, int m, int d, [int h = 0, int min = 0]) =>
    localMs(ist, y, m, d, h, min);

/// An [AwardRepository] that counts [all] calls (one per evaluation) and can
/// hold them on a [gate].
class _CountingRepository extends AwardRepository {
  _CountingRepository(super.db);

  int reads = 0;
  Completer<void>? gate;

  /// Thrown by the next [all] call only.
  Object? throwOnce;

  @override
  Future<List<AwardUnlock>> all() async {
    reads++;
    final error = throwOnce;
    if (error != null) {
      throwOnce = null;
      throw error;
    }
    final g = gate;
    if (g != null) await g.future;
    return super.all();
  }
}

/// The test-controlled value of `gameSnapshotProvider`.
class _Snapshot extends Notifier<AsyncValue<GameSnapshot>> {
  @override
  AsyncValue<GameSnapshot> build() => const AsyncLoading();

  void emit(AsyncValue<GameSnapshot> value) => state = value;
}

final _snapshotProvider = NotifierProvider<_Snapshot, AsyncValue<GameSnapshot>>(
  _Snapshot.new,
);

void main() {
  // The snapshot's "now" and the real clock's "now" differ on purpose.
  final snapshotNow = istMs(2026, 4, 10);
  final realNow = istMs(2026, 4, 10, 15, 30);
  final clock = FixedClock(realNow, offsetAt: fixedZone(ist));

  late AppDatabase db;
  late _CountingRepository repository;
  late ProviderContainer container;

  Transaction tx(String id) => Transaction(
    id: id,
    direction: TransactionDirection.debit,
    amount: Money(100, 'INR'),
    merchant: 'Shop',
    categoryId: 'food',
    occurredAt: snapshotNow,
    createdAt: snapshotNow,
    origin: TransactionOrigin.manual,
    status: TransactionStatus.manual,
  );

  GameSnapshot snap({
    List<Transaction> ledger = const [],
    List<Budget> budgets = const [],
  }) => GameSnapshot(
    transactions: ledger,
    budgets: budgets,
    limits: const [],
    resets: const [],
    periods: const {},
    settings: AppSettings(),
    nowUtcMs: snapshotNow,
    clock: clock,
  );

  void emit(AsyncValue<GameSnapshot> value) =>
      container.read(_snapshotProvider.notifier).emit(value);

  AwardEvaluator evaluator() => container.read(awardEvaluatorProvider.notifier);

  Future<void> settle() async {
    for (var i = 0; i < 5; i++) {
      await pumpEventQueue();
    }
  }

  Future<List<AwardUnlock>> rows() => AwardRepository(db).all();

  setUp(() {
    db = openTestDatabase();
    repository = _CountingRepository(db);
    container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        clockProvider.overrideWithValue(clock),
        awardRepositoryProvider.overrideWithValue(repository),
        gameSnapshotProvider.overrideWith(
          (ref) => ref.watch(_snapshotProvider),
        ),
      ],
    );
    container.listen(awardEvaluatorProvider, (_, _) {});
  });

  tearDown(() async {
    container.dispose();
    await settle();
    await db.close();
  });

  test('a newly satisfied id is unlocked at the real clock', () async {
    emit(AsyncData(snap(ledger: [tx('a')])));
    await settle();
    expect(await rows(), [
      AwardUnlock(awardId: 'first-log', unlockedAt: realNow),
    ]);
  });

  test('re-emission neither duplicates nor changes rows', () async {
    emit(AsyncData(snap(ledger: [tx('a')])));
    await settle();
    final first = await rows();
    emit(AsyncData(snap(ledger: [tx('a')])));
    await settle();
    emit(AsyncData(snap(ledger: [tx('a'), tx('b')])));
    await settle();
    expect(await rows(), first);
    expect(repository.reads, 3);
  });

  test('unlocks are sticky after the condition stops holding', () async {
    emit(AsyncData(snap(ledger: [tx('a')])));
    await settle();
    emit(AsyncData(snap()));
    await settle();
    expect(await rows(), [
      AwardUnlock(awardId: 'first-log', unlockedAt: realNow),
    ]);
  });

  test('a StateError from the rules is survived and retried', () async {
    // A budget with no limit version: the rules throw StateError.
    final noLimit = Budget(
      id: 'b',
      categoryId: 'food',
      currency: 'INR',
      carryPenalty: false,
      startedAt: istMs(2026, 3, 1),
    );
    emit(AsyncData(snap(ledger: [tx('a')], budgets: [noLimit])));
    await settle();
    expect(await rows(), isEmpty);

    emit(AsyncData(snap(ledger: [tx('a')])));
    await settle();
    expect([for (final r in await rows()) r.awardId], ['first-log']);
  });

  for (final (name, error) in [
    ('a DataError from the repository', DataError(Exception('disk'))),
    ('a DomainError', const MoneyOverflowError()),
  ]) {
    test('$name is survived and retried', () async {
      repository.throwOnce = error;
      emit(AsyncData(snap(ledger: [tx('a')])));
      await settle();
      expect(repository.reads, 1);
      expect(await rows(), isEmpty);

      emit(AsyncData(snap(ledger: [tx('a')])));
      await settle();
      expect([for (final r in await rows()) r.awardId], ['first-log']);
    });
  }

  test('a rerun pending at pause() waits for the final resume', () async {
    final gate = repository.gate = Completer<void>();
    emit(AsyncData(snap()));
    await settle();
    emit(AsyncData(snap()));
    await settle();
    expect(repository.reads, 1, reason: 'one in flight, a rerun pending');

    final notifier = evaluator();
    final pausing = [notifier.pause(), notifier.pause()];
    repository.gate = null;
    gate.complete();
    await Future.wait(pausing);
    await settle();
    expect(repository.reads, 1, reason: 'the pending rerun is dropped');

    emit(AsyncData(snap(ledger: [tx('a')])));
    await settle();
    notifier.resume();
    await settle();
    expect(repository.reads, 1, reason: 'still paused once');

    notifier.resume();
    await settle();
    expect(repository.reads, 2);
    expect([for (final r in await rows()) r.awardId], ['first-log']);
  });

  test('loading and error emissions are ignored', () async {
    await settle();
    expect(repository.reads, 0, reason: 'initial loading');
    emit(AsyncError(StateError('boom'), StackTrace.empty));
    await settle();
    emit(const AsyncLoading());
    await settle();
    expect(repository.reads, 0);
    expect(await rows(), isEmpty);
  });

  test('an error while paused drops the last snapshot: resume writes no '
      'unlock (AD-11 restore)', () async {
    final notifier = evaluator();
    await notifier.pause();
    // The pre-restore snapshot, then the restored one failing.
    emit(AsyncData(snap(ledger: [tx('a')])));
    await settle();
    emit(AsyncError(StateError('restored read failed'), StackTrace.empty));
    await settle();
    notifier.resume();
    await settle();
    expect(await rows(), isEmpty);

    // The next loaded snapshot is evaluated as usual.
    emit(AsyncData(snap(ledger: [tx('b')])));
    await settle();
    expect([for (final r in await rows()) r.awardId], ['first-log']);
  });

  test('an emission when all awards are unlocked stops early', () async {
    await repository.unlock(GameCatalog.awardIds, 1);
    emit(AsyncData(snap(ledger: [tx('a')])));
    await settle();
    expect(repository.reads, 1);
    expect({for (final r in await rows()) r.unlockedAt}, {1});
  });

  test('nested pauses run exactly once on the last resume', () async {
    final notifier = evaluator();
    await notifier.pause();
    await notifier.pause();
    emit(AsyncData(snap(ledger: [tx('a')])));
    await settle();
    notifier.resume();
    await settle();
    expect(repository.reads, 0, reason: 'still paused once');
    expect(await rows(), isEmpty);

    notifier.resume();
    await settle();
    expect(repository.reads, 1);
    expect([for (final r in await rows()) r.awardId], ['first-log']);

    notifier.resume();
    await settle();
    expect(repository.reads, 1, reason: 'a stray resume is ignored');
  });

  test('pause() waits for the in-flight evaluation', () async {
    final gate = repository.gate = Completer<void>();
    emit(AsyncData(snap(ledger: [tx('a')])));
    await settle();
    expect(repository.reads, 1);

    var paused = false;
    final pausing = evaluator().pause().then((_) => paused = true);
    await settle();
    expect(paused, isFalse);

    repository.gate = null;
    gate.complete();
    await pausing;
    expect([for (final r in await rows()) r.awardId], ['first-log']);

    // Nothing runs while paused, and resume runs once.
    emit(AsyncData(snap(ledger: [tx('a')], budgets: const [])));
    await settle();
    expect(repository.reads, 1);
    evaluator().resume();
    await settle();
    expect(repository.reads, 2);
  });

  test('pause() completes at once when nothing runs', () async {
    await expectLater(evaluator().pause(), completes);
  });

  test('emissions during an evaluation collapse into one rerun', () async {
    final gate = repository.gate = Completer<void>();
    emit(AsyncData(snap()));
    await settle();
    for (var i = 0; i < 3; i++) {
      emit(AsyncData(snap(ledger: [tx('t$i')])));
    }
    await settle();
    expect(repository.reads, 1);

    repository.gate = null;
    gate.complete();
    await settle();
    expect(repository.reads, 2);
    expect([for (final r in await rows()) r.awardId], ['first-log']);
  });

  test('no work after dispose', () async {
    final gate = repository.gate = Completer<void>();
    emit(AsyncData(snap(ledger: [tx('a')])));
    await settle();
    expect(repository.reads, 1);

    container.dispose();
    repository.gate = null;
    gate.complete();
    await settle();
    expect(await rows(), isEmpty);
  });
}
