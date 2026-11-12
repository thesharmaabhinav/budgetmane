import 'package:budgetmane/data/db/app_database.dart';
import 'package:budgetmane/data/errors/data_error.dart';
import 'package:budgetmane/data/repositories/category_repository.dart';
import 'package:budgetmane/data/repositories/merchant_rule_repository.dart';
import 'package:budgetmane/domain/ledger/model/merchant_rule.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uuid/uuid.dart';

import '../../support/fixed_clock.dart';
import '../../support/test_database.dart';

void main() {
  late AppDatabase db;
  late MutableClock clock;
  late MerchantRuleRepository repository;
  late CategoryRepository categories;
  late Map<String, String> ids;

  setUp(() async {
    db = openTestDatabase();
    clock = MutableClock(1000);
    repository = MerchantRuleRepository(db, clock);
    categories = CategoryRepository(db, const Uuid());
    await categories.seedIfEmpty();
    ids = {for (final c in await categories.getAll()) c.slug: c.id};
  });

  tearDown(() => db.close());

  test('upsert stores a rule dated now; getAll sorts by merchant', () async {
    await repository.upsert(
      merchantKey: 'zerodha',
      merchant: 'Zerodha',
      categoryId: ids['bills']!,
    );
    clock.now = 2000;
    await repository.upsert(
      merchantKey: 'groww',
      merchant: 'Groww',
      categoryId: ids['shopping']!,
    );
    expect(await repository.getAll(), [
      MerchantRule(
        merchantKey: 'groww',
        merchant: 'Groww',
        categoryId: ids['shopping']!,
        updatedAt: 2000,
      ),
      MerchantRule(
        merchantKey: 'zerodha',
        merchant: 'Zerodha',
        categoryId: ids['bills']!,
        updatedAt: 1000,
      ),
    ]);
  });

  test('a re-pick replaces the rule for the key', () async {
    await repository.upsert(
      merchantKey: 'groww',
      merchant: 'Groww',
      categoryId: ids['shopping']!,
    );
    clock.now = 5000;
    await repository.upsert(
      merchantKey: 'groww',
      merchant: 'GROWW',
      categoryId: ids['bills']!,
    );
    expect(await repository.getAll(), [
      MerchantRule(
        merchantKey: 'groww',
        merchant: 'GROWW',
        categoryId: ids['bills']!,
        updatedAt: 5000,
      ),
    ]);
  });

  test('an unknown category is a DataError and writes nothing', () async {
    await expectLater(
      repository.upsert(
        merchantKey: 'groww',
        merchant: 'Groww',
        categoryId: 'nope',
      ),
      throwsA(isA<DataError>()),
    );
    expect(await repository.getAll(), isEmpty);
  });

  test('remove deletes the rule; a missing key is a DataError', () async {
    await repository.upsert(
      merchantKey: 'groww',
      merchant: 'Groww',
      categoryId: ids['shopping']!,
    );
    await repository.remove('groww');
    expect(await repository.getAll(), isEmpty);
    await expectLater(repository.remove('groww'), throwsA(isA<DataError>()));
  });

  test('watchAll re-emits on every change', () async {
    final emissions = <List<MerchantRule>>[];
    final sub = repository.watchAll().listen(emissions.add);
    await pumpEventQueue();
    await repository.upsert(
      merchantKey: 'groww',
      merchant: 'Groww',
      categoryId: ids['shopping']!,
    );
    await pumpEventQueue();
    await repository.remove('groww');
    await pumpEventQueue();
    await sub.cancel();
    expect([for (final e in emissions) e.length], [0, 1, 0]);
  });

  test('deleting an unused category cascades to its rules', () async {
    final investments = await categories.add(
      name: 'Investments',
      iconKey: 'house',
      colorToken: 'cat-bills',
    );
    await repository.upsert(
      merchantKey: 'groww',
      merchant: 'Groww',
      categoryId: investments.id,
    );
    await repository.upsert(
      merchantKey: 'swiggy',
      merchant: 'Swiggy',
      categoryId: ids['food']!,
    );
    await categories.delete(investments.id);
    expect(
      [for (final r in await repository.getAll()) r.merchantKey],
      ['swiggy'],
    );
  });
}
