import 'dart:io';

import 'package:budgetmane/domain/parsing/rules/sender.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yaml/yaml.dart';

/// The shared vector (AD-9, AD-13), also run by the Kotlin JVM test
/// `android/app/src/test/.../SenderVectorTest.kt`.
const String vectorPath = 'test/fixtures/sender_normalisation.yaml';

void main() {
  group('shared vector', () {
    final file = File(vectorPath);
    final vector = loadYaml(file.readAsStringSync()) as YamlMap;
    final cases = (vector['cases'] as YamlList).cast<YamlMap>().toList();
    final mirror = (vector['mirror'] as YamlList).cast<String>().toSet();

    test('has the AD-9 cases and only header or title kinds', () {
      final inputs = cases.map((c) => c['input']).toSet();
      for (final required in const [
        'HDFCBK',
        'VM-HDFCBK-T',
        'JM-SBIINB-S',
        'VM-123456-P',
        'vm-hdfcbk-p ',
        '+919876543210',
        'HDFCBKX',
        'AXHDFCBK1',
      ]) {
        expect(inputs, contains(required), reason: 'missing case $required');
      }
      for (final c in cases) {
        for (final field in const [
          'input',
          'key',
          'promotional',
          'inMirror',
          'kind',
        ]) {
          expect(c.containsKey(field), isTrue, reason: '$field missing in $c');
        }
        expect(const {'header', 'title'}, contains(c['kind']), reason: '$c');
      }
    });

    test('normalizeSender agrees with every case', () {
      for (final c in cases) {
        final input = c['input'] as String;
        expect(
          normalizeSender(input),
          c['key'] as String?,
          reason: 'normalizeSender("$input")',
        );
      }
    });

    test('isPromotional agrees with every case', () {
      for (final c in cases) {
        final input = c['input'] as String;
        expect(
          isPromotional(input),
          c['promotional'] as bool,
          reason: 'isPromotional("$input")',
        );
      }
    });

    test('mirror membership agrees with every case', () {
      for (final c in cases) {
        final input = c['input'] as String;
        final key = normalizeSender(input);
        expect(
          key != null && mirror.contains(key),
          c['inMirror'] as bool,
          reason: 'inMirror("$input")',
        );
      }
    });
  });

  group('normalizeSender', () {
    test('keeps a bare header', () {
      expect(normalizeSender('HDFCBK'), 'HDFCBK');
    });

    test('strips the operator prefix and category suffix', () {
      expect(normalizeSender('VM-HDFCBK-T'), 'HDFCBK');
      expect(normalizeSender('JM-SBIINB-S'), 'SBIINB');
    });

    test('trims and uppercases a promotional header', () {
      expect(normalizeSender('vm-hdfcbk-p '), 'HDFCBK');
      expect(normalizeSender('VM-123456-P'), '123456');
    });

    test('keeps an unknown suffix', () {
      expect(normalizeSender('VM-HDFCBK-X'), 'HDFCBK-X');
    });

    test('reports invalid keys as null', () {
      expect(normalizeSender('+919876543210'), isNull);
      expect(normalizeSender('AB'), isNull);
      expect(normalizeSender('ABCDEFGHIJKLMNOPQRSTUVWXYZ'), isNull);
      expect(normalizeSender('HDFC BANK'), isNull);
      expect(normalizeSender('HDFC_BK'), isNull);
      expect(normalizeSender(''), isNull);
    });

    test('accepts a 25-character key', () {
      const key = 'ABCDEFGHIJKLMNOPQRSTUVWXY';
      expect(key.length, 25);
      expect(normalizeSender(key), key);
      expect(senderKeyPattern.hasMatch(key), isTrue);
    });

    test('never throws on odd input', () {
      for (final raw in const [
        '😀',
        'VM-😀-T',
        '\t\t',
        '\tHDFCBK\t',
        '--',
        '-',
        '-P',
        'VM-',
        '\u0000',
        ' \n ',
      ]) {
        expect(() => normalizeSender(raw), returnsNormally, reason: raw);
        expect(() => isPromotional(raw), returnsNormally, reason: raw);
      }
      expect(normalizeSender('\tHDFCBK\t'), 'HDFCBK');
      expect(normalizeSender('😀'), isNull);
    });
  });

  group('isPromotional', () {
    test('is true for a -P header, padded or lowercase', () {
      expect(isPromotional('vm-hdfcbk-p '), isTrue);
      expect(isPromotional('VM-123456-P'), isTrue);
      expect(isPromotional('-P'), isTrue);
    });

    test('is false otherwise', () {
      for (final raw in const [
        'HDFCBK',
        'VM-HDFCBK-T',
        'JM-SBIINB-S',
        '+919876543210',
        'VM-HDFCBK-X',
        'AB',
        'HDFC BANK',
        '',
        'HDFCBKP',
      ]) {
        expect(isPromotional(raw), isFalse, reason: raw);
      }
    });
  });
}
