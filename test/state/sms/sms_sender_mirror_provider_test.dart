import 'package:budgetmane/data/db/app_database.dart';
import 'package:budgetmane/data/errors/data_error.dart';
import 'package:budgetmane/data/repositories/category_repository.dart';
import 'package:budgetmane/data/repositories/sender_repository.dart';
import 'package:budgetmane/data/repositories/transaction_repository.dart';
import 'package:budgetmane/domain/parsing/model/banks.dart';
import 'package:budgetmane/domain/parsing/model/sender_rule.dart';
import 'package:budgetmane/domain/settings/model/app_settings.dart';
import 'package:budgetmane/state/clock_provider.dart';
import 'package:budgetmane/state/database_provider.dart';
import 'package:budgetmane/state/settings/settings_provider.dart';
import 'package:budgetmane/state/sms/sender_repository_provider.dart';
import 'package:budgetmane/state/sms/sms_import_notifier.dart';
import 'package:budgetmane/state/sms/sms_sender_mirror_provider.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:uuid/uuid.dart';

import '../../support/fake_sms_channels.dart';
import '../../support/fixed_clock.dart';
import '../../support/test_database.dart';

/// A UPI debit to Swiggy in HDFC's format.
const _swiggy =
    'Rs.250.00 debited from A/c XX4521 on 12-10-26 to VPA swiggy@icici. '
    'UPI Ref 628512341111.';

/// A [SenderRepository] whose `watchAll()` fails.
class _FailingWatchRepository extends SenderRepository {
  _FailingWatchRepository(super.db, super.clock);

