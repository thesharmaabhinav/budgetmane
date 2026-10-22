import 'package:budgetmane/data/db/app_database.dart';
import 'package:budgetmane/data/errors/data_error.dart';
import 'package:budgetmane/data/repositories/category_repository.dart';
import 'package:budgetmane/data/repositories/transaction_repository.dart';
import 'package:budgetmane/domain/errors/model/empty_merchant_error.dart';
import 'package:budgetmane/domain/ledger/model/transaction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_direction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_origin.dart';
import 'package:budgetmane/domain/ledger/model/transaction_status.dart';
import 'package:budgetmane/domain/money/model/money.dart';
import 'package:budgetmane/domain/parsing/model/parsed_sms.dart';
import 'package:budgetmane/domain/parsing/model/sms_import.dart';
import 'package:budgetmane/domain/parsing/rules/source_hash.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:uuid/uuid.dart';

import '../../support/test_database.dart';
import 'transaction_repository_test.dart'
    show failTransactionUpdates, failTransactionWrites;

const _body =
    'Rs.250.00 debited from A/c XX4521 on 12-10-26 to VPA swiggy@icici. '
    'UPI Ref 628512341111.';

/// [_body] with its whitespace changed: CRLF line breaks and extra spaces.
const _bodyReflowed =
    '  Rs.250.00 debited from A/c XX4521 on 12-10-26\r\nto VPA   '
    'swiggy@icici.\r\nUPI Ref 628512341111.  ';

ParsedSms _parsed({String merchant = 'Swiggy'}) => ParsedSms(
  amount: Money(25000, 'INR'),
  direction: TransactionDirection.debit,
  merchant: merchant,
  categorySlug: 'food',
  confidence: 0.95,
);

