import 'dart:async';

import 'package:budgetmane/data/db/app_database.dart';
import 'package:budgetmane/data/errors/data_error.dart';
import 'package:budgetmane/data/repositories/sender_repository.dart';
import 'package:budgetmane/data/repositories/transaction_repository.dart';
import 'package:budgetmane/domain/budget/model/budget.dart';
import 'package:budgetmane/domain/budget/model/budget_limit.dart';
import 'package:budgetmane/domain/budget/model/period_status.dart';
import 'package:budgetmane/domain/errors/model/invalid_currency_error.dart';
import 'package:budgetmane/domain/game/rules/period_status.dart';
import 'package:budgetmane/domain/game/rules/terms.dart';
import 'package:budgetmane/domain/ledger/model/transaction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_origin.dart';
import 'package:budgetmane/domain/ledger/model/transaction_status.dart';
import 'package:budgetmane/domain/ledger/rules/merchant_key.dart';
import 'package:budgetmane/domain/money/model/money.dart';
import 'package:budgetmane/domain/parsing/model/banks.dart';
import 'package:budgetmane/domain/parsing/model/sms_capture_state.dart';
import 'package:budgetmane/domain/parsing/model/sender_rule.dart';
import 'package:budgetmane/domain/parsing/model/sms_import.dart';
import 'package:budgetmane/domain/parsing/rules/parse_sms.dart';
import 'package:budgetmane/domain/parsing/rules/source_hash.dart';
import 'package:budgetmane/domain/settings/model/app_settings.dart';
import 'package:budgetmane/domain/time/model/time_range.dart';
import 'package:budgetmane/state/backup/restoring_provider.dart';
import 'package:budgetmane/state/categories/categories_provider.dart';
import 'package:budgetmane/state/clock_provider.dart';
import 'package:budgetmane/state/database_provider.dart';
import 'package:budgetmane/state/merchant_rules/merchant_rules_provider.dart';
import 'package:budgetmane/state/settings/settings_provider.dart';
import 'package:budgetmane/state/sms/paste_sms_command.dart';
import 'package:budgetmane/state/sms/sender_repository_provider.dart';
import 'package:budgetmane/state/sms/sms_capture_available_provider.dart';
import 'package:budgetmane/state/sms/sms_import_notifier.dart';
import 'package:budgetmane/state/transactions/transactions_provider.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uuid/uuid.dart';

import '../../support/fake_sms_channels.dart';
import '../../support/fixed_clock.dart';
import '../../support/lifecycle.dart';
import '../../support/test_database.dart';

/// A UPI debit to Swiggy in HDFC's format: a confident match.
const _swiggy =
    'Rs.250.00 debited from A/c XX4521 on 12-10-26 to VPA swiggy@icici. '
    'UPI Ref 628512341111.';

/// A generic spend: a low-confidence match.
const _generic = 'Rs. 92.50 was spent on your card';

/// A captured header for HDFC's `HDFCBK` key.
const _hdfc = 'VM-HDFCBK-T';

/// A [TransactionRepository] whose `importSms` throws for marked bodies.
class _ScriptedRepository extends TransactionRepository {
  _ScriptedRepository(AppDatabase db) : super(db, const Uuid());

  /// Bodies containing one of these throw a `DataError`.
  final Set<String> dataFailures = {};

  /// Bodies containing one of these throw a `DomainError`.
  final Set<String> domainFailures = {};

  @override
  Future<ImportResult> importSms(SmsImport sms) async {
    if (domainFailures.any(sms.body.contains)) {
      throw const InvalidCurrencyError('XXX');
    }
    if (dataFailures.any(sms.body.contains)) {
      throw DataError(StateError('write refused'));
    }
    return super.importSms(sms);
  }
}

/// A [SenderRepository] whose `all()` throws a `DataError` while [failAll].
class _FlakySenderRepository extends SenderRepository {
  _FlakySenderRepository(super.db, super.clock);

  bool failAll = false;

