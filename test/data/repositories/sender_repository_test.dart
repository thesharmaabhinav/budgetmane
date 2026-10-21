import 'dart:io';

import 'package:budgetmane/data/db/app_database.dart';
import 'package:budgetmane/data/errors/data_error.dart';
import 'package:budgetmane/data/errors/sender_errors.dart';
import 'package:budgetmane/data/repositories/sender_repository.dart';
import 'package:budgetmane/domain/errors/model/sender_errors.dart';
import 'package:budgetmane/domain/parsing/model/bank.dart';
import 'package:budgetmane/domain/parsing/model/banks.dart';
import 'package:budgetmane/domain/parsing/model/sender_rule.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fixed_clock.dart';
import '../../support/test_database.dart';

/// Makes every insert, update and delete on `sender_rules` fail. Fault
/// injection on the in-memory test database only.
Future<void> failSenderWrites(AppDatabase db) async {
  for (final op in const ['INSERT', 'UPDATE', 'DELETE']) {
    await db.customStatement(
      'CREATE TEMP TRIGGER fail_sender_rules_$op BEFORE $op ON sender_rules '
      "BEGIN SELECT RAISE(ABORT, 'write refused'); END;",
    );
  }
}

Matcher dataErrorOf<T>() =>
    throwsA(isA<DataError>().having((e) => e.cause, 'cause', isA<T>()));

