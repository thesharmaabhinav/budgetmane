import 'package:budgetmane/domain/parsing/rules/normalize_body.dart';
import 'package:budgetmane/domain/parsing/rules/source_hash.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('normalizeBody', () {
    test('trims and collapses whitespace runs, newlines included', () {
      expect(
        normalizeBody('  Rs.250   debited \n\n from  A/c\t\tXX1  '),
        'Rs.250 debited from A/c XX1',
      );
    });

    test('treats \\r\\n, \\r and \\n alike', () {
      expect(normalizeBody('a\r\nb\rc\nd'), 'a b c d');
      expect(normalizeBody('a\r\n\r\nb'), normalizeBody('a\n\nb'));
    });

    test('an all-whitespace body is empty', () {
      expect(normalizeBody(' \r\n\t '), '');
    });
  });

  group('pasteSourceHash', () {
    test('matches the known sha256 hex', () {
      // printf 'paste\nVM-HDFCBK-T\nRs.250 debited' | sha256sum
      expect(
        pasteSourceHash(' vm-hdfcbk-t ', 'Rs.250\r\n  debited '),
        'b0815cb305ad4ba1150ba14e4f4ebcabc5209a58896c7c1f159490ff58dc4f6c',
      );
    });

    test('an empty sender hashes an empty line', () {
      // printf 'paste\n\nhello' | sha256sum
      expect(
        pasteSourceHash('', 'hello'),
        '14c72dd3b8f5bd168731dc136c021c7abfa5b2f52a2680000a91ab3bd15bbbc9',
      );
    });

    test('uses the raw sender, not the senderKey', () {
      expect(
        pasteSourceHash('VM-HDFCBK-T', 'x y'),
        isNot(pasteSourceHash('HDFCBK', 'x y')),
      );
    });
  });

  group('capturedSourceHash', () {
    test('matches the known sha256 hex', () {
      // printf 'sms\nHDFCBK\nRs.250 debited\n1700000000000' | sha256sum
      expect(
        capturedSourceHash('HDFCBK', ' Rs.250\n debited', 1700000000000),
        'f18f9a95c03b1fe7f8773d848c05e419612d7a68b1c67ea8cafd70e11a7bd0b2',
      );
    });

    test('differs by receivedAtMs', () {
      expect(
        capturedSourceHash('HDFCBK', 'a', 1),
        isNot(capturedSourceHash('HDFCBK', 'a', 2)),
      );
    });
  });
}