void main() {
  late AppDatabase db;
  late TransactionRepository repository;
  late String food;
  const now = 1760000000000;

  setUp(() async {
    db = openTestDatabase();
    repository = TransactionRepository(db, const Uuid());
    await CategoryRepository(db, const Uuid()).seedIfEmpty();
    food = (await db.select(db.categories).get())
        .singleWhere((c) => c.slug == 'food')
        .id;
  });

  tearDown(() => db.close());

  Future<ImportResult> paste({
    String sender = 'VM-HDFCBK-T',
    String body = _body,
    int nowMs = now,
    ParsedSms? parsed,
  }) => repository.importSms(
    PasteImport(
      rawSender: sender,
      body: body,
      parsed: parsed ?? _parsed(),
      categoryId: food,
      nowMs: nowMs,
    ),
  );

  Future<ImportResult> capture({
    String senderKey = 'HDFCBK',
    String rawSender = 'VM-HDFCBK-T',
    String body = _body,
    int receivedAtMs = now - 60000,
    TransactionStatus status = TransactionStatus.auto,
    int nowMs = now,
    ParsedSms? parsed,
  }) => repository.importSms(
    CapturedImport(
      senderKey: senderKey,
      rawSender: rawSender,
      body: body,
      receivedAtMs: receivedAtMs,
      parsed: parsed ?? _parsed(),
      categoryId: food,
      status: status,
      nowMs: nowMs,
    ),
  );

  Future<List<TransactionRow>> rows() => db.select(db.transactions).get();

  group('paste', () {
    test('a new paste is stored as paste/review, dated now', () async {
      final result = await paste();
      expect(result, isA<Inserted>());
      final t = (result as Inserted).transaction;
      final row = (await rows()).single;
      expect(row.id, t.id);
      expect(row.origin, 'paste');
      expect(row.status, 'review');
      expect(row.senderKey, 'HDFCBK');
      expect(row.sender, 'VM-HDFCBK-T');
      expect(row.rawBody, _body);
      expect(row.occurredAt, now);
      expect(row.createdAt, now);
      expect(row.capturedAt, isNull);
      expect(row.sourceHash, pasteSourceHash('VM-HDFCBK-T', _body));
      expect(row.amountMinor, 25000);
      expect(row.currency, 'INR');
      expect(row.direction, 'debit');
      expect(row.merchant, 'Swiggy');
      expect(row.categoryId, food);
    });

    test('keeps the raw body, not the normalized one', () async {
      await paste(body: _bodyReflowed);
      expect((await rows()).single.rawBody, _bodyReflowed);
    });

    test('pasting twice is a review Duplicate and stores one row', () async {
      await paste();
      final second = await paste(nowMs: now + 1000);
      expect(second, isA<Duplicate>());
      expect((second as Duplicate).existingStatus, TransactionStatus.review);
      expect(await rows(), hasLength(1));
    });

    test('a body differing only in whitespace matches by content', () async {
      await paste();
      // Another raw header with the same key: a different paste hash, so
      // only the content match can catch it.
      final second = await paste(sender: 'JD-HDFCBK-S', body: _bodyReflowed);
      expect(second, isA<Duplicate>());
      expect((second as Duplicate).existingStatus, TransactionStatus.review);
      expect(await rows(), hasLength(1));
    });

    test('with no sender, twice: one row, matched by sourceHash', () async {
      final first = await paste(sender: '');
      final second = await paste(sender: '  ');
      expect(first, isA<Inserted>());
      expect(second, isA<Duplicate>());
      final row = (await rows()).single;
      expect(row.senderKey, isNull);
      expect(row.sender, '');
    });

    test('an invalid sender has a null senderKey', () async {
      await paste(sender: '+919876543210');
      final row = (await rows()).single;
      expect(row.senderKey, isNull);
      expect(row.sender, '+919876543210');
    });

    test('after a captured auto import it is Duplicate(auto)', () async {
      await capture(status: TransactionStatus.auto);
      final result = await paste(body: _bodyReflowed);
      expect((result as Duplicate).existingStatus, TransactionStatus.auto);
      expect(await rows(), hasLength(1));
    });

    test('after a captured review import it is Duplicate(review)', () async {
      await capture(status: TransactionStatus.review);
      final result = await paste();
      expect((result as Duplicate).existingStatus, TransactionStatus.review);
      expect(await rows(), hasLength(1));
    });

    test('a DomainError writes nothing', () async {
      await expectLater(
        paste(parsed: _parsed(merchant: '  ')),
        throwsA(isA<EmptyMerchantError>()),
      );
      expect(await rows(), isEmpty);
    });

    test('a failed write is a DataError and writes nothing', () async {
      await failTransactionWrites(db);
      await expectLater(paste(), throwsA(isA<DataError>()));
      expect(await rows(), isEmpty);
    });
  });

  group('captured', () {
    test('with no paste row it is stored as sms, dated receivedAt', () async {
      final received = now - 60000;
      final result = await capture(
        receivedAtMs: received,
        status: TransactionStatus.review,
      );
      expect(result, isA<Inserted>());
      final row = (await rows()).single;
      expect(row.origin, 'sms');
      expect(row.status, 'review');
      expect(row.occurredAt, received);
      expect(row.capturedAt, received);
      expect(row.createdAt, now);
      expect(row.senderKey, 'HDFCBK');
      expect(row.sender, 'VM-HDFCBK-T');
      expect(row.sourceHash, capturedSourceHash('HDFCBK', _body, received));
    });

    test('capturedAt is never after now', () async {
      await capture(receivedAtMs: now + 5000);
      final row = (await rows()).single;
      expect(row.occurredAt, now + 5000);
      expect(row.capturedAt, now);
    });

    test('the same hash again is a Duplicate with no write', () async {
      await capture(status: TransactionStatus.auto);
      final before = await rows();
      final again = await capture(status: TransactionStatus.review);
      expect((again as Duplicate).existingStatus, TransactionStatus.auto);
      expect(await rows(), before);
    });

    test('it claims an unclaimed paste row', () async {
      final pasted =
          (await paste(nowMs: now - 3600000) as Inserted).transaction;
      final received = now - 60000;
      final result = await capture(receivedAtMs: received);
      expect(result, isA<Claimed>());
      final claimed = (result as Claimed).transaction;
      expect(claimed.id, pasted.id);
      final row = (await rows()).single;
      expect(row.origin, 'paste');
      expect(row.status, 'review');
      expect(row.sourceHash, capturedSourceHash('HDFCBK', _body, received));
      expect(row.capturedAt, received);
      expect(row.occurredAt, pasted.occurredAt);
      expect(row.createdAt, pasted.createdAt);
      expect(row.rawBody, pasted.rawBody);
      expect(row.sender, pasted.sender);
      expect(row.categoryId, pasted.categoryId);
      expect(claimed.sourceHash, row.sourceHash);
      expect(claimed.capturedAt, received);
    });

    test('a claim sets capturedAt to now when received is later', () async {
      await paste(nowMs: now - 1000);
      await capture(receivedAtMs: now + 9000);
      expect((await rows()).single.capturedAt, now);
    });

    test('a claim keeps a capturedAt the row already has', () async {
      final pasted = (await paste() as Inserted).transaction;
      await (db.update(db.transactions)..where((t) => t.id.equals(pasted.id)))
          .write(const TransactionsCompanion(capturedAt: Value(42)));
      await capture();
      expect((await rows()).single.capturedAt, 42);
    });

    test(
      'two identical captures after one paste: one claims, one inserts',
      () async {
        await paste(nowMs: now - 3600000);
        final first = await capture(receivedAtMs: now - 2000);
        final second = await capture(receivedAtMs: now - 1000);
        expect(first, isA<Claimed>());
        expect(second, isA<Inserted>());
        final all = await rows();
        expect(all, hasLength(2));
        expect(all.map((r) => r.origin), unorderedEquals(['paste', 'sms']));
      },
    );

    test('two identical captures with no paste: two rows', () async {
      expect(await capture(receivedAtMs: now - 2000), isA<Inserted>());
      expect(await capture(receivedAtMs: now - 1000), isA<Inserted>());
      expect(await rows(), hasLength(2));
    });

    test(
      'text differing from the paste only in whitespace still claims',
      () async {
        await paste();
        final result = await capture(body: _bodyReflowed);
        expect(result, isA<Claimed>());
        final row = (await rows()).single;
        expect(row.rawBody, _body);
      },
    );

    test('an ignored paste row is claimed and stays ignored', () async {
      final pasted = (await paste() as Inserted).transaction;
      await (db.update(db.transactions)..where((t) => t.id.equals(pasted.id)))
          .write(const TransactionsCompanion(status: Value('ignored')));
      final result = await capture();
      expect(result, isA<Claimed>());
      expect((result as Claimed).transaction.status, TransactionStatus.ignored);
      final row = (await rows()).single;
      expect(row.status, 'ignored');
      expect(row.origin, 'paste');
    });

    test('paste rows are claimed in (createdAt, id) order', () async {
      final older = (await paste(
        sender: 'VM-HDFCBK-T',
        nowMs: now - 5000,
      ) as Inserted).transaction;
      // A second paste row with the same content can exist only through a
      // raw header that differs, and only before the content match: insert
      // it directly.
      await db
          .into(db.transactions)
          .insert(
            TransactionsCompanion.insert(
              id: 'newer',
              direction: 'debit',
              amountMinor: 25000,
              currency: 'INR',
              merchant: 'Swiggy',
              categoryId: food,
              occurredAt: now - 1000,
              createdAt: now - 1000,
              origin: 'paste',
              status: 'review',
              sourceHash: Value(pasteSourceHash('HDFCBK', _body)),
              rawBody: const Value(_body),
              sender: const Value('HDFCBK'),
              senderKey: const Value('HDFCBK'),
            ),
          );
      final first = await capture(receivedAtMs: now - 900);
      expect((first as Claimed).transaction.id, older.id);
      final second = await capture(receivedAtMs: now - 800);
      expect((second as Claimed).transaction.id, 'newer');
      expect(await capture(receivedAtMs: now - 700), isA<Inserted>());
    });

    test('a paste row from another sender is not claimed', () async {
      await paste(sender: 'VM-ICICIB-T');
      expect(await capture(), isA<Inserted>());
      expect(await rows(), hasLength(2));
    });

    test('equal createdAt: the smaller id is claimed first', () async {
      // Inserted "b" first, so only the id tie-break picks "a".
      for (final id in ['b', 'a']) {
        await db
            .into(db.transactions)
            .insert(
              TransactionsCompanion.insert(
                id: id,
                direction: 'debit',
                amountMinor: 25000,
                currency: 'INR',
                merchant: 'Swiggy',
                categoryId: food,
                occurredAt: now - 1000,
                createdAt: now - 1000,
                origin: 'paste',
                status: 'review',
                sourceHash: Value(pasteSourceHash('HDFCBK $id', _body)),
                rawBody: const Value(_body),
                sender: Value('HDFCBK $id'),
                senderKey: const Value('HDFCBK'),
              ),
            );
      }
      final first = await capture(receivedAtMs: now - 900);
      expect((first as Claimed).transaction.id, 'a');
      final second = await capture(receivedAtMs: now - 800);
      expect((second as Claimed).transaction.id, 'b');
    });

    test('a DomainError building the row writes nothing', () async {
      await expectLater(
        capture(parsed: _parsed(merchant: '  ')),
        throwsA(isA<EmptyMerchantError>()),
      );
      expect(await rows(), isEmpty);
    });

    test(
      'a failed claim rolls back and leaves the paste row as it was',
      () async {
        await paste();
        final before = await rows();
        await failTransactionUpdates(db);
        await expectLater(capture(), throwsA(isA<DataError>()));
        expect(await rows(), before);
      },
    );
  });

  group('null senderKey (sourceHash only, AD-9)', () {
    test('a blank-sender paste after a captured import inserts', () async {
      await capture();
      expect(await paste(sender: ''), isA<Inserted>());
      expect(await rows(), hasLength(2));
    });

    test('a capture never claims a blank-sender paste row', () async {
      final pasted = (await paste(sender: '') as Inserted).transaction;
      expect(await capture(), isA<Inserted>());
      final all = await rows();
      expect(all, hasLength(2));
      final pasteRow = all.singleWhere((r) => r.id == pasted.id);
      expect(pasteRow.sourceHash, pasted.sourceHash);
      expect(pasteRow.capturedAt, isNull);
    });
  });

  group('paste status', () {
    test('a review copy wins over an older reviewed one', () async {
      await capture(
        receivedAtMs: now - 5000,
        nowMs: now - 2000,
        status: TransactionStatus.auto,
      );
      await capture(
        receivedAtMs: now - 4000,
        nowMs: now - 1000,
        status: TransactionStatus.review,
      );
      final result = await paste();
      expect((result as Duplicate).existingStatus, TransactionStatus.review);
      expect(await rows(), hasLength(2));
    });
  });

  group('watchReview', () {
    test('emits only review rows, newest first', () async {
      final older = (await paste(nowMs: now - 5000) as Inserted).transaction;
      await capture(
        body: 'INR 640.00 spent on Debit Card XX5566 at DMART',
        status: TransactionStatus.auto,
      );
      final newer = (await paste(
        sender: 'VM-ICICIB-T',
        nowMs: now,
      ) as Inserted).transaction;
      final review = await repository.watchReview().first;
      expect([for (final t in review) t.id], [newer.id, older.id]);
      expect(review.every((t) => t.origin == TransactionOrigin.paste), isTrue);
    });
  });

  group('review queue (Story 3.6)', () {
    Future<Transaction> pasted() async =>
        (await paste() as Inserted).transaction;

    Future<TransactionRow> rowOf(String id) =>
        (db.select(db.transactions)..where((t) => t.id.equals(id))).getSingle();

    Future<Transaction> manual() => repository.addManual(
      direction: TransactionDirection.debit,
      amount: Money(9900, 'INR'),
      merchant: 'Manual',
      categoryId: food,
      occurredAt: now,
      createdAtUtcMs: now,
    );

    test('setStatus writes only status and returns the prior row', () async {
      final t = await pasted();
      final before = await rowOf(t.id);
      final prior = await repository.setStatus(t.id, TransactionStatus.manual);
      expect(prior, t);
      expect(prior.status, TransactionStatus.review);
      final after = await rowOf(t.id);
      expect(after.status, 'manual');
      expect(after.copyWith(status: before.status), before);
    });

    test(
      'setStatus on an unknown id throws DataError and writes nothing',
      () async {
        final t = await pasted();
        await expectLater(
          repository.setStatus('nope', TransactionStatus.ignored),
          throwsA(isA<DataError>()),
        );
        expect((await rowOf(t.id)).status, 'review');
      },
    );

    test('setStatus refuses to move a manual entry out of manual', () async {
      final t = await manual();
      for (final status in [
        TransactionStatus.review,
        TransactionStatus.ignored,
        TransactionStatus.auto,
      ]) {
        await expectLater(
          repository.setStatus(t.id, status),
          throwsA(
            isA<DataError>().having((e) => e.cause, 'cause', isA<StateError>()),
          ),
        );
      }
      expect((await rowOf(t.id)).status, 'manual');
      // manual → manual is a no-op, not an error.
      await repository.setStatus(t.id, TransactionStatus.manual);
    });

    test('ignore then restore puts back the prior status', () async {
      final t = await pasted();
      final prior = await repository.setStatus(t.id, TransactionStatus.ignored);
      expect((await rowOf(t.id)).status, 'ignored');
      await repository.setStatus(prior.id, prior.status);
      expect((await rowOf(t.id)).status, 'review');
    });

    test('setStatus failing in storage throws DataError', () async {
      final t = await pasted();
      await failTransactionUpdates(db);
      await expectLater(
        repository.setStatus(t.id, TransactionStatus.manual),
        throwsA(isA<DataError>()),
      );
    });

    test(
      'delete keeps an import as ignored and returns it as it was',
      () async {
        final t = await pasted();
        final before = await rowOf(t.id);
        final deleted = await repository.delete(t.id);
        expect(deleted, t);
        final after = await rowOf(t.id);
        expect(after.status, 'ignored');
        expect(after.copyWith(status: before.status), before);
      },
    );

    test(
      'a deleted import never comes back: a re-paste is a duplicate',
      () async {
        final t = await pasted();
        await repository.delete(t.id);
        final again = await paste();
        expect(again, isA<Duplicate>());
        expect((again as Duplicate).existingStatus, TransactionStatus.ignored);
        expect(await rows(), hasLength(1));
      },
    );

    test('delete still hard-deletes a row without a sourceHash', () async {
      final t = await manual();
      await repository.delete(t.id);
      expect(await rows(), isEmpty);
    });

    test('updateManual with approve also sets status manual', () async {
      final t = await pasted();
      final updated = await repository.updateManual(
        t.id,
        direction: t.direction,
        amount: t.amount,
        merchant: 'Swiggy Instamart',
        categoryId: t.categoryId,
        occurredAt: t.occurredAt,
        approve: true,
      );
      expect(updated.status, TransactionStatus.manual);
      final row = await rowOf(t.id);
      expect(row.status, 'manual');
      expect(row.merchant, 'Swiggy Instamart');
      expect(row.origin, 'paste');
      expect(row.sourceHash, t.sourceHash);
      expect(row.rawBody, t.rawBody);
      expect(row.sender, t.sender);
      expect(row.senderKey, t.senderKey);
      expect(row.createdAt, t.createdAt);
    });

    test('updateManual without approve keeps the status', () async {
      final t = await pasted();
      await repository.updateManual(
        t.id,
        direction: t.direction,
        amount: t.amount,
        merchant: 'Other',
        categoryId: t.categoryId,
        occurredAt: t.occurredAt,
      );
      expect((await rowOf(t.id)).status, 'review');
    });

    test('watchReviewCount counts only review rows, live', () async {
      final counts = <int>[];
      final sub = repository.watchReviewCount().listen(counts.add);
      addTearDown(sub.cancel);
      await pumpEventQueue();
      expect(counts.last, 0);
      final t = await pasted();
      await paste(sender: 'VM-ICICIB-T', body: 'INR 640.00 spent at DMART');
      await capture(
        body: 'INR 99.00 spent at Uber',
        status: TransactionStatus.auto,
      );
      await manual();
      await pumpEventQueue();
      expect(counts.last, 2);
      await repository.setStatus(t.id, TransactionStatus.manual);
      await pumpEventQueue();
      expect(counts.last, 1);
    });
  });
}
