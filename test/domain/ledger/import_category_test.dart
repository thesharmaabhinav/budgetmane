import 'package:budgetmane/domain/ledger/model/category.dart';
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

  test('no transfers category is a StateError', () {
    expect(
      () => resolveImportCategoryId('nope', [_category('food')]),
      throwsStateError,
    );
  });
}
