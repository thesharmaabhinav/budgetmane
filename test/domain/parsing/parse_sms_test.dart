import 'dart:io';

import 'package:budgetmane/domain/ledger/model/category_seed.dart';
import 'package:budgetmane/domain/ledger/model/transaction_direction.dart';
import 'package:budgetmane/domain/money/model/money.dart';
import 'package:budgetmane/domain/parsing/model/bank.dart';
import 'package:budgetmane/domain/parsing/model/banks.dart';
import 'package:budgetmane/domain/parsing/model/format_row.dart';
import 'package:budgetmane/domain/parsing/model/parsed_sms.dart';
import 'package:budgetmane/domain/parsing/rules/parse_sms.dart';
import 'package:budgetmane/domain/parsing/rules/sender.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yaml/yaml.dart';

const String fixtureDir = 'test/fixtures/sms';
const String genericFixture = '$fixtureDir/generic.yaml';

/// The formats whose debit and credit cases make up the fixture floor.
const List<String> floorFormats = ['upi', 'card', 'neft_imps', 'atm'];

ParsedSms? parseFixture(String? sender, String body) {
  final key = sender == null ? null : normalizeSender(sender);
  return parseSms(key, body, banks);
}

/// Asserts that [c] (a fixture case map) parses as it says.
void expectCase(YamlMap c, {required String reason}) {
  final result = parseFixture(c['sender'] as String?, c['body'] as String);
  expect(result, isNotNull, reason: reason);
  final parsed = result!;
  expect(parsed.amount.amountMinor, c['amountMinor'], reason: reason);
  expect(parsed.amount.currency, c['currency'], reason: reason);
  expect(parsed.direction.name, c['direction'], reason: reason);
  final band = parsed.confidence >= autoAddThreshold ? 'auto' : 'review';
  expect(band, c['band'], reason: '$reason (confidence ${parsed.confidence})');
  if (c['merchant'] != null) {
    expect(parsed.merchant, c['merchant'], reason: reason);
  }
  if (c['category'] != null) {
    expect(parsed.categorySlug, c['category'], reason: reason);
  }
  if (c['confidence'] != null) {
    expect(parsed.confidence, c['confidence'], reason: reason);
  }
  expect(parsed.confidence, inInclusiveRange(0, 1), reason: reason);
}

final Set<String> seededSlugs = {for (final s in kCategorySeeds) s.slug};

Bank testBank(List<FormatRow> formats) => Bank(
  bankId: 'testbk',
  name: 'Test Bank',
  sector: BankSector.privateSector,
  senderKeys: const ['TESTBK'],
  coverage: BankCoverage.generic,
  formats: formats,
);

/// [banks] with [bankId]'s format rows removed, so its bodies reach only the
/// generic patterns.
List<Bank> withoutRows(String bankId) => [
  for (final bank in banks)
    bank.bankId == bankId
        ? Bank(
            bankId: bank.bankId,
            name: bank.name,
            sector: bank.sector,
            senderKeys: bank.senderKeys,
            coverage: bank.coverage,
            formats: const [],
          )
        : bank,
];