  @override
  Stream<List<SenderRule>> watchAll() =>
      Stream.error(DataError(StateError('read refused')));
}

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();

  // 2026-10-18 14:35 IST.
  final now = localMs(ist, 2026, 10, 18, 14, 35);
  final clock = FixedClock(now, offsetAt: fixedZone(ist));

  /// Every active registry key, as `applyRegistry` seeds them.
  final registryKeys = {for (final bank in banks) ...bank.senderKeys};

  late AppDatabase db;
  late FakePlatformChannel platform;
  late FakeSmsChannel sms;

  setUp(() async {
    db = openTestDatabase();
    platform = FakePlatformChannel();
    sms = FakeSmsChannel();
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await SenderRepository(db, clock).applyRegistry();
  });
  tearDown(() => db.close());

  /// A container like `bootstrap`'s, over [database] (the default: [db]).
  /// The settings are adopted before the mirror and the importer are
  /// listened.
  ProviderContainer start({
    bool readSms = true,
    bool onboarded = true,
    AppDatabase Function()? database,
    List<Override> extra = const [],
  }) {
    final c = ProviderContainer.test(
      overrides: [
        databaseProvider.overrideWith((ref) => (database ?? () => db)()),
        clockProvider.overrideWithValue(clock),
        ...extra,
        ...fakeSmsChannelOverrides(platform, sms),
      ],
    );
    c
        .read(settingsProvider.notifier)
        .adopt(AppSettings(readSms: readSms, onboardingDone: onboarded));
    c
      ..listen(smsSenderMirrorProvider, (_, _) {})
      ..listen(smsImportNotifierProvider, (_, _) {});
    return c;
  }

  test('cold start: the first push is the loaded keys, pending messages '
      'survive and then import', () async {
    await CategoryRepository(db, const Uuid()).seedIfEmpty();
    sms.addPending('VM-HDFCBK-T', _swiggy, now - 1000);

    final c = start();
    // Nothing has loaded yet, so nothing has been pushed.
    expect(sms.pushes, isEmpty);
    await c.read(smsSenderMirrorProvider.notifier).firstPush;
    expect(sms.pushes.first, registryKeys);
    expect(sms.pushes.first, contains('HDFCBK'));

    await pumpEventQueue();
    expect(sms.pushes, everyElement(isNotEmpty));
    expect(sms.calls, isNot(contains('clearPending')));
    // The first push lands before the start drain's first fetch.
    expect(sms.order, contains('fetchPending'));
    expect(
      sms.order.indexOf('setSenderKeys'),
      lessThan(sms.order.indexOf('fetchPending')),
    );
    expect(sms.pending, isEmpty);
    expect(
      await TransactionRepository(db, const Uuid()).watchAll().first,
      hasLength(1),
    );
  });

  test('readSms off pushes an empty set and the drain makes no call', () async {
    sms.addPending('VM-HDFCBK-T', _swiggy, now - 1000);
    final c = start(readSms: false);
    await c.read(smsSenderMirrorProvider.notifier).firstPush;
    await pumpEventQueue();
    expect(sms.pushes, [<String>{}]);
    expect(await c.read(smsImportNotifierProvider.notifier).drain(), isNull);
    expect(sms.calls, isNot(contains('fetchPending')));
    expect(sms.pending, hasLength(1));
  });

  test('before onboarding is done it pushes an empty set', () async {
    final c = start(onboarded: false);
    await c.read(smsSenderMirrorProvider.notifier).firstPush;
    await pumpEventQueue();
    expect(sms.pushes, [<String>{}]);
  });

  test('turning readSms on pushes the keys', () async {
    final c = start(readSms: false);
    await pumpEventQueue();
    c
        .read(settingsProvider.notifier)
        .adopt(AppSettings(readSms: true, onboardingDone: true));
    await pumpEventQueue();
    expect(sms.pushes, [<String>{}, registryKeys]);
  });

  test('invalidating the database pushes the loaded keys again', () async {
    final restored = openTestDatabase();
    addTearDown(restored.close);
    await SenderRepository(restored, clock).applyRegistry();
    await SenderRepository(restored, clock).remove('HDFCBK');
    var opens = 0;
    final c = start(database: () => opens++ == 0 ? db : restored);
    await pumpEventQueue();
    expect(sms.pushes, [registryKeys]);

    c.invalidate(databaseProvider);
    await pumpEventQueue();
    expect(sms.pushes, hasLength(2));
    expect(sms.pushes.last, registryKeys.difference({'HDFCBK'}));
  });

  test('removing a rule pushes the keys without it; its pending message is '
      'dropped and acked', () async {
    await CategoryRepository(db, const Uuid()).seedIfEmpty();
    final c = start();
    await pumpEventQueue();
    sms.addPending('VM-HDFCBK-T', _swiggy, now - 1000);

    await c.read(senderRepositoryProvider).remove('HDFCBK');
    await pumpEventQueue();
    expect(sms.pushes.last, registryKeys.difference({'HDFCBK'}));

    await c.read(smsImportNotifierProvider.notifier).drain();
    expect(sms.acks, ['7: [1]']);
    expect(
      await TransactionRepository(db, const Uuid()).watchAll().first,
      isEmpty,
    );
  });

  test('sender keys that fail to load push nothing; firstPush still '
      'completes', () async {
    final c = start(
      extra: [
        senderRepositoryProvider.overrideWithValue(
          _FailingWatchRepository(db, clock),
        ),
      ],
    );
    await c.read(smsSenderMirrorProvider.notifier).firstPush;
    await pumpEventQueue();
    expect(sms.pushes, isEmpty);
  });

  test(
    'a flavor without notify never pushes; firstPush still completes',
    () async {
      platform.hasNotifyFlag = false;
      final c = start();
      await c.read(smsSenderMirrorProvider.notifier).firstPush;
      await pumpEventQueue();
      expect(sms.pushes, isEmpty);
      expect(sms.calls, isEmpty);
    },
  );

  test(
    'a failing flavor flag never pushes; firstPush still completes',
    () async {
      platform.error = channelError('hasNotify');
      final c = start();
      await c.read(smsSenderMirrorProvider.notifier).firstPush;
      expect(sms.pushes, isEmpty);
    },
  );

  test('a push error is swallowed and later emissions still push', () async {
    sms.errors['setSenderKeys'] = channelError('setSenderKeys');
    final c = start();
    await c.read(smsSenderMirrorProvider.notifier).firstPush;
    expect(sms.pushes, [registryKeys]);

    sms.errors.remove('setSenderKeys');
    await c.read(senderRepositoryProvider).addUser('AB-MYBANK');
    await pumpEventQueue();
    expect(sms.pushes.last, {...registryKeys, 'MYBANK'});
  });
}
