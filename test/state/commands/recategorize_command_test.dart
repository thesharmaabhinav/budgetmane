import 'package:budgetmane/data/db/app_database.dart';
import 'package:budgetmane/data/errors/data_error.dart';
import 'package:budgetmane/domain/ledger/model/transaction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_direction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_origin.dart';
import 'package:budgetmane/domain/ledger/model/transaction_status.dart';
import 'package:budgetmane/domain/money/model/money.dart';
import 'package:budgetmane/state/categories/categories_provider.dart';
import 'package:budgetmane/state/clock_provider.dart';
import 'package:budgetmane/state/commands/recategorize_command.dart';
import 'package:budgetmane/state/database_provider.dart';
import 'package:budgetmane/state/merchant_rules/merchant_rules_provider.dart';
import 'package:budgetmane/state/sms/paste_sms_command.dart';
import 'package:budgetmane/state/transactions/transactions_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fixed_clock.dart';
import '../../support/test_database.dart';

/// A UPI debit to Swiggy: parses as `food`.
const _swiggy =
    'Rs.250.00 debited from A/c XX4521 on 12-10-26 to VPA swiggy@icici. '
    'UPI Ref 628512341111.';

/// Another Swiggy debit: a different amount and reference.
const _swiggyAgain =
    'Rs.480.00 debited from A/c XX4521 on 13-10-26 to VPA swiggy@icici. '
    'UPI Ref 628512349999.';

