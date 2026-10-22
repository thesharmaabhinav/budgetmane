import 'package:budgetmane/data/db/app_database.dart';
import 'package:budgetmane/data/errors/data_error.dart';
import 'package:budgetmane/domain/parsing/model/banks.dart';
import 'package:budgetmane/domain/parsing/model/sender_rule.dart';
import 'package:budgetmane/state/categories/categories_provider.dart';
import 'package:budgetmane/state/clock_provider.dart';
import 'package:budgetmane/state/database_provider.dart';
import 'package:budgetmane/state/sms/paste_sms_command.dart';
import 'package:budgetmane/state/sms/sender_repository_provider.dart';
import 'package:budgetmane/state/sms/senders_provider.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../data/repositories/sender_repository_test.dart'
    show failSenderWrites;
import '../../support/fixed_clock.dart';
import '../../support/test_database.dart';

/// A UPI debit to Swiggy.
const _body =
    'Rs.250.00 debited from A/c XX4521 on 12-10-26 to VPA swiggy@icici. '
    'UPI Ref 628512341111.';

/// The registry banks these tests seed.
final _registry = [
  for (final b in banks)
    if (const {'hdfc', 'axis', 'sbi'}.contains(b.bankId)) b,
];

String _name(String bankId) =>
    banks.singleWhere((b) => b.bankId == bankId).name;