void main() {
  late AppDatabase db;
  late MutableClock clock;
  late SenderRepository repository;

  setUp(() {
    db = openTestDatabase();
    clock = MutableClock(1000);
    repository = SenderRepository(db, clock);
  });
  tearDown(() => db.close());

  Future<SenderRule> rule(String key) async =>
      (await repository.all()).singleWhere((r) => r.senderKey == key);

  final owner = {
    for (final b in banks)
      for (final k in b.senderKeys) k: b.bankId,
  };

  group('applyRegistry', () {
    test('first start inserts one registry rule per key', () async {
      expect(await repository.applyRegistry(), owner.length);
      final rules = await repository.all();
      expect(rules, hasLength(owner.length));
      for (final r in rules) {
        expect(r.origin, SenderRuleOrigin.registry);
        expect(r.isActive, isTrue);
        expect(r.bankId, owner[r.senderKey], reason: r.senderKey);
      }
      final keys = [for (final r in rules) r.senderKey];
      expect(keys, [...keys]..sort());
    });

    test('a restart inserts nothing and changes nothing', () async {
      await repository.applyRegistry();
      final before = await repository.all();
      expect(await repository.applyRegistry(), 0);
      expect(await repository.all(), before);
    });

    test('a removed key stays disabled with its first time', () async {
      await repository.applyRegistry();
      await repository.remove('HDFCBK');
      clock.now = 5000;
      expect(await repository.applyRegistry(), 0);
      final hdfc = await rule('HDFCBK');
      expect(hdfc.disabledAt, 1000);
      expect(hdfc.origin, SenderRuleOrigin.registry);
    });

    test('a grown registry inserts only the new key', () async {
      await repository.applyRegistry();
      final grown = [
        ...banks,
        const Bank(
          bankId: 'newbank',
          name: 'New Bank',
          sector: BankSector.privateSector,
          senderKeys: ['NEWBK1'],
          coverage: BankCoverage.generic,
          formats: [],
        ),
      ];
      expect(await repository.applyRegistry(grown), 1);
      expect(
        await rule('NEWBK1'),
        const SenderRule(
          senderKey: 'NEWBK1',
          bankId: 'newbank',
          origin: SenderRuleOrigin.registry,
        ),
      );
      expect(await repository.all(), hasLength(owner.length + 1));
    });
  });

  group('remove', () {
    setUp(() => repository.applyRegistry());

    test('sets disabledAt to now', () async {
      await repository.remove('HDFCBK');
      expect((await rule('HDFCBK')).disabledAt, 1000);
    });

    test('twice keeps the first disabledAt', () async {
      await repository.remove('HDFCBK');
      clock.now = 2000;
      await repository.remove('HDFCBK');
      expect((await rule('HDFCBK')).disabledAt, 1000);
    });

    test('a raw header finds its normalized rule', () async {
      await repository.remove('JD-HDFCBK-S');
      expect((await rule('HDFCBK')).disabledAt, 1000);
    });

    test('an unknown key throws SenderRuleNotFound', () async {
      await expectLater(
        repository.remove('NOPE01'),
        dataErrorOf<SenderRuleNotFound>(),
      );
    });
  });

  group('addUser', () {
    test('a new sender is added as a user rule', () async {
      await repository.applyRegistry();
      expect(await repository.addUser(' vm-mybank-t '), AddSenderResult.added);
      expect(
        await rule('MYBANK'),
        const SenderRule(senderKey: 'MYBANK', origin: SenderRuleOrigin.user),
      );
    });

    test('a registry key with no rule takes its bankId', () async {
      expect(await repository.addUser('JD-HDFCBK-S'), AddSenderResult.added);
      final hdfc = await rule('HDFCBK');
      expect(hdfc.origin, SenderRuleOrigin.user);
      expect(hdfc.bankId, 'hdfc');
      // applyRegistry leaves the user rule alone.
      await repository.applyRegistry();
      expect(await rule('HDFCBK'), hdfc);
    });

    test('an active key is already added and nothing is written', () async {
      await repository.applyRegistry();
      final before = await repository.all();
      await failSenderWrites(db);
      expect(
        await repository.addUser('JD-HDFCBK-S'),
        AddSenderResult.alreadyAdded,
      );
      expect(await repository.all(), before);
    });

    test('a removed rule is re-enabled with its origin kept', () async {
      await repository.applyRegistry();
      await repository.remove('HDFCBK');
      expect(await repository.addUser('HDFCBK'), AddSenderResult.reEnabled);
      final hdfc = await rule('HDFCBK');
      expect(hdfc.isActive, isTrue);
      expect(hdfc.origin, SenderRuleOrigin.registry);
      expect(hdfc.bankId, 'hdfc');
    });

    test('a raw header re-enables its removed rule', () async {
      await repository.applyRegistry();
      await repository.remove('HDFCBK');
      expect(
        await repository.addUser('VM-HDFCBK-T'),
        AddSenderResult.reEnabled,
      );
      expect((await rule('HDFCBK')).isActive, isTrue);
    });

    test('a removed user rule is re-enabled as a user rule', () async {
      await repository.addUser('MYBANK');
      await repository.remove('MYBANK');
      expect(await repository.addUser('MYBANK'), AddSenderResult.reEnabled);
      expect(
        await rule('MYBANK'),
        const SenderRule(senderKey: 'MYBANK', origin: SenderRuleOrigin.user),
      );
    });

    for (final raw in const ['+919876543210', '', '   ']) {
      test('"$raw" throws InvalidSenderError and writes nothing', () async {
        await expectLater(
          repository.addUser(raw),
          throwsA(
            isA<InvalidSenderError>().having((e) => e.rawSender, 'raw', raw),
          ),
        );
        expect(await repository.all(), isEmpty);
      });
    }
  });

  test('watchAll emits sorted rules after each write', () async {
    final emissions = <List<SenderRule>>[];
    final sub = repository.watchAll().listen(emissions.add);
    addTearDown(sub.cancel);
    await pumpEventQueue();
    expect(emissions.last, isEmpty);
    await repository.addUser('ZZBANK');
    await repository.addUser('MYBANK');
    await pumpEventQueue();
    expect(emissions.last.map((r) => r.senderKey), ['MYBANK', 'ZZBANK']);
    final count = emissions.length;
    await repository.remove('ZZBANK');
    await pumpEventQueue();
    expect(emissions, hasLength(greaterThan(count)));
    expect(emissions.last.last.disabledAt, 1000);
  });

  test('watchAll reports a storage failure as a DataError', () async {
    // Fault injection on the throwaway in-memory test database only.
    await db.customStatement('DROP TABLE sender_rules');
    await expectLater(repository.watchAll().first, throwsA(isA<DataError>()));
  });

  group('a storage failure', () {
    test('in applyRegistry is a DataError and writes nothing', () async {
      await failSenderWrites(db);
      await expectLater(repository.applyRegistry(), throwsA(isA<DataError>()));
      expect(await repository.all(), isEmpty);
    });

    test('in remove is a DataError and changes nothing', () async {
      await repository.applyRegistry();
      final before = await repository.all();
      await failSenderWrites(db);
      await expectLater(repository.remove('HDFCBK'), throwsA(isA<DataError>()));
      expect(await repository.all(), before);
    });

    test('in addUser is a DataError and writes nothing', () async {
      await failSenderWrites(db);
      await expectLater(
        repository.addUser('MYBANK'),
        throwsA(isA<DataError>()),
      );
      expect(await repository.all(), isEmpty);
    });
  });

  test('only sender_repository.dart writes senderRules', () {
    // Database- or batch-first (`into(db.senderRules)`,
    // `batch.insert(db.senderRules, …)`), table-first
    // (`db.senderRules.insertOne(…)`) and any manager on the table.
    final write = RegExp(
      r'\b(?:into|update|delete|insert|insertAll|insertAllOnConflictUpdate|'
      r'insertOnConflictUpdate|replace|replaceAll|deleteWhere|deleteAll)'
      r'\s*\(\s*[\w.]*senderRules\b'
      r'|\bsenderRules\s*\.\s*(?:insert\w*|update|delete\w*|replace\w*)\b'
      r'|\bmanagers\s*\.\s*senderRules\b',
    );
    for (final shape in const [
      'db.into(db.senderRules)',
      'db.update(db.senderRules)',
      'db.delete(db.senderRules)',
      'batch.insert(db.senderRules, row)',
      'batch.insertAll(db.senderRules, rows)',
      'batch.deleteWhere(db.senderRules, (r) => r)',
      'db.senderRules.insertOne(row)',
      'db.senderRules.insert(row)',
      'db.senderRules.deleteAll()',
      'db.senderRules.update()',
      'db.senderRules.delete()',
      'db.managers.senderRules.create((o) => o())',
    ]) {
      expect(write.hasMatch(shape), isTrue, reason: shape);
    }
    expect(write.hasMatch('db.select(db.senderRules)'), isFalse);
    final rawSql = RegExp(
      r'\b(?:INSERT|UPDATE|DELETE|REPLACE)\b[^;]*\bsender_rules\b',
      caseSensitive: false,
    );
    const writer = 'lib/data/repositories/sender_repository.dart';
    final offenders = <String>[];
    for (final entity in Directory('lib').listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final path = entity.path.replaceAll('\\', '/');
      if (path.endsWith('.g.dart') ||
          path.endsWith('.steps.dart') ||
          path == writer) {
        continue;
      }
      final source = entity.readAsStringSync();
      if (write.hasMatch(source) || rawSql.hasMatch(source)) {
        offenders.add(path);
      }
    }
    expect(offenders, isEmpty);
    // The scan recognises the real writer's calls.
    expect(write.hasMatch(File(writer).readAsStringSync()), isTrue);
  });
}
