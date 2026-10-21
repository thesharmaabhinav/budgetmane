import 'dart:io';

import 'package:budgetmane/domain/ledger/model/transaction_direction.dart';
import 'package:budgetmane/domain/parsing/model/bank.dart';
import 'package:budgetmane/domain/parsing/model/banks.dart';
import 'package:budgetmane/domain/parsing/model/format_row.dart';
import 'package:budgetmane/domain/parsing/rules/sender.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yaml/yaml.dart';

/// The registry source, whose header records `// Entries: N` (AD-9).
const String registryPath = 'lib/domain/parsing/model/banks.dart';

/// Where a `verified` bank's fixtures live: `<dir>/<bankId>.yaml`.
const String fixtureDir = 'test/fixtures/sms';

final RegExp _bankIdPattern = RegExp(r'^[a-z][a-z0-9_]*$');
final RegExp _entriesLine = RegExp(r'^// Entries: (\d+)$', multiLine: true);

/// Sender keys declared more than once, mapped to the bankIds declaring them
/// (a bank listing a key twice appears twice).
Map<String, List<String>> duplicateSenderKeys(List<Bank> banks) {
  final owners = <String, List<String>>{};
  for (final bank in banks) {
    for (final key in bank.senderKeys) {
      owners.putIfAbsent(key, () => []).add(bank.bankId);
    }
  }
  return {
    for (final entry in owners.entries)
      if (entry.value.length > 1) entry.key: entry.value,
  };
}

/// `bankId: key` for every sender key that is not already normalized.
List<String> invalidSenderKeys(List<Bank> banks) => [
  for (final bank in banks)
    for (final key in bank.senderKeys)
      if (normalizeSender(key) != key) '${bank.bankId}: $key',
];

/// What is wrong with [row]: a confidence outside 0–1, a pattern that does
/// not compile, or a group index outside the pattern's groups.
List<String> formatRowProblems(FormatRow row) {
  final problems = <String>[];
  if (!(row.confidence >= 0 && row.confidence <= 1)) {
    problems.add('confidence ${row.confidence} is not within 0-1');
  }
  try {
    // Exactly how the parser compiles it (see FormatRow.pattern).
    RegExp(row.pattern, caseSensitive: false);
  } on FormatException catch (e) {
    problems.add('pattern does not compile: ${e.message}');
    return problems;
  }
  // The pattern compiles on its own, so wrapping it is safe; the empty
  // alternative always matches, which exposes the group count.
  final groupCount = RegExp(
    '(?:${row.pattern})|',
    caseSensitive: false,
  ).firstMatch('')!.groupCount;
  final groups = {
    'amountGroup': row.amountGroup,
    'merchantGroup': row.merchantGroup,
    'currencyGroup': row.currencyGroup,
    'accountGroup': row.accountGroup,
    'referenceGroup': row.referenceGroup,
  };
  for (final MapEntry(:key, :value) in groups.entries) {
    if (value != null && (value < 1 || value > groupCount)) {
      problems.add('$key $value is outside 1-$groupCount');
    }
  }
  return problems;
}

