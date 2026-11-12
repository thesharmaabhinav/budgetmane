import 'package:budgetmane/domain/ledger/model/category_seed.dart';
import 'package:budgetmane/l10n/app_localizations.dart';
import 'package:budgetmane/ui/theme/category_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

void main() {
  test('the set holds the first eight seed glyphs, then sixteen extras; '
      'every seed glyph is in it', () {
    final keys = CategoryIcons.all.keys.toList();
    // The first eight seeds; Investments reuses the `piggyBank` extra.
    expect(keys.take(8), [for (final s in kCategorySeeds.take(8)) s.iconKey]);
    expect([
      for (final s in kCategorySeeds) s.iconKey,
    ], everyElement(isIn(keys)));
    expect(keys.skip(8), [
      'house',
      'car',
      'gasPump',
      'coffee',
      'gift',
      'graduationCap',
      'pawPrint',
      'barbell',
      'wrench',
      'lightning',
      'phone',
      'tShirt',
      'bus',
      'book',
      'gameController',
      'piggyBank',
    ]);
    expect(
      CategoryIcons.resolve('coffee').regular,
      PhosphorIconsRegular.coffee,
    );
    expect(CategoryIcons.resolve('coffee').fill, PhosphorIconsFill.coffee);
  });

  test('an unknown key resolves to the transfers glyph', () {
    final transfers = CategoryIcons.resolve(
      kCategorySeeds.singleWhere((s) => s.slug == kTransfersSlug).iconKey,
    );
    for (final key in ['', 'pizza', 'Coffee']) {
      expect(CategoryIcons.resolve(key), same(transfers), reason: key);
      expect(CategoryIcons.effectiveKey(key), CategoryIcons.fallbackKey);
    }
  });

  test('every icon key has its own TalkBack name', () async {
    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    final names = {
      for (final key in CategoryIcons.all.keys) l10n.categoriesIconName(key),
    };
    expect(names, hasLength(CategoryIcons.all.length));
    expect(names, isNot(contains(l10n.categoriesIconName('unknown'))));
  });
}