void main() {
  const now = 1760000000000;
  late AppDatabase db;
  late ProviderContainer container;

  setUp(() {
    db = openTestDatabase();
    container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        clockProvider.overrideWithValue(FixedClock(now)),
      ],
    );
  });

  tearDown(() async {
    container.dispose();
    await db.close();
  });

  Future<void> applyRegistry() =>
      container.read(senderRepositoryProvider).applyRegistry(_registry);

  Future<SendersView> view() async {
    final sub = container.listen(sendersProvider, (_, _) {});
    addTearDown(sub.close);
    return container.read(sendersProvider.future);
  }

  /// The next view after [sendersProvider] re-emits.
  Future<SendersView> nextView() async {
    final sub = container.listen(sendersProvider, (_, _) {});
    addTearDown(sub.close);
    await pumpEventQueue();
    return container.read(sendersProvider.future);
  }

  List<String> keys(List<SenderListItem> items) => [
    for (final i in items) i.rule.senderKey,
  ];

  SendersCommand command() => container.read(sendersCommandProvider.notifier);

  Future<SenderRule> rule(String key) async =>
      (await container.read(senderRepositoryProvider).all()).singleWhere(
        (r) => r.senderKey == key,
      );

  group('sendersProvider', () {
    test('groups active rules: seeded by bank name then key, user by key, '
        'with bank names', () async {
      await applyRegistry();
      await command().add('VM-ZZTOP-S');
      await command().add('ABCDEF');
      final v = await view();

      final expectedSeeded = [
        for (final id in ['axis', 'hdfc', 'sbi'])
          ...([
            for (final b in _registry)
              if (b.bankId == id) ...b.senderKeys,
          ]..sort()),
      ];
      expect(keys(v.seeded), expectedSeeded);
      for (final item in v.seeded) {
        expect(item.rule.origin, SenderRuleOrigin.registry);
        expect(item.bankName, _name(item.rule.bankId!));
      }
      expect(keys(v.user), ['ABCDEF', 'ZZTOP']);
      expect([for (final i in v.user) i.bankName], [null, null]);
    });

    test('seeded rules sort by bank name, not bankId or key', () async {
      // Punjab & Sind Bank (psb, PSBANK) names before Punjab National Bank
      // (pnb, PNBCCD and PNBSMS), though its bankId and key sort after.
      await container.read(senderRepositoryProvider).applyRegistry([
        for (final b in banks)
          if (const {'pnb', 'psb'}.contains(b.bankId)) b,
      ]);
      final v = await view();
      expect(keys(v.seeded), ['PSBANK', 'PNBCCD', 'PNBSMS']);
    });

    test('a user-added registry key carries its bank name', () async {
      await command().add('VM-HDFCBK-T');
      final v = await view();
      expect(v.seeded, isEmpty);
      expect(keys(v.user), ['HDFCBK']);
      expect(v.user.single.bankName, _name('hdfc'));
    });

    test('seeded rules with no known bank sort last', () async {
      await applyRegistry();
      await db
          .into(db.senderRules)
          .insert(
            SenderRulesCompanion.insert(
              senderKey: 'AAAAAA',
              origin: SenderRuleOrigin.registry.name,
            ),
          );
      await db
          .into(db.senderRules)
          .insert(
            SenderRulesCompanion.insert(
              senderKey: 'AAAAAB',
              bankId: const Value('gone'),
              origin: SenderRuleOrigin.registry.name,
            ),
          );
      final v = await view();
      expect(keys(v.seeded).sublist(v.seeded.length - 2), ['AAAAAA', 'AAAAAB']);
      expect(v.seeded.last.bankName, isNull);
      expect(v.seeded[v.seeded.length - 3].bankName, isNotNull);
    });

    test('disabled rules are never included', () async {
      await applyRegistry();
      await command().add('ABCDEF');
      await command().remove('HDFCBK');
      await command().remove('ABCDEF');
      final v = await view();
      expect(keys(v.seeded), isNot(contains('HDFCBK')));
      expect(v.user, isEmpty);
    });

    test('is empty with no active rules', () async {
      final v = await view();
      expect(v.seeded, isEmpty);
      expect(v.user, isEmpty);
    });

    test('re-emits after a write', () async {
      await applyRegistry();
      expect(keys((await view()).seeded), contains('HDFCBK'));
      await command().remove('HDFCBK');
      expect(keys((await nextView()).seeded), isNot(contains('HDFCBK')));
    });
  });

  group('SendersCommand.add', () {
    test('a new sender is added as a user rule', () async {
      expect(await command().add('VM-ABCDEF-S'), (
        outcome: SenderAddOutcome.added,
        senderKey: 'ABCDEF',
      ));
      final r = await rule('ABCDEF');
      expect(r.origin, SenderRuleOrigin.user);
      expect(r.isActive, isTrue);
    });

    test('a removed registry key is re-enabled', () async {
      await applyRegistry();
      await command().remove('HDFCBK');
      expect(await command().add('JD-HDFCBK-S'), (
        outcome: SenderAddOutcome.reEnabled,
        senderKey: 'HDFCBK',
      ));
      final r = await rule('HDFCBK');
      expect(r.isActive, isTrue);
      expect(r.origin, SenderRuleOrigin.registry);
      expect(keys((await view()).seeded), contains('HDFCBK'));
    });

    test('a removed user sender is re-enabled and stays a user rule', () async {
      await command().add('ABCDEF');
      await command().remove('ABCDEF');
      expect(await command().add('VM-ABCDEF-S'), (
        outcome: SenderAddOutcome.reEnabled,
        senderKey: 'ABCDEF',
      ));
      final r = await rule('ABCDEF');
      expect(r.isActive, isTrue);
      expect(r.origin, SenderRuleOrigin.user);
      final v = await view();
      expect(keys(v.user), ['ABCDEF']);
      expect(keys(v.seeded), isNot(contains('ABCDEF')));
    });

    test('an active sender is already added', () async {
      await applyRegistry();
      final before = await container.read(senderRepositoryProvider).all();
      expect(await command().add('HDFCBK'), (
        outcome: SenderAddOutcome.alreadyAdded,
        senderKey: 'HDFCBK',
      ));
      expect(await container.read(senderRepositoryProvider).all(), before);
    });

    for (final raw in ['+919876543210', '', 'AB']) {
      test('"$raw" is invalid and stores nothing', () async {
        expect(await command().add(raw), (
          outcome: SenderAddOutcome.invalid,
          senderKey: null,
        ));
        expect(await container.read(senderRepositoryProvider).all(), isEmpty);
      });
    }

    test('a storage failure is a DataError', () async {
      await failSenderWrites(db);
      await expectLater(command().add('ABCDEF'), throwsA(isA<DataError>()));
      expect(await container.read(senderRepositoryProvider).all(), isEmpty);
    });
  });

  group('SendersCommand.remove', () {
    test('sets disabledAt, and applyRegistry never brings it back', () async {
      await applyRegistry();
      await command().remove('HDFCBK');
      expect((await rule('HDFCBK')).disabledAt, now);
      await applyRegistry();
      // The full registry, as at app start, also owns HDFCBK.
      await container.read(senderRepositoryProvider).applyRegistry();
      expect((await rule('HDFCBK')).disabledAt, now);
      expect(keys((await view()).seeded), isNot(contains('HDFCBK')));
    });

    test('removes a stored key exactly, even when it re-normalizes to '
        'another key', () async {
      await applyRegistry();
      expect(await command().add('VM-AB-HDFCBK'), (
        outcome: SenderAddOutcome.added,
        senderKey: 'AB-HDFCBK',
      ));
      await command().remove('AB-HDFCBK');
      expect((await rule('AB-HDFCBK')).disabledAt, now);
      expect((await rule('HDFCBK')).isActive, isTrue);
    });

    test('leaves review transactions from the sender unchanged', () async {
      await container.read(categoryRepositoryProvider).seedIfEmpty();
      await applyRegistry();
      expect(
        await container
            .read(pasteSmsCommandProvider.notifier)
            .paste(sender: 'VM-HDFCBK-T', body: _body),
        PasteOutcome.added,
      );
      final before = (await db.select(db.transactions).get()).single;
      expect(before.status, 'review');
      expect(before.senderKey, 'HDFCBK');
      await command().remove('HDFCBK');
      final after = (await db.select(db.transactions).get()).single;
      expect(after, before);
    });

    test('a storage failure is a DataError and changes nothing', () async {
      await applyRegistry();
      await failSenderWrites(db);
      await expectLater(command().remove('HDFCBK'), throwsA(isA<DataError>()));
      expect((await rule('HDFCBK')).isActive, isTrue);
    });
  });
}
