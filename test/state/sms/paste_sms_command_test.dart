import 'package:budgetmane/data/db/app_database.dart';
import 'package:budgetmane/data/errors/data_error.dart';
import 'package:budgetmane/domain/ledger/model/period_totals.dart';
import 'package:budgetmane/domain/ledger/model/transaction_direction.dart';
import 'package:budgetmane/domain/money/model/money.dart';
import 'package:budgetmane/state/categories/categories_provider.dart';
import 'package:budgetmane/state/clock_provider.dart';
import 'package:budgetmane/state/database_provider.dart';
import 'package:budgetmane/state/ledger/ledger_provider.dart';
import 'package:budgetmane/state/sms/inbox_provider.dart';
import 'package:budgetmane/state/sms/paste_sms_command.dart';
import 'package:budgetmane/state/transactions/transactions_provider.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../data/repositories/transaction_repository_test.dart'
    show failTransactionWrites;
import '../../support/fixed_clock.dart';
import '../../support/test_database.dart';

/// A UPI debit to Swiggy: parses as `food`.
const _body =
    'Rs.250.00 debited from A/c XX4521 on 12-10-26 to VPA swiggy@icici. '
    'UPI Ref 628512341111. Not you? Call the number on your card.';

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
    ids = {for (final c in await db.select(db.categories).get()) c.slug: c.id};
  });

  tearDown(() async {
    container.dispose();
    await db.close();
  });

  Future<PasteOutcome> paste({
    String sender = 'VM-HDFCBK-T',
    String body = _body,
  }) => container
      .read(pasteSmsCommandProvider.notifier)
      .paste(sender: sender, body: body);

  Future<List<TransactionRow>> rows() => db.select(db.transactions).get();

  test('a parsable message is added to review, dated now', () async {
    expect(await paste(), PasteOutcome.added);
    final row = (await rows()).single;
    expect(row.origin, 'paste');
    expect(row.status, 'review');
    expect(row.senderKey, 'HDFCBK');
    expect(row.occurredAt, now);
    expect(row.createdAt, now);
    expect(row.capturedAt, isNull);
    expect(row.rawBody, _body);
    expect(row.categoryId, ids['food']);
    expect(row.amountMinor, 25000);
  });

  test('pasting it again is alreadyInInbox', () async {
    await paste();
    expect(await paste(body: '  $_body\r\n'), PasteOutcome.alreadyInInbox);
    expect(await rows(), hasLength(1));
  });

  test('a stored row out of review is alreadyImported', () async {
    await paste();
    await db
        .update(db.transactions)
        .write(const TransactionsCompanion(status: Value('manual')));
    expect(await paste(), PasteOutcome.alreadyImported);
    expect(await rows(), hasLength(1));
  });

  test('an unreadable message stores nothing', () async {
    expect(await paste(body: 'Hello there'), PasteOutcome.unreadable);
    expect(await paste(body: '   \n '), PasteOutcome.unreadable);
    expect(await rows(), isEmpty);
  });

  test('with no sender, the generic patterns read it', () async {
    expect(await paste(sender: ''), PasteOutcome.added);
    expect((await rows()).single.senderKey, isNull);
  });

  test('a Groww debit with no merchant rule lands in Investments', () async {
    const groww =
        'Rs.1500.00 debited from A/c XX4521 on 12-10-26 to VPA '
        'groww.brk@validicici. UPI Ref 628512342222.';
    expect(await paste(body: groww), PasteOutcome.added);
    expect((await rows()).single.categoryId, ids['investments']);
  });

  test('an archived parsed slug lands in transfers', () async {
    await container.read(categoryRepositoryProvider).archive(ids['food']!, 1);
    expect(await paste(), PasteOutcome.added);
    expect((await rows()).single.categoryId, ids['transfers']);
  });

  test('a failed write propagates a DataError', () async {
    await failTransactionWrites(db);
    await expectLater(paste(), throwsA(isA<DataError>()));
    expect(await rows(), isEmpty);
  });

  test('a review row leaves periodTotalsProvider unchanged', () async {
    await container
        .read(transactionRepositoryProvider)
        .addManual(
          direction: TransactionDirection.debit,
          amount: Money(45000, 'INR'),
          merchant: 'Zomato',
          categoryId: ids['food']!,
          occurredAt: now,
          createdAtUtcMs: now,
        );
    final sub = container.listen(periodTotalsProvider, (_, _) {});
    addTearDown(sub.close);
    await pumpEventQueue();
    final before = sub.read().requireValue;
    expect(before, PeriodTotals(debits: [Money(45000, 'INR')]));

    expect(await paste(), PasteOutcome.added);
    await pumpEventQueue();
    expect(sub.read().requireValue, before);
  });

  test('inboxProvider lists the review rows', () async {
    final sub = container.listen(inboxProvider, (_, _) {});
    addTearDown(sub.close);
    await paste();
    await pumpEventQueue();
    final items = sub.read().requireValue;
    expect(items, hasLength(1));
    expect(items.single.item.transaction.merchant, isNotEmpty);
  });
}