void main() {
  final generic = loadYaml(File(genericFixture).readAsStringSync()) as YamlMap;
  final cases = (generic['cases'] as YamlList).cast<YamlMap>();
  final rejects = (generic['rejects'] as YamlList).cast<YamlMap>();

  group('generic.yaml', () {
    for (final c in cases) {
      test('case: ${c['name']}', () => expectCase(c, reason: c['name']));
    }

    for (final r in rejects) {
      test('reject: ${r['name']}', () {
        expect(parseSms(null, r['body'] as String, banks), isNull);
      });
    }

    test('covers a debit and a credit for every floor format', () {
      for (final format in floorFormats) {
        final directions = {
          for (final c in cases)
            if (c['format'] == format) c['direction'],
        };
        expect(directions, {'debit', 'credit'}, reason: format);
      }
    });

    test('every case has a known format', () {
      for (final c in cases) {
        expect([...floorFormats, 'other'], contains(c['format']));
      }
    });
  });

  group('bank fixtures', () {
    final files = Directory(fixtureDir)
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.yaml'))
        .where((f) => !f.path.endsWith('generic.yaml'));
    for (final file in files) {
      test(file.path, () {
        final doc = loadYaml(file.readAsStringSync()) as YamlMap;
        for (final (i, c) in (doc['cases'] as YamlList).indexed) {
          expectCase(c as YamlMap, reason: '${file.path} case $i');
        }
      });
    }
  });

  group('matrix', () {
    test('Kharcha full debit', () {
      expect(
        parseSms(
          null,
          'A/C X3381 debited by INR 2,480.00 to VPA zomato@pay '
          'Ref 123456789012 on 04-10-2026',
          banks,
        ),
        ParsedSms(
          amount: Money(248000, 'INR'),
          direction: TransactionDirection.debit,
          merchant: 'Zomato@Pay',
          categorySlug: 'food',
          confidence: 0.95,
          accountLast4: '3381',
          reference: '123456789012',
        ),
      );
    });

    test('Kharcha bare spend', () {
      final result = parseSms(null, 'Rs. 92.50 was spent on your card', banks)!;
      expect(result.amount, Money(9250, 'INR'));
      expect(result.direction, TransactionDirection.debit);
      expect(result.confidence, 0.45);
      expect(result.merchant, 'Unknown');
    });

    test('paise and comma', () {
      final result = parseSms(
        null,
        'Rs.1,23,456.78 debited from A/c XX1234 on 12-10-26.',
        banks,
      );
      expect(result?.amount, Money(12345678, 'INR'));
    });

    test('₹ prefix', () {
      final result = parseSms(null, '₹500 credited to A/c XX12 today.', banks);
      expect(result?.amount, Money(50000, 'INR'));
      expect(result?.direction, TransactionDirection.credit);
    });

    test('foreign currency', () {
      final result = parseSms(
        null,
        'spent USD 12.50 on card XX1234 at AMAZON',
        banks,
      );
      expect(result?.amount, Money(1250, 'USD'));
      expect(result?.direction, TransactionDirection.debit);
    });

    test('US\$ alias and lowercase aliases', () {
      expect(
        parseSms(
          null,
          'US\$ 20.00 spent at STEAM on card XX1234',
          banks,
        )?.amount,
        Money(2000, 'USD'),
      );
      expect(
        parseSms(null, 'inr 75 debited from a/c xx1234', banks)?.amount,
        Money(7500, 'INR'),
      );
    });

    test('unknown currency', () {
      expect(
        parseSms(null, 'A/c XX1234 debited by XYZ 500.00 today.', banks),
        isNull,
      );
    });

    test('currency decimals follow the exponent', () {
      expect(parseSms(null, 'spent JPY 12.5 at a shop', banks), isNull);
      expect(
        parseSms(null, 'spent JPY 1200 at a shop', banks)?.amount,
        Money(1200, 'JPY'),
      );
      expect(
        parseSms(null, 'spent KWD 1.250 at a shop', banks)?.amount,
        Money(1250, 'KWD'),
      );
    });

    test('Ref, A/c and VPA are not currencies', () {
      final result = parseSms(
        null,
        'Paid VPA 500 to shop. A/c debited by Rs 120.00 Ref 123456789012',
        banks,
      );
      expect(result?.amount, Money(12000, 'INR'));
      expect(
        parseSms(null, 'Ref 123456789 debited from your A/c', banks),
        isNull,
      );
    });

    test('zero or too large', () {
      expect(parseSms(null, 'INR 0 debited', banks), isNull);
      expect(parseSms(null, 'INR 999999999 debited', banks), isNull);
      expect(
        parseSms(null, 'INR 10,000,000.00 debited', banks)?.amount,
        Money(1000000000, 'INR'),
      );
      expect(parseSms(null, 'INR 10,000,000.01 debited', banks), isNull);
    });

    test('ambiguous', () {
      expect(
        parseSms(null, 'Rs 500 debited and then credited to you.', banks),
        isNull,
      );
    });

    test('credit card is an instrument, not a direction', () {
      final result = parseSms(
        null,
        'Rs.100.00 spent on Credit Card XX1234 at UBER on 12-10-26',
        banks,
      );
      expect(result?.direction, TransactionDirection.debit);
      expect(result?.categorySlug, 'travel');
    });

    test('OTP, promo and balance-only', () {
      for (final body in [
        'Your OTP is 482991 for a Rs 900 transaction. Do not share.',
        'Rs 500 cashback offer. Shop now and save.',
        'Avl bal INR 8,000.00 in A/c XX12',
      ]) {
        expect(parseSms(null, body, banks), isNull, reason: body);
      }
    });

    test('bank row first', () {
      const body =
          'Rs.250.00 debited from A/c XX4521 to VPA shop@upi '
          'Ref 123456789012';
      final generic = parseSms('TESTBK', body, [testBank(const [])])!;
      expect(generic.direction, TransactionDirection.debit);
      expect(generic.confidence, 0.95);

      const row = FormatRow(
        pattern: r'Rs\.([\d,.]+) debited from A/c XX(\d+) to VPA (\S+)',
        direction: TransactionDirection.credit,
        amountGroup: 1,
        accountGroup: 2,
        merchantGroup: 3,
        confidence: 0.77,
      );
      final result = parseSms('TESTBK', body, [
        testBank(const [row]),
      ])!;
      expect(result.direction, TransactionDirection.credit);
      expect(result.confidence, 0.77);
      expect(result.amount, Money(25000, 'INR'));
      expect(result.accountLast4, '4521');
      expect(result.merchant, 'Shop@Upi');
      expect(result.reference, isNull);
    });

    test('bank row reads the currency group', () {
      const row = FormatRow(
        pattern: r'(USD|INR) ([\d.]+) charged',
        direction: TransactionDirection.debit,
        amountGroup: 2,
        currencyGroup: 1,
        confidence: 0.9,
      );
      final bank = testBank(const [row]);
      expect(
        parseSms('TESTBK', 'USD 3.10 charged', [bank])?.amount,
        Money(310, 'USD'),
      );
      expect(parseSms('TESTBK', 'INR 0 charged', [bank]), isNull);
    });

    test('a row is used only for its own bank', () {
      const row = FormatRow(
        pattern: r'Rs\.([\d.]+)',
        direction: TransactionDirection.credit,
        amountGroup: 1,
        confidence: 0.5,
      );
      final result = parseSms('ZZZZZZ', 'Rs.10.00 debited', [
        testBank(const [row]),
      ]);
      expect(result?.direction, TransactionDirection.debit);
    });

    test('unknown sender with no merchant', () {
      final result = parseSms('ZZZZZZ', 'Rs.10.00 debited today', banks);
      expect(result?.merchant, 'Unknown');
    });

    test('known bank with no merchant', () {
      final result = parseSms('HDFCBK', 'Rs.10.00 debited today', banks);
      expect(result?.merchant, 'HDFC Bank Limited');
    });

    test('a matching row with an invalid amount is null, not generic', () {
      const body = 'Rs.10.00 debited from A/c XX1234 at DMART';
      expect(parseSms('TESTBK', body, [testBank(const [])]), isNotNull);
      const row = FormatRow(
        pattern: r'at (\w+)',
        direction: TransactionDirection.debit,
        amountGroup: 1,
        confidence: 0.9,
      );
      expect(
        parseSms('TESTBK', body, [
          testBank(const [row]),
        ]),
        isNull,
      );
      const zero = FormatRow(
        pattern: r'Rs\.([\d.]+) debited',
        direction: TransactionDirection.debit,
        amountGroup: 1,
        confidence: 0.9,
      );
      expect(
        parseSms('TESTBK', 'Rs.0.00 debited from A/c XX1234 at DMART', [
          testBank(const [zero]),
        ]),
        isNull,
      );
    });

    test('OTP and promo bodies are null even when a row matches', () {
      const row = FormatRow(
        pattern: r'Rs ([\d.]+)',
        direction: TransactionDirection.debit,
        amountGroup: 1,
        confidence: 0.95,
      );
      final registry = [
        testBank(const [row]),
      ];
      for (final body in [
        'Your OTP is 482991 for a Rs 900 transaction. Do not share.',
        'Rs 500 cashback offer. Shop now and save.',
      ]) {
        expect(parseSms('TESTBK', body, registry), isNull, reason: body);
      }
    });

    test('the 10,000,000 cap follows the exponent', () {
      expect(
        parseSms(null, 'spent JPY 10000000 at a shop', banks)?.amount,
        Money(10000000, 'JPY'),
      );
      expect(parseSms(null, 'spent JPY 10000001 at a shop', banks), isNull);
      expect(
        parseSms(null, 'spent KWD 10000000.000 at a shop', banks)?.amount,
        Money(10000000000, 'KWD'),
      );
      expect(parseSms(null, 'spent KWD 10000000.001 at a shop', banks), isNull);
    });

    test('an unknown code is skipped when another amount remains', () {
      expect(
        parseSms(
          null,
          'A/c XXX 4521 debited for Rs 640 at DMART',
          banks,
        )?.amount,
        Money(64000, 'INR'),
      );
      expect(
        parseSms(
          null,
          'CHQ 004512 DEBITED FROM A/C XX1234. INR 5,000.00',
          banks,
        )?.amount,
        Money(500000, 'INR'),
      );
      expect(
        parseSms(null, 'A/c XX1234 debited by XYZ 500.00 today.', banks),
        isNull,
      );
    });

    test('Reference No. is a reference; Discard is not an account', () {
      final result = parseSms(
        null,
        'Rs.10.00 debited from A/c XX1234. Reference No. 123456789012',
        banks,
      );
      expect(result?.reference, '123456789012');
      expect(
        parseSms(null, 'Rs.10.00 debited. Discard 1234', banks)?.accountLast4,
        isNull,
      );
    });

    test('bad rows are skipped', () {
      const body = 'Rs.10.00 debited from A/c XX1234 today';
      final expected = parseSms('TESTBK', body, [testBank(const [])]);
      expect(expected, isNotNull);
      final rows = [
        const FormatRow(
          pattern: r'Rs\.([\d.]+',
          direction: TransactionDirection.credit,
          amountGroup: 1,
          confidence: 0.99,
        ),
        const FormatRow(
          pattern: r'Rs\.([\d.]+)',
          direction: TransactionDirection.credit,
          amountGroup: 1,
          referenceGroup: 4,
          confidence: 0.99,
        ),
        const FormatRow(
          pattern: r'Rs\.([\d.]+)',
          direction: TransactionDirection.credit,
          amountGroup: 0,
          confidence: 0.99,
        ),
        const FormatRow(
          pattern: r'Rs\.([\d.]+)',
          direction: TransactionDirection.credit,
          amountGroup: 1,
          confidence: 1.5,
        ),
      ];
      expect(parseSms('TESTBK', body, [testBank(rows)]), expected);
    });

    test('ICICI UPI debit row', () {
      // The redacted body of test/fixtures/sms/icici.yaml.
      const body =
          'ICICI Bank Acct XX581 debited for Rs 1.00 on 02-Nov-26; '
          'Mr ARJUN MEHRA credited. UPI:628512345501. Call 18002662 for '
          'dispute. SMS BLOCK 581 to 9215676766.';
      for (final sender in ['AD-ICICIT-S', 'JM-ICICIB-T']) {
        expect(
          parseSms(normalizeSender(sender), body, banks),
          ParsedSms(
            amount: Money(100, 'INR'),
            direction: TransactionDirection.debit,
            merchant: 'Mr Arjun Mehra',
            categorySlug: kTransfersSlug,
            confidence: 0.95,
            accountLast4: '581',
            reference: '628512345501',
          ),
          reason: sender,
        );
      }
      final plain = parseSms('ICICIT', body, banks);
      expect(
        parseSms(
          'ICICIT',
          body.replaceFirst('Rs 1.00', 'Rs 1,250.00'),
          banks,
        )?.amount,
        Money(125000, 'INR'),
      );
      // SMS apps reflow notification text (AD-9); the parser gets the raw
      // body.
      for (final reflowed in [
        body.replaceAll(' ', '  '),
        body.replaceFirst('; ', ';\n').replaceFirst(' UPI:', '\nUPI:'),
      ]) {
        expect(parseSms('ICICIT', reflowed, banks), plain, reason: reflowed);
      }
      // A blank sender leaves only the generic patterns, which find
      // "debited" and "credited" ambiguous.
      expect(parseSms(normalizeSender(''), body, banks), isNull);
    });

    test('ICICI row skipped for a body without its credited UPI tail', () {
      const body =
          'ICICI Bank Acct XX581 debited for Rs 500.00 on 02-Nov-26. '
          'Avl Bal Rs 1,000.00';
      expect(
        parseSms('ICICIT', body, banks),
        parseSms('ICICIT', body, withoutRows('icici'))!,
      );
    });

    test('ICICI card spend row', () {
      // The redacted card body of test/fixtures/sms/icici.yaml.
      const body =
          'INR 163.64 spent using ICICI Bank Card XX4417 on 03-Nov-26 on '
          'ZOMATO LIMITED. Avl Limit: INR 2,14,580.40. If not you, call '
          '1800 2662/SMS BLOCK 4417 to 9215676766.';
      final plain = parseSms('ICICIT', body, banks);
      expect(
        plain,
        ParsedSms(
          amount: Money(16364, 'INR'),
          direction: TransactionDirection.debit,
          merchant: 'Zomato Limited',
          categorySlug: 'food',
          confidence: 0.95,
          accountLast4: '4417',
        ),
      );
      // SMS apps reflow notification text (AD-9); the parser gets the raw
      // body.
      for (final reflowed in [
        body.replaceAll(' ', '  '),
        body.replaceFirst(' spent', '\nspent').replaceFirst('. Avl', '.\nAvl'),
        body.replaceFirst('ZOMATO LIMITED', 'ZOMATO\nLIMITED'),
      ]) {
        expect(parseSms('ICICIT', reflowed, banks), plain, reason: reflowed);
      }
      expect(
        parseSms(
          'ICICIT',
          body.replaceFirst('INR 163.64', 'INR 1,163.64'),
          banks,
        ),
        ParsedSms(
          amount: Money(116364, 'INR'),
          direction: TransactionDirection.debit,
          merchant: 'Zomato Limited',
          categorySlug: 'food',
          confidence: 0.95,
          accountLast4: '4417',
        ),
      );
      // A dot inside the merchant name does not end it.
      expect(
        parseSms(
          'ICICIT',
          body.replaceFirst('ZOMATO LIMITED', 'AMAZON PAY INDIA PVT. LTD'),
          banks,
        ),
        ParsedSms(
          amount: Money(16364, 'INR'),
          direction: TransactionDirection.debit,
          merchant: 'Amazon Pay India Pvt. Ltd',
          categorySlug: 'shopping',
          confidence: 0.95,
          accountLast4: '4417',
        ),
      );
      // The row needs INR, so a foreign-currency spend is left to the
      // generic patterns.
      final foreign = body.replaceFirst('INR 163.64', 'USD 12.00');
      expect(
        parseSms('ICICIT', foreign, banks),
        parseSms('ICICIT', foreign, withoutRows('icici'))!,
      );
    });
  });

  test('never throws on odd bodies', () {
    final bodies = [
      '',
      'x' * 4001,
      'Rs 5 debited ${'x' * 4000}',
      '💸💸 Rs 500 debited 🎉',
      '🙂',
      '1234567890',
      'Rs.',
      'INR ,,,',
      'INR ,,, debited',
      'debited by ,,,',
      'spent USD',
      'Rs.1.2.3 debited',
      '₹',
      'A/c XX debited by Rs. credited',
    ];
    for (final body in bodies) {
      for (final key in [null, 'HDFCBK', 'ZZZZZZ']) {
        expect(() => parseSms(key, body, banks), returnsNormally);
      }
    }
    expect(parseSms(null, 'x' * 4001, banks), isNull);
    expect(parseSms(null, 'INR ,,, debited', banks), isNull);
    expect(parseSms(null, 'Rs 5 debited ${'x' * 4000}', banks), isNull);
    final exact = 'Rs.10.00 debited from A/c XX1234 at DMART'.padRight(4000);
    expect(exact, hasLength(4000));
    expect(parseSms(null, exact, banks)?.amount, Money(1000, 'INR'));
  });

  test('categorySlugFor returns only seeded slugs', () {
    for (final (merchant, body) in [
      ('Swiggy', ''),
      ('', 'blinkit order'),
      ('Uber', ''),
      ('Airtel', ''),
      ('Amazon', ''),
      ('Apollo Pharmacy', ''),
      ('Netflix', ''),
      ('Someone', 'nothing here'),
      ('', ''),
    ]) {
      expect(seededSlugs, contains(categorySlugFor(merchant, body)));
    }
    expect(categorySlugFor('Someone', 'nothing here'), kTransfersSlug);
    expect(categorySlugFor('Book Mart', ''), 'shopping');
  });

  group('categorySlugFor investments', () {
    test('every listed platform maps to investments, in any case', () {
      for (final platform in [
        'Groww',
        'NEXTBILLION TECHNOLOGY',
        'Zerodha Broking',
        'Angel One',
        'AngelOne',
        'Angel Broking',
        'ANGELBROKING',
        'INDmoney',
        'IND Money',
        'Upstox',
        'RKSV Securities',
        'Kuvera',
        'Paytm Money',
        'PAYTMMONEY',
        'ET Money',
        'ETMONEY',
        'smallcase',
      ]) {
        expect(
          categorySlugFor(platform, ''),
          kInvestmentsSlug,
          reason: platform,
        );
        expect(
          categorySlugFor('Someone', 'Rs 500 paid to $platform'),
          kInvestmentsSlug,
          reason: '$platform in the body',
        );
      }
    });

    test('every listed wording maps to investments', () {
      for (final wording in [
        'Mutual Fund',
        'mutual funds',
        'MUTUALFUND',
        'SIP',
        'BSE Star MF',
        'NSE',
        'BSE',
        'ICCL',
        'Indian Clearing Corporation',
        'NSE Clearing Ltd',
      ]) {
        expect(categorySlugFor(wording, ''), kInvestmentsSlug, reason: wording);
        expect(
          categorySlugFor('Someone', 'debited for $wording'),
          kInvestmentsSlug,
          reason: '$wording in the body',
        );
      }
    });

    test('the matrix: brokers, SIP wording and look-alikes', () {
      // Broker debit.
      expect(categorySlugFor('GROWW', ''), kInvestmentsSlug);
      expect(
        categorySlugFor('Unknown', 'Rs 500 debited to Zerodha Broking Ltd'),
        kInvestmentsSlug,
      );
      // SIP wording.
      expect(categorySlugFor('BSE', ''), kInvestmentsSlug);
      expect(
        categorySlugFor('Unknown', 'SIP of ICICI Prudential Mutual Fund'),
        kInvestmentsSlug,
      );
      // Look-alikes.
      expect(categorySlugFor('Dhanlaxmi Store', ''), 'shopping');
      expect(categorySlugFor('Swiggy', ''), 'food');
      expect(categorySlugFor('Sip N Bite Cafe', ''), 'food');
      expect(categorySlugFor('DHAN SINGH', ''), kTransfersSlug);
      expect(categorySlugFor('Dhan', ''), kTransfersSlug);
      // Wording after a merchant keyword loses; a broker before it wins.
      expect(
        categorySlugFor('Swiggy', 'Rs 200 paid. Invest in mutual funds now'),
        'food',
      );
      expect(categorySlugFor('Swiggy', 'paid via Zerodha'), kInvestmentsSlug);
    });

    test('words containing the keywords do not match', () {
      for (final merchant in [
        'Gossip Corner',
        'Sipra Traders',
        'Insect Control',
        'Ensemble Studio',
        'Kindmoney Traders',
        'Budget Money Lenders',
        'Angel Bakery',
      ]) {
        expect(categorySlugFor(merchant, ''), kTransfersSlug, reason: merchant);
      }
    });

    test('a Groww UPI debit parses into investments', () {
      const body =
          'Sent Rs.500.00\nFrom HDFC Bank A/C *5821\nTo GROWW\nOn 02/06/25\n'
          'Ref 628512340513\nNot You?\n'
          'Call 18002586161/SMS BLOCK UPI to 7308080808\n';
      final parsed = parseFixture('VM-HDFCBK-S', body);
      expect(parsed, isNotNull);
      expect(parsed!.amount, Money(50000, 'INR'));
      expect(parsed.direction, TransactionDirection.debit);
      expect(parsed.categorySlug, kInvestmentsSlug);

      const generic =
          'Rs.1500.00 debited from A/c XX1234 on 05-06-25 to VPA '
          'groww.brk@validhdfc (UPI Ref No 512345678901).';
      final fromGeneric = parseFixture(null, generic);
      expect(fromGeneric, isNotNull);
      expect(fromGeneric!.categorySlug, kInvestmentsSlug);
    });
  });

  test('autoAddThreshold is 0.9', () {
    expect(autoAddThreshold, 0.9);
  });
}