void main() {
  // 2026-10-18 14:35 IST.
  final now = localMs(ist, 2026, 10, 18, 14, 35);
  late AppDatabase db;
  late ProviderContainer container;
  late Map<String, String> ids;

  setUp(() async {
    db = openTestDatabase();
    container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        clockProvider.overrideWithValue(
          FixedClock(now, offsetAt: fixedZone(ist)),
        ),
      ],
    );
    await container.read(categoryRepositoryProvider).seedIfEmpty();
    final investments = await container
        .read(categoryRepositoryProvider)
        .add(name: 'Investments', iconKey: 'house', colorToken: 'cat-bills');
    ids = {for (final c in await db.select(db.categories).get()) c.slug: c.id};
    ids['investments'] = investments.id;
  });

  tearDown(() async {
    container.dispose();
    await db.close();
  });

  RecategorizeCommand command() => container.read(recategorizeCommandProvider);

  /// Stores an imported row for [merchant] in `transfers`.
  Future<Transaction> store(
    String id,
    String merchant, {
    TransactionStatus status = TransactionStatus.review,
    bool imported = true,
  }) async {
    final t = Transaction(
      id: id,
      direction: TransactionDirection.debit,
      amount: Money(45000, 'INR'),
      merchant: merchant,
      categoryId: ids['transfers']!,
      occurredAt: now,
      createdAt: now,
      origin: imported ? TransactionOrigin.sms : TransactionOrigin.manual,
      status: status,
      sourceHash: imported ? 'hash-$id' : null,
      rawBody: imported ? 'Rs.450 debited to $merchant' : null,
    );
    await container.read(transactionRepositoryProvider).restore(t);
    return t;
  }

  Future<TransactionRow> row(String id) =>
      (db.select(db.transactions)..where((t) => t.id.equals(id))).getSingle();

  Future<List<MerchantRuleRow>> rules() => db.select(db.merchantRules).get();

  group('pick', () {
    test('changes the category, keeps the row in review and learns the '
        'merchant', () async {
      await store('a', 'Groww');
      await command().pick('a', ids['investments']!);

      final stored = await row('a');
      expect(stored.categoryId, ids['investments']);
      expect(stored.status, 'review');
      final rule = (await rules()).single;
      expect(rule.merchantKey, 'groww');
      expect(rule.merchant, 'Groww');
      expect(rule.categoryId, ids['investments']);
      expect(rule.updatedAt, now);
    });

    test('a re-pick updates the rule', () async {
      await store('a', 'Groww');
      await command().pick('a', ids['investments']!);
      await command().pick('a', ids['bills']!);
      expect((await row('a')).categoryId, ids['bills']);
      final rule = (await rules()).single;
      expect(rule.categoryId, ids['bills']);
    });

    test('a bank-name or Unknown merchant changes the row but learns '
        'nothing', () async {
      await store('bank', 'HDFC Bank Limited');
      await store('unknown', 'Unknown');
      await store('bank2', 'HDFC Bank Limited');
      await command().pick('bank', ids['investments']!);
      await command().pick('unknown', ids['investments']!);
      expect((await row('bank')).categoryId, ids['investments']);
      expect((await row('unknown')).categoryId, ids['investments']);
      expect((await row('bank2')).categoryId, ids['transfers']);
      expect(await rules(), isEmpty);
    });

    test('moves every other waiting row of the merchant, never a manual '
        'one', () async {
      await store('picked', 'Groww');
      await store('r2', 'GROWW');
      await store('r3', ' groww ');
      await store('manual', 'Groww', status: TransactionStatus.manual);
      await store('auto', 'Groww', status: TransactionStatus.auto);
      await store(
        'typed',
        'Groww',
        status: TransactionStatus.manual,
        imported: false,
      );
      await store('other', 'Swiggy');

      await command().pick('picked', ids['investments']!);

      for (final id in ['picked', 'r2', 'r3']) {
        final stored = await row(id);
        expect(stored.categoryId, ids['investments'], reason: id);
        expect(stored.status, 'review', reason: id);
      }
      for (final id in ['manual', 'auto', 'typed', 'other']) {
        expect((await row(id)).categoryId, ids['transfers'], reason: id);
      }
    });

    test('a row no longer in review is refused and nothing changes', () async {
      await store('a', 'Groww', status: TransactionStatus.manual);
      await expectLater(
        command().pick('a', ids['investments']!),
        throwsA(isA<DataError>()),
      );
      expect((await row('a')).categoryId, ids['transfers']);
      expect(await rules(), isEmpty);
    });

    test('a failed rule write rolls back the category', () async {
      await store('a', 'Groww');
      await db.customStatement(
        'CREATE TEMP TRIGGER fail_rules BEFORE INSERT ON merchant_rules '
        "BEGIN SELECT RAISE(ABORT, 'insert refused'); END;",
      );
      await expectLater(
        command().pick('a', ids['investments']!),
        throwsA(isA<DataError>()),
      );
      expect((await row('a')).categoryId, ids['transfers']);
      expect(await rules(), isEmpty);
    });

    test('a failed backfill rolls back the pick and the rule', () async {
      await store('a', 'Groww');
      await store('b', 'Groww');
      await db.customStatement(
        'CREATE TEMP TRIGGER fail_b BEFORE UPDATE ON transactions '
        "WHEN OLD.id = 'b' BEGIN SELECT RAISE(ABORT, 'update refused'); END;",
      );
      await expectLater(
        command().pick('a', ids['investments']!),
        throwsA(isA<DataError>()),
      );
      expect((await row('a')).categoryId, ids['transfers']);
      expect((await row('b')).categoryId, ids['transfers']);
      expect(await rules(), isEmpty);
    });
  });

  group('the transaction sheet', () {
    Future<Transaction> edit(Transaction original, {String? categoryId}) =>
        container
            .read(transactionsProvider.notifier)
            .edit(
              original,
              direction: original.direction,
              amountText: '450',
              currency: 'INR',
              merchant: 'Groww Invest',
              categoryId: categoryId ?? original.categoryId,
              date: DateTime(2026, 10, 18),
            );

    test('Save on a review import with a new category approves, learns the '
        'parsed merchant and moves the waiting rows', () async {
      final t = await store('a', 'Groww');
      await store('b', 'Groww');
      await store('manual', 'Groww', status: TransactionStatus.manual);

      final saved = await edit(t, categoryId: ids['investments']);

      expect(saved.status, TransactionStatus.manual);
      final a = await row('a');
      expect(a.status, 'manual');
      expect(a.categoryId, ids['investments']);
      expect(a.merchant, 'Groww Invest');
      final rule = (await rules()).single;
      expect(rule.merchantKey, 'groww');
      expect(rule.categoryId, ids['investments']);
      final b = await row('b');
      expect(b.categoryId, ids['investments']);
      expect(b.status, 'review');
      expect((await row('manual')).categoryId, ids['transfers']);
    });

    test('Save with the same category approves and learns nothing', () async {
      final t = await store('a', 'Groww');
      await edit(t);
      expect((await row('a')).status, 'manual');
      expect(await rules(), isEmpty);
    });

    test('Save on a manual entry with a new category learns nothing', () async {
      final t = await store(
        'a',
        'Groww',
        status: TransactionStatus.manual,
        imported: false,
      );
      await store('b', 'Groww');
      await edit(t, categoryId: ids['investments']);
      expect((await row('a')).categoryId, ids['investments']);
      expect((await row('b')).categoryId, ids['transfers']);
      expect(await rules(), isEmpty);
    });

    test('Save on an auto import with a new category keeps it auto and '
        'learns nothing', () async {
      final t = await store('a', 'Groww', status: TransactionStatus.auto);
      await store('b', 'Groww');
      final saved = await edit(t, categoryId: ids['investments']);
      expect(saved.status, TransactionStatus.auto);
      final a = await row('a');
      expect(a.status, 'auto');
      expect(a.categoryId, ids['investments']);
      expect(await rules(), isEmpty);
      final b = await row('b');
      expect(b.categoryId, ids['transfers']);
      expect(b.status, 'review');
    });

    test('a failed rule write rolls the whole save back', () async {
      final t = await store('a', 'Groww');
      await store('b', 'Groww');
      await db.customStatement(
        'CREATE TEMP TRIGGER fail_rules BEFORE INSERT ON merchant_rules '
        "BEGIN SELECT RAISE(ABORT, 'insert refused'); END;",
      );
      await expectLater(
        edit(t, categoryId: ids['investments']),
        throwsA(isA<DataError>()),
      );
      final a = await row('a');
      expect(a.status, 'review');
      expect(a.categoryId, ids['transfers']);
      expect(a.merchant, 'Groww');
      expect(await rules(), isEmpty);
      final b = await row('b');
      expect(b.categoryId, ids['transfers']);
      expect(b.status, 'review');
    });

    test('a refused edit writes nothing', () async {
      final t = await store('a', 'Groww');
      await expectLater(
        container
            .read(transactionsProvider.notifier)
            .edit(
              t,
              direction: t.direction,
              amountText: '450',
              currency: 'INR',
              merchant: '   ',
              categoryId: ids['investments'],
              date: DateTime(2026, 10, 18),
            ),
        throwsA(isA<TransactionInputError>()),
      );
      expect((await row('a')).status, 'review');
      expect(await rules(), isEmpty);
    });
  });

  test('a learned rule routes the next paste; removing it restores the '
      'parser category', () async {
    Future<PasteOutcome> paste(String body) => container
        .read(pasteSmsCommandProvider.notifier)
        .paste(sender: 'VM-HDFCBK-T', body: body);

    expect(await paste(_swiggy), PasteOutcome.added);
    final first = (await db.select(db.transactions).get()).single;
    expect(first.categoryId, ids['food']);
    await command().pick(first.id, ids['investments']!);

    expect(await paste(_swiggyAgain), PasteOutcome.added);
    final second = await (db.select(
      db.transactions,
    )..where((t) => t.id.isNotValue(first.id))).getSingle();
    expect(second.categoryId, ids['investments']);
    expect(second.status, 'review');

    final rule = (await rules()).single;
    await container
        .read(merchantRulesCommandProvider.notifier)
        .remove(rule.merchantKey);
    // Clear the ledger so the same text imports again.
    await db.delete(db.transactions).go();
    expect(await paste(_swiggyAgain), PasteOutcome.added);
    expect(
      (await db.select(db.transactions).get()).single.categoryId,
      ids['food'],
    );
    expect(await rules(), isEmpty);
  });
}