  @override
  Future<List<SenderRule>> all() async {
    if (failAll) throw DataError(StateError('read refused'));
    return super.all();
  }
}

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();

  // 2026-10-18 14:35 IST.
  final now = localMs(ist, 2026, 10, 18, 14, 35);
  final received = now - const Duration(minutes: 5).inMilliseconds;

  late AppDatabase db;
  late FakePlatformChannel platform;
  late FakeSmsChannel sms;
  late MutableClock clock;
  late _ScriptedRepository repository;
  late _FlakySenderRepository senders;

  setUp(() {
    db = openTestDatabase();
    platform = FakePlatformChannel();
    sms = FakeSmsChannel();
    clock = MutableClock(now, offsetAt: fixedZone(ist));
    repository = _ScriptedRepository(db);
    senders = _FlakySenderRepository(db, clock);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  });
  tearDown(() => db.close());

  /// A container like `bootstrap`'s: categories seeded, the registry
  /// applied, the settings adopted, the mirror and importer listened. The
  /// start drain has run (on an empty store) and the records are cleared.
  Future<ProviderContainer> start({
    bool readSms = true,
    bool onboarded = true,
    bool autoAdd = true,
  }) async {
    final c = ProviderContainer.test(
      overrides: [
        databaseProvider.overrideWithValue(db),
        clockProvider.overrideWithValue(clock),
        transactionRepositoryProvider.overrideWithValue(repository),
        senderRepositoryProvider.overrideWithValue(senders),
        ...fakeSmsChannelOverrides(platform, sms),
      ],
    );
    await c.read(categoryRepositoryProvider).seedIfEmpty();
    await c.read(senderRepositoryProvider).applyRegistry();
    c
        .read(settingsProvider.notifier)
        .adopt(
          AppSettings(
            readSms: readSms,
            onboardingDone: onboarded,
            autoAdd: autoAdd,
          ),
        );
    c.listen(smsImportNotifierProvider, (_, _) {});
    await pumpEventQueue();
    sms
      ..calls.clear()
      ..fetches.clear()
      ..acks.clear();
    return c;
  }

  SmsImportNotifier importer(ProviderContainer c) =>
      c.read(smsImportNotifierProvider.notifier);

  Future<List<Transaction>> rows() =>
      TransactionRepository(db, const Uuid()).watchAll().first;

  TransactionStatus statusFor(String body, {bool autoAdd = true}) =>
      autoAdd && parseSms('HDFCBK', body, banks)!.confidence >= autoAddThreshold
      ? TransactionStatus.auto
      : TransactionStatus.review;

  test('the fixtures: Swiggy is confident, the generic spend is not', () {
    expect(statusFor(_swiggy), TransactionStatus.auto);
    expect(statusFor(_generic), TransactionStatus.review);
  });

  group('guard', () {
    test('readSms off: null, no channel call', () async {
      final c = await start(readSms: false);
      sms.addPending(_hdfc, _swiggy, received);
      expect(await importer(c).drain(), isNull);
      expect(sms.calls, isNot(contains('fetchPending')));
      expect(await rows(), isEmpty);
    });

    test('not onboarded: null, no channel call', () async {
      final c = await start(onboarded: false);
      sms.addPending(_hdfc, _swiggy, received);
      expect(await importer(c).drain(), isNull);
      expect(sms.calls, isNot(contains('fetchPending')));
    });

    test('capture not available: null, no channel call', () async {
      sms.currentStatus = captureStatus(listenerEnabled: false);
      final c = await start();
      expect(
        c.read(smsCaptureAvailableProvider).value,
        const SmsCaptureOff(apiLevel: 34),
      );
      sms.addPending(_hdfc, _swiggy, received);
      expect(await importer(c).drain(), isNull);
      expect(sms.calls, isNot(contains('fetchPending')));
    });

    test(
      'readSms turned off between pages stops before the next fetch',
      () async {
        final c = await start();
        sms.pageSize = 1;
        sms
          ..addPending(_hdfc, _swiggy, received)
          ..addPending(_hdfc, _swiggy, received + 1);
        sms.onFetch = () {
          c
              .read(settingsProvider.notifier)
              .adopt(AppSettings(onboardingDone: true));
          sms.onFetch = null;
        };
        final result = await importer(c).drain();
        expect(sms.fetches, [0]);
        expect(result!.added, 1);
        expect(sms.pending, hasLength(1));
      },
    );
  });

  test(
    'a happy drain pages from afterId 0, imports and acks per page',
    () async {
      final c = await start();
      sms.pageSize = 2;
      final future = now + const Duration(minutes: 3).inMilliseconds;
      sms
        ..addPending(_hdfc, _swiggy, received)
        ..addPending('JD-HDFCBK-S', _generic, received + 1)
        ..addPending(_hdfc, _swiggy, future);

      final result = await importer(c).drain();

      expect(sms.fetches, [0, 2]);
      expect(sms.acks, ['7: [1, 2]', '7: [3]']);
      expect(sms.pending, isEmpty);
      expect(
        result,
        const DrainResult(added: 2, toReview: 1, dropped: 0, epoch: 7),
      );
      final stored = await rows();
      expect(stored, hasLength(3));
      for (final (address, body, at) in [
        (_hdfc, _swiggy, received),
        ('JD-HDFCBK-S', _generic, received + 1),
        (_hdfc, _swiggy, future),
      ]) {
        final row = stored.singleWhere((t) => t.occurredAt == at);
        expect(row.origin, TransactionOrigin.sms);
        expect(row.sender, address);
        expect(row.senderKey, 'HDFCBK');
        expect(row.rawBody, body);
        expect(row.createdAt, now);
        expect(row.capturedAt, at < now ? at : now);
        expect(row.sourceHash, capturedSourceHash('HDFCBK', body, at));
        expect(row.status, statusFor(body));
      }
      expect(c.read(smsImportNotifierProvider).draining, isFalse);
      expect(c.read(smsImportNotifierProvider).report?.result, result);
    },
  );

  test('a merchant rule picks the category of a captured message; the '
      'status stays AD-9\'s', () async {
    final c = await start();
    final ids = {
      for (final cat in await c.read(categoryRepositoryProvider).getAll())
        cat.slug: cat.id,
    };
    final parsed = parseSms('HDFCBK', _swiggy, banks)!;
    expect(parsed.categorySlug, 'food');
    await c
        .read(merchantRuleRepositoryProvider)
        .upsert(
          merchantKey: merchantKey(' ${parsed.merchant.toUpperCase()} '),
          merchant: parsed.merchant,
          categoryId: ids['shopping']!,
        );
    sms.addPending(_hdfc, _swiggy, received);

    await importer(c).drain();

    final row = (await rows()).single;
    expect(row.categoryId, ids['shopping']);
    expect(row.status, statusFor(_swiggy));
  });

  test('autoAdd off stores a confident parse as review', () async {
    final c = await start(autoAdd: false);
    sms.addPending(_hdfc, _swiggy, received);
    final result = await importer(c).drain();
    expect(result!.toReview, 1);
    expect(result.added, 0);
    expect((await rows()).single.status, TransactionStatus.review);
  });

  test('-P, invalid and inactive senders are dropped and acked', () async {
    final c = await start();
    sms
      ..addPending('VM-HDFCBK-P', _swiggy, received)
      ..addPending('+919876543210', _swiggy, received)
      ..addPending('AB-NOTABANK-T', _swiggy, received);
    final result = await importer(c).drain();
    expect(sms.acks, ['7: [1, 2, 3]']);
    expect(result!.added + result.toReview, 0);
    expect(await rows(), isEmpty);
  });

  test('a removed sender rule is dropped at drain time', () async {
    final c = await start();
    await c.read(senderRepositoryProvider).remove('HDFCBK');
    sms.addPending(_hdfc, _swiggy, received);
    await importer(c).drain();
    expect(sms.acks, ['7: [1]']);
    expect(await rows(), isEmpty);
  });

  test('unparsed messages and DomainErrors are acked without a row', () async {
    final c = await start();
    repository.domainFailures.add('DOMAIN');
    sms
      ..addPending(_hdfc, 'Your OTP is 123456. Do not share it.', received)
      ..addPending(_hdfc, '$_swiggy DOMAIN', received);
    await importer(c).drain();
    expect(sms.acks, ['7: [1, 2]']);
    expect(await rows(), isEmpty);
  });

  test('a DataError leaves that message pending; the next drain retries '
      'it', () async {
    final c = await start();
    repository.dataFailures.add('FAILS');
    sms
      ..addPending(_hdfc, _swiggy, received)
      ..addPending(_hdfc, '$_swiggy FAILS', received + 1)
      ..addPending(_hdfc, _swiggy, received + 2);
    final first = await importer(c).drain();
    expect(sms.acks, ['7: [1, 3]']);
    expect(first!.added, 2);
    expect(sms.pending.single.id, 2);

    repository.dataFailures.clear();
    final second = await importer(c).drain();
    expect(sms.fetches.last, 0);
    expect(sms.acks.last, '7: [2]');
    expect(second!.added, 1);
    expect(await rows(), hasLength(3));
  });

  test('a page where every write fails ends the drain with no rerun and no '
      'ack', () async {
    final c = await start();
    repository.dataFailures.add('FAILS');
    sms
      ..addPending(_hdfc, '$_swiggy FAILS', received)
      ..addPending(_hdfc, '$_swiggy FAILS', received + 1);
    final gate = sms.fetchGate = Completer<void>();
    final running = importer(c).drain();
    await pumpEventQueue();
    // A tick during the drain records a rerun, which the failing page drops.
    sms.tickController.add(null);
    await pumpEventQueue();
    sms.fetchGate = null;
    gate.complete();
    final result = await running;
    await pumpEventQueue();
    expect(result!.added + result.toReview, 0);
    expect(sms.fetches, [0]);
    expect(sms.acks, isEmpty);
    expect(sms.pending, hasLength(2));
  });

  test('re-capture creates no second row and keeps an ignored row '
      'ignored', () async {
    final c = await start();
    sms.addPending(_hdfc, _swiggy, received);
    await importer(c).drain();
    sms.addPending(_hdfc, _swiggy, received);
    final again = await importer(c).drain();
    expect(again!.added + again.toReview, 0);
    expect(sms.pending, isEmpty);
    final row = (await rows()).single;

    await TransactionRepository(
      db,
      const Uuid(),
    ).setStatus(row.id, TransactionStatus.ignored);
    sms.addPending(_hdfc, _swiggy, received);
    await importer(c).drain();
    final stored = await rows();
    expect(stored, hasLength(1));
    expect(stored.single.status, TransactionStatus.ignored);
  });

  test('a captured message claims an unclaimed paste row and counts in '
      'neither total', () async {
    final c = await start();
    await c
        .read(pasteSmsCommandProvider.notifier)
        .paste(sender: _hdfc, body: _swiggy);
    sms.addPending('JD-HDFCBK-S', _swiggy, received);
    final result = await importer(c).drain();
    expect(result!.added, 0);
    expect(result.toReview, 0);
    expect(sms.acks, ['7: [1]']);
    final row = (await rows()).single;
    expect(row.origin, TransactionOrigin.paste);
    expect(row.capturedAt, received);
    expect(row.sourceHash, capturedSourceHash('HDFCBK', _swiggy, received));
  });

  test('concurrent calls: no second drain, one rerun, the pull awaits the '
      'running result', () async {
    final c = await start();
    sms.addPending(_hdfc, _swiggy, received);
    final gate = sms.fetchGate = Completer<void>();
    final first = importer(c).drain();
    await pumpEventQueue();
    expect(c.read(smsImportNotifierProvider).draining, isTrue);
    sms.tickController.add(null);
    final pull = importer(c).drain(userInitiated: true);
    expect(identical(pull, first), isTrue);
    await pumpEventQueue();
    expect(sms.fetches, [0]);

    sms.fetchGate = null;
    gate.complete();
    final result = await pull;
    expect(result!.added, 1);
    expect(c.read(smsImportNotifierProvider).report!.userInitiated, isTrue);
    await pumpEventQueue();
    // Exactly one rerun.
    expect(sms.fetches, [0, 0]);
    expect(c.read(smsImportNotifierProvider).report!.userInitiated, isFalse);
    expect(c.read(smsImportNotifierProvider).draining, isFalse);
  });

  test(
    'while restoring: null, no channel call; one drain when it ends',
    () async {
      final c = await start();
      sms.addPending(_hdfc, _swiggy, received);
      c.read(restoringProvider.notifier).set(true);
      expect(await importer(c).drain(), isNull);
      expect(await importer(c).drain(), isNull);
      expect(sms.calls, isNot(contains('fetchPending')));

      c.read(restoringProvider.notifier).set(false);
      await pumpEventQueue();
      expect(sms.fetches, [0]);
      expect(await rows(), hasLength(1));
    },
  );

  test('runExclusive waits for a running drain, then a drain while it holds '
      'the lock returns null and reruns when the restore ends', () async {
    final c = await start();
    sms.addPending(_hdfc, _swiggy, received);
    final gate = sms.fetchGate = Completer<void>();
    final running = importer(c).drain();
    await pumpEventQueue();

    final release = Completer<void>();
    var bodyStarted = false;
    final exclusive = importer(c).runExclusive(() async {
      bodyStarted = true;
      await release.future;
      return 42;
    });
    await pumpEventQueue();
    expect(bodyStarted, isFalse);

    sms.fetchGate = null;
    gate.complete();
    await running;
    await pumpEventQueue();
    expect(bodyStarted, isTrue);

    sms.addPending(_hdfc, _swiggy, received + 1);
    sms.calls.clear();
    expect(await importer(c).drain(), isNull);
    expect(sms.calls, isNot(contains('fetchPending')));

    release.complete();
    expect(await exclusive, 42);
    // The restore's end runs the recorded rerun.
    c.read(restoringProvider.notifier).set(true);
    c.read(restoringProvider.notifier).set(false);
    await pumpEventQueue();
    expect(sms.calls, contains('fetchPending'));
    expect(await rows(), hasLength(2));
  });

  test('revocation stops the drain, keeps imported rows and re-derives the '
      'capture state', () async {
    final c = await start();
    sms.pageSize = 1;
    sms
      ..addPending(_hdfc, _swiggy, received)
      ..addPending(_hdfc, _swiggy, received + 1);
    var fetches = 0;
    sms.onFetch = () {
      if (++fetches == 2) {
        sms.errors['fetchPending'] = channelError('fetchPending');
        sms.currentStatus = captureStatus(listenerEnabled: false);
      }
    };
    final result = await importer(c).drain();
    await pumpEventQueue();
    expect(result!.added, 1);
    expect(await rows(), hasLength(1));
    expect(sms.calls.last, 'status');
    expect(
      c.read(smsCaptureAvailableProvider).value,
      const SmsCaptureOff(apiLevel: 34),
    );
    expect(c.read(smsImportNotifierProvider).draining, isFalse);
  });

  test('a restore cleared inside runExclusive drains exactly once after '
      'the release', () async {
    final c = await start();
    sms.addPending(_hdfc, _swiggy, received);
    await importer(c).runExclusive(() async {
      c.read(restoringProvider.notifier).set(true);
      expect(await importer(c).drain(), isNull);
      c.read(restoringProvider.notifier).set(false);
      await pumpEventQueue();
      expect(sms.fetches, isEmpty);
    });
    await pumpEventQueue();
    expect(sms.fetches, [0]);
    expect(await rows(), hasLength(1));
  });

  test('a pull stopped by revocation before importing is not reported as '
      'user-initiated', () async {
    final c = await start();
    sms.errors['fetchPending'] = channelError('fetchPending');
    final result = await importer(c).drain(userInitiated: true);
    expect(result!.added + result.toReview, 0);
    expect(c.read(smsImportNotifierProvider).report!.userInitiated, isFalse);
  });

  test(
    'a DataError reading the sender rules ends the drain without an ack',
    () async {
      final c = await start();
      sms.addPending(_hdfc, _swiggy, received);
      senders.failAll = true;
      final result = await importer(c).drain();
      expect(result, isNotNull);
      expect(result!.added + result.toReview, 0);
      expect(sms.acks, isEmpty);
      expect(sms.pending, hasLength(1));
      expect(c.read(smsImportNotifierProvider).draining, isFalse);
    },
  );

  test('an ack error stops the drain and re-derives', () async {
    final c = await start();
    sms.errors['ack'] = channelError('ack');
    sms.addPending(_hdfc, _swiggy, received);
    final result = await importer(c).drain();
    await pumpEventQueue();
    expect(result!.added, 1);
    expect(sms.calls, containsAllInOrder(['fetchPending', 'ack', 'status']));
  });

  test('dropped and epoch come from the last page; ackDropped swallows '
      'errors', () async {
    final c = await start();
    sms.dropped = 3;
    final result = await importer(c).drain();
    expect(
      result,
      const DrainResult(added: 0, toReview: 0, dropped: 3, epoch: 7),
    );
    await importer(c).ackDropped(7, 3);
    expect(sms.dropped, 0);
    sms.errors['ackDropped'] = channelError('ackDropped');
    await importer(c).ackDropped(7, 1);
  });

  test('a late SMS is judged on capturedAt, so its period is debt', () async {
    // Received on 31 March, drained in mid-April, after March's grace.
    final march = TimeRange(localMs(ist, 2026, 3, 1), localMs(ist, 2026, 4, 1));
    final receivedAt = localMs(ist, 2026, 3, 31, 20);
    clock.now = localMs(ist, 2026, 4, 15, 9);
    expect(clock.now, greaterThan(graceEnd(march, clock)));
    final c = await start();
    sms.addPending(
      _hdfc,
      'Rs.2000.00 debited from A/c XX4521 on 31-03-26 to VPA swiggy@icici. '
      'UPI Ref 628512341111.',
      receivedAt,
    );
    await importer(c).drain();
    final row = (await rows()).single;
    expect(row.status, TransactionStatus.auto);
    expect(row.createdAt, greaterThan(graceEnd(march, clock)));
    expect(gameTime(row), receivedAt);

    final budget = Budget(
      id: 'b',
      categoryId: row.categoryId,
      currency: 'INR',
      carryPenalty: false,
      startedAt: march.startUtcMs,
    );
    final limits = [
      BudgetLimit(
        budgetId: 'b',
        limit: Money(150000, 'INR'),
        effectiveFrom: march.startUtcMs,
        budgetCurrency: 'INR',
      ),
    ];
    PeriodStatus statusOf(List<Transaction> ledger) => periodStatus(
      budget,
      march,
      limits: limits,
      resets: const [],
      ledger: ledger,
      periodStartDay: 1,
      clock: clock,
      nowUtcMs: clock.now,
    );
    expect(statusOf(const []), PeriodStatus.survived);
    expect(statusOf([row]), PeriodStatus.debt);
  });

  group('triggers', () {
    test('a tick drains', () async {
      final c = await start();
      expect(c.read(smsImportNotifierProvider).draining, isFalse);
      sms.addPending(_hdfc, _swiggy, received);
      sms.tickController.add(null);
      await pumpEventQueue();
      expect(sms.fetches, [0]);
      expect(await rows(), hasLength(1));
    });

    test('a tick stream error is swallowed', () async {
      await start();
      sms.tickController.addError(channelError('sms_events'));
      await pumpEventQueue();
      sms.addPending(_hdfc, _swiggy, received);
      sms.tickController.add(null);
      await pumpEventQueue();
      expect(await rows(), hasLength(1));
    });

    test('resume recovers the listener, then drains', () async {
      await start();
      sms.addPending(_hdfc, _swiggy, received);
      pauseAndResume(binding, () {});
      await pumpEventQueue();
      expect(
        sms.calls,
        containsAllInOrder(['recoverListener', 'status', 'fetchPending']),
      );
      expect(await rows(), hasLength(1));
    });

    test('the start drain imports what is pending', () async {
      sms.addPending(_hdfc, _swiggy, received);
      final c = ProviderContainer.test(
        overrides: [
          databaseProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(clock),
          ...fakeSmsChannelOverrides(platform, sms),
        ],
      );
      await c.read(categoryRepositoryProvider).seedIfEmpty();
      await c.read(senderRepositoryProvider).applyRegistry();
      c
          .read(settingsProvider.notifier)
          .adopt(AppSettings(readSms: true, onboardingDone: true));
      c.listen(smsImportNotifierProvider, (_, _) {});
      await pumpEventQueue();
      expect(await rows(), hasLength(1));
      expect(sms.pending, isEmpty);
      expect(c.read(smsImportNotifierProvider).report!.result.added, 1);
    });
  });
}