/// What stops [bank] being `verified`, given its fixture file's contents
/// ([fixtureYaml], null when the file is missing). Empty for a `generic`
/// bank.
List<String> coverageProblems(Bank bank, String? fixtureYaml) {
  if (bank.coverage != BankCoverage.verified) return const [];
  final id = bank.bankId;
  final path = '$fixtureDir/$id.yaml';
  if (fixtureYaml == null) return ['$id: verified but $path is missing'];

  final Object? doc;
  try {
    doc = loadYaml(fixtureYaml);
  } on YamlException catch (e) {
    return ['$id: $path is not valid YAML: ${e.message}'];
  }
  if (doc is! YamlMap) return ['$id: $path is not a YAML map'];

  final problems = <String>[];
  if (bank.senderKeys.isEmpty) {
    problems.add('$id: verified but has no sender keys');
  }
  if (doc['bankId'] != id) {
    problems.add('$id: bankId is ${doc['bankId']}, expected $id');
  }

  final suffixes = <String>[];
  final rawSuffixes = doc['suffixes'];
  if (rawSuffixes is! YamlList ||
      rawSuffixes.isEmpty ||
      rawSuffixes.any((s) => s != 'T' && s != 'S')) {
    problems.add('$id: suffixes must be a non-empty subset of [T, S]');
  } else {
    suffixes.addAll(rawSuffixes.cast<String>());
  }

  final rawCases = doc['cases'];
  if (rawCases is! YamlList) {
    problems.add('$id: cases must be a list');
    return problems;
  }

  final directions = <String>{};
  final senders = <String>[];
  for (final (i, c) in rawCases.indexed) {
    final at = '$id: case $i';
    if (c is! YamlMap) {
      problems.add('$at is not a map');
      continue;
    }
    final sender = c['sender'];
    if (sender is! String || sender.trim().isEmpty) {
      problems.add('$at: sender must be a non-empty string');
    } else {
      final upper = sender.trim().toUpperCase();
      senders.add(upper);
      final key = normalizeSender(sender);
      if (key == null || !bank.senderKeys.contains(key)) {
        problems.add('$at: sender $sender is not one of the bank\'s keys');
      }
      if (suffixes.isNotEmpty && !suffixes.any((s) => upper.endsWith('-$s'))) {
        problems.add('$at: sender $sender has no declared suffix');
      }
    }
    final body = c['body'];
    if (body is! String || body.trim().isEmpty) {
      problems.add('$at: body must be a non-empty string');
    }
    final amount = c['amountMinor'];
    if (amount is! int || amount <= 0) {
      problems.add('$at: amountMinor must be an int > 0');
    }
    final currency = c['currency'];
    if (currency is! String || currency.trim().isEmpty) {
      problems.add('$at: currency must be a non-empty string');
    }
    final direction = c['direction'];
    if (direction == 'debit' || direction == 'credit') {
      directions.add(direction as String);
    } else {
      problems.add('$at: direction must be debit or credit');
    }
    final band = c['band'];
    if (band != 'auto' && band != 'review') {
      problems.add('$at: band must be auto or review');
    }
  }

  for (final direction in TransactionDirection.values) {
    if (!directions.contains(direction.name)) {
      problems.add('$id: needs at least one ${direction.name} case');
    }
  }
  for (final suffix in suffixes) {
    if (!senders.any((s) => s.endsWith('-$suffix'))) {
      problems.add('$id: no case with a -$suffix sender');
    }
  }
  return problems;
}

Bank _bank(
  String id, {
  List<String> keys = const [],
  BankCoverage coverage = BankCoverage.generic,
  List<FormatRow> formats = const [],
}) => Bank(
  bankId: id,
  name: id,
  sector: BankSector.privateSector,
  senderKeys: keys,
  coverage: coverage,
  formats: formats,
);

String _case({
  String sender = 'VM-TESTBK-T',
  Object amountMinor = 12345,
  String direction = 'debit',
  String band = 'auto',
}) =>
    '''
  - sender: $sender
    body: Rs.123.45 debited from A/c XX1234
    amountMinor: $amountMinor
    currency: INR
    direction: $direction
    band: $band
''';

String _fixture(String suffixes, List<String> cases) =>
    'bankId: test\nsuffixes: $suffixes\ncases:\n${cases.join()}';

