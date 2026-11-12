import 'package:budgetmane/domain/ledger/model/category.dart';
import 'package:budgetmane/domain/ledger/rules/category_picker_order.dart';
import 'package:flutter_test/flutter_test.dart';

Category _category(String name, {int? archivedAt}) => Category(
  id: 'id-$name',
  name: name,
  iconKey: 'house',
  colorToken: 'cat-food',
  slug: name.toLowerCase(),
  archivedAt: archivedAt,
);

List<String> _names(List<Category> list) => [for (final c in list) c.name];

void main() {
  final all = [
    _category('transfers'),
    _category('Investments'),
    _category('food'),
    _category('Bills'),
    _category('Old', archivedAt: 3),
    _category('Archived current', archivedAt: 4),
  ];

  test('budgeted categories come first, each group sorted by name', () {
    final order = categoryPickerOrder(all, {
      'id-Investments',
      'id-food',
    }, 'id-transfers');
    expect(_names(order.budgeted), ['food', 'Investments']);
    expect(_names(order.others), ['Bills', 'transfers']);
  });

  test('archived categories are left out, except the current one', () {
    final order = categoryPickerOrder(all, const {}, 'id-Archived current');
    expect(order.budgeted, isEmpty);
    expect(_names(order.others), [
      'Archived current',
      'Bills',
      'food',
      'Investments',
      'transfers',
    ]);
  });
}
