import 'package:budgetmane/domain/ledger/model/category.dart';
import 'package:budgetmane/domain/ledger/model/merchant_rule.dart';
import 'package:budgetmane/domain/ledger/rules/import_category.dart';
import 'package:flutter_test/flutter_test.dart';

Category _category(String slug, {int? archivedAt}) => Category(
  id: 'id-$slug',
  name: slug,
  iconKey: slug,
  colorToken: 'cat-$slug',
  slug: slug,
  archivedAt: archivedAt,
);

void main() {
  final categories = [
    _category('food'),
    _category('travel', archivedAt: 5),
    _category('transfers'),
  ];

  test('an unarchived slug resolves to its category', () {
    expect(resolveImportCategoryId('food', categories), 'id-food');
  });

  test('an archived slug falls back to transfers', () {
    expect(resolveImportCategoryId('travel', categories), 'id-transfers');
  });

  test('an unknown slug falls back to transfers', () {
    expect(resolveImportCategoryId('nope', categories), 'id-transfers');
  });

  group('with merchant rules', () {
    final withInvestments = [...categories, _category('investments')];
    const rule = MerchantRule(
      merchantKey: 'groww',
      merchant: 'Groww',
      categoryId: 'id-investments',
      updatedAt: 1,
    );

    test('a rule for the merchant wins over the slug', () {
      expect(
        resolveImportCategoryId(
          'transfers',
          withInvestments,
          merchant: 'GROWW ',
          rules: const [rule],
        ),
        'id-investments',
      );
    });

    test('a rule for another merchant is ignored', () {
      expect(
        resolveImportCategoryId(
          'food',
          withInvestments,
          merchant: 'Swiggy',
          rules: const [rule],
        ),
        'id-food',
      );
    });

    test('a rule to an archived category falls back to the slug', () {
      expect(
        resolveImportCategoryId(
          'food',
          [...categories, _category('investments', archivedAt: 9)],
          merchant: 'Groww',
          rules: const [rule],
        ),
        'id-food',
      );
    });

    test('a rule to a missing category falls back to the slug', () {
      expect(
        resolveImportCategoryId(
          'nope',
          categories,
          merchant: 'Groww',
          rules: const [rule],
        ),
        'id-transfers',
      );
    });

    test('with no merchant the rules are not read', () {
      expect(
        resolveImportCategoryId('food', withInvestments, rules: const [rule]),
        'id-food',
      );
    });
  });

  test('no transfers category is a StateError', () {
    expect(
      () => resolveImportCategoryId('nope', [_category('food')]),
      throwsStateError,
    );
  });
}