void main() {
  group('duplicateSenderKeys', () {
    test('reports a shared key with both bankIds', () {
      expect(
        duplicateSenderKeys([
          _bank('a', keys: ['HDFCBK', 'AAAAAA']),
          _bank('b', keys: ['HDFCBK']),
        ]),
        {
          'HDFCBK': ['a', 'b'],
        },
      );
    });

    test('is empty when every key is unique', () {
      expect(
        duplicateSenderKeys([
          _bank('a', keys: ['AAAAAA']),
          _bank('b', keys: ['BBBBBB']),
        ]),
        isEmpty,
      );
    });
  });

  group('invalidSenderKeys', () {
    test('reports raw and lowercase headers', () {
      expect(
        invalidSenderKeys([
          _bank('a', keys: ['VM-HDFCBK-T', 'hdfcbk', 'HDFCBK']),
        ]),
        ['a: VM-HDFCBK-T', 'a: hdfcbk'],
      );
    });
  });

  group('formatRowProblems', () {
    const ok = FormatRow(
      pattern: r'Rs\.?([\d,.]+) debited at (\w+)',
      direction: TransactionDirection.debit,
      amountGroup: 1,
      merchantGroup: 2,
      confidence: 0.9,
    );

    test('accepts a valid row', () {
      expect(formatRowProblems(ok), isEmpty);
    });

    test('reports a confidence above 1', () {
      expect(
        formatRowProblems(
          const FormatRow(
            pattern: r'Rs ([\d.]+)',
            direction: TransactionDirection.debit,
            amountGroup: 1,
            confidence: 1.2,
          ),
        ),
        [contains('confidence')],
      );
    });

    test('reports a group index above the group count', () {
      expect(
        formatRowProblems(
          const FormatRow(
            pattern: r'Rs ([\d.]+)',
            direction: TransactionDirection.credit,
            amountGroup: 1,
            referenceGroup: 2,
            confidence: 0.5,
          ),
        ),
        [contains('referenceGroup 2')],
      );
    });

    test('reports a pattern that does not compile', () {
      expect(
        formatRowProblems(
          const FormatRow(
            pattern: r'Rs ([\d.]+',
            direction: TransactionDirection.debit,
            amountGroup: 1,
            confidence: 0.5,
          ),
        ),
        [contains('does not compile')],
      );
    });

    test('reports an unbalanced pattern the wrapper would accept', () {
      expect(
        formatRowProblems(
          const FormatRow(
            pattern: r'x)|(y',
            direction: TransactionDirection.debit,
            amountGroup: 1,
            confidence: 0.5,
          ),
        ),
        [contains('does not compile')],
      );
    });
  });

  group('coverageProblems', () {
    final verified = _bank(
      'test',
      keys: ['TESTBK'],
      coverage: BankCoverage.verified,
    );

    test('ignores a generic bank', () {
      expect(coverageProblems(_bank('test'), null), isEmpty);
    });

    test('fails a verified bank with no fixture, naming it', () {
      expect(coverageProblems(verified, null), [
        allOf(contains('test'), contains('missing')),
      ]);
    });

    test('fails a fixture with debits only', () {
      expect(coverageProblems(verified, _fixture('[T]', [_case()])), [
        contains('credit'),
      ]);
    });

    test('fails when a declared suffix has no case', () {
      expect(
        coverageProblems(
          verified,
          _fixture('[T, S]', [_case(), _case(direction: 'credit')]),
        ),
        [contains('-S')],
      );
    });

    test('fails a case missing amountMinor or with bad fields', () {
      final missingAmount = _case(direction: 'credit')
          .replaceFirst(RegExp(r'    amountMinor: \d+\n'), '');
      expect(
        coverageProblems(verified, _fixture('[T]', [_case(), missingAmount])),
        [contains('amountMinor')],
      );
      expect(
        coverageProblems(
          verified,
          _fixture('[T]', [_case(), _case(direction: 'refund')]),
        ),
        containsAll([contains('direction'), contains('credit')]),
      );
      expect(
        coverageProblems(
          verified,
          _fixture('[T]', [_case(), _case(direction: 'credit', band: 'maybe')]),
        ),
        [contains('band')],
      );
      expect(
        coverageProblems(
          verified,
          _fixture('[T]', [
            _case(),
            _case(direction: 'credit', amountMinor: 0),
          ]),
        ),
        [contains('amountMinor')],
      );
    });

    test('fails bad suffixes or a mismatched bankId', () {
      final cases = [_case(), _case(direction: 'credit')];
      expect(coverageProblems(verified, _fixture('[]', cases)), [
        contains('suffixes'),
      ]);
      expect(coverageProblems(verified, _fixture('[T, P]', cases)), [
        contains('suffixes'),
      ]);
      expect(
        coverageProblems(
          verified,
          _fixture('[T]', cases).replaceFirst('bankId: test', 'bankId: other'),
        ),
        [contains('bankId')],
      );
    });

    test('fails a sender that is not one of the bank\'s keys', () {
      expect(
        coverageProblems(
          verified,
          _fixture('[T]', [
            _case(),
            _case(sender: 'VM-OTHERB-T', direction: 'credit'),
          ]),
        ),
        [contains('VM-OTHERB-T is not one of')],
      );
      expect(
        coverageProblems(
          verified,
          _fixture('[T]', [
            _case(),
            _case(sender: '+919876543210-T', direction: 'credit'),
          ]),
        ),
        [contains('is not one of')],
      );
    });

    test('fails a sender without a declared suffix', () {
      for (final sender in ['VM-TESTBK-P', 'VM-TESTBK-G', 'TESTBK']) {
        expect(
          coverageProblems(
            verified,
            _fixture('[T]', [
              _case(),
              _case(sender: sender, direction: 'credit'),
            ]),
          ),
          [contains('$sender has no declared suffix')],
          reason: sender,
        );
      }
    });

    test('fails a verified bank with no sender keys', () {
      final keyless = _bank('test', coverage: BankCoverage.verified);
      expect(
        coverageProblems(
          keyless,
          _fixture('[T]', [_case(), _case(direction: 'credit')]),
        ),
        contains(contains('no sender keys')),
      );
    });

    test('fails invalid YAML, a non-map document or non-list cases', () {
      expect(coverageProblems(verified, 'bankId: [test'), [
        contains('not valid YAML'),
      ]);
      expect(coverageProblems(verified, '- a'), [contains('not a YAML map')]);
      expect(
        coverageProblems(verified, 'bankId: test\nsuffixes: [T]\ncases: 1'),
        [contains('cases must be a list')],
      );
    });

    test('fails a case that is not a map', () {
      expect(
        coverageProblems(
          verified,
          '${_fixture('[T]', [_case(), _case(direction: 'credit')])}  - 1\n',
        ),
        [contains('case 2 is not a map')],
      );
    });

    test('fails a missing or blank sender, body or currency', () {
      final credit = _case(direction: 'credit');
      for (final (field, broken) in [
        ('sender', credit.replaceFirst('sender: VM-TESTBK-T', "sender: ''")),
        ('body', credit.replaceFirst(RegExp(r'    body: [^\n]*\n'), '')),
        ('body', credit.replaceFirst(RegExp(r'body: [^\n]*'), "body: ' '")),
        ('currency', credit.replaceFirst('    currency: INR\n', '')),
        ('currency', credit.replaceFirst('currency: INR', "currency: ''")),
      ]) {
        expect(
          coverageProblems(verified, _fixture('[T]', [_case(), broken])),
          contains(contains('$field must be a non-empty string')),
          reason: broken,
        );
      }
      final noSender = credit.replaceFirst(
        '  - sender: VM-TESTBK-T\n    ',
        '  - ',
      );
      expect(
        coverageProblems(verified, _fixture('[T]', [_case(), noSender])),
        contains(contains('sender must be a non-empty string')),
      );
    });

    test('passes a complete fixture', () {
      expect(
        coverageProblems(
          verified,
          _fixture('[T, S]', [
            _case(),
            _case(sender: 'JM-TESTBK-S', direction: 'credit', band: 'review'),
          ]),
        ),
        isEmpty,
      );
    });
  });

  group('the registry', () {
    test('has as many banks as its // Entries: line records', () {
      final source = File(registryPath).readAsStringSync();
      final matches = _entriesLine.allMatches(source).toList();
      expect(matches, hasLength(1), reason: 'one // Entries: N line');
      expect(banks, hasLength(int.parse(matches.single.group(1)!)));
    });

    test('has 12/21/11/5/2/44 banks per sector', () {
      int count(BankSector s) => banks.where((b) => b.sector == s).length;
      expect(
        {for (final s in BankSector.values) s: count(s)},
        {
          BankSector.publicSector: 12,
          BankSector.privateSector: 21,
          BankSector.smallFinance: 11,
          BankSector.payments: 5,
          BankSector.localArea: 2,
          BankSector.foreign: 44,
        },
      );
    });

    test('has unique bankIds matching the pattern', () {
      final ids = banks.map((b) => b.bankId).toList();
      expect(ids.toSet(), hasLength(ids.length));
      for (final id in ids) {
        expect(_bankIdPattern.hasMatch(id), isTrue, reason: id);
      }
    });

    test('has no duplicate or invalid sender keys', () {
      expect(duplicateSenderKeys(banks), isEmpty);
      expect(invalidSenderKeys(banks), isEmpty);
    });

    test('has only valid format rows', () {
      for (final bank in banks) {
        for (final row in bank.formats) {
          expect(formatRowProblems(row), isEmpty, reason: bank.bankId);
        }
      }
    });

    test('has fixtures for every verified bank', () {
      final problems = [
        for (final bank in banks)
          ...coverageProblems(bank, _readFixture(bank.bankId)),
      ];
      expect(problems, isEmpty, reason: problems.join('\n'));
    });

    test('cites a Tier A or Tier B source on every sender key line', () {
      final source = File(registryPath).readAsStringSync();
      final lists = RegExp(r'senderKeys: \[([^\]]*)\]').allMatches(source);
      final keyLines = [
        for (final list in lists)
          for (final line in list.group(1)!.split('\n'))
            if (line.contains("'")) line.trim(),
      ];
      final total = banks.fold(0, (n, b) => n + b.senderKeys.length);
      expect(keyLines, hasLength(total), reason: 'one key per line');
      final uncited = keyLines.where(
        (l) => !RegExp(r"^'[A-Z0-9-]+', // Tier [AB]: \S").hasMatch(l),
      );
      expect(uncited, isEmpty);
    });

    test('spot checks', () {
      final keys = {for (final b in banks) ...b.senderKeys};
      expect(keys, containsAll(['HDFCBK', 'ICICIT']));
      for (final excluded in ['SBICRD', 'BOBCRD', 'SLCEIT']) {
        expect(keys, isNot(contains(excluded)), reason: excluded);
      }
      expect(banks.singleWhere((b) => b.bankId == 'slice').senderKeys, isEmpty);
    });
  });
}

String? _readFixture(String bankId) {
  final file = File('$fixtureDir/$bankId.yaml');
  return file.existsSync() ? file.readAsStringSync() : null;
}
