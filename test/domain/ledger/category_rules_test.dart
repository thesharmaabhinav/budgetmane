import 'package:budgetmane/domain/errors/model/category_errors.dart';
import 'package:budgetmane/domain/ledger/model/category.dart';
import 'package:budgetmane/domain/ledger/model/category_seed.dart';
import 'package:budgetmane/domain/ledger/rules/category_rules.dart';
import 'package:flutter_test/flutter_test.dart';

Category cat(String slug, {String? name, int? archivedAt}) => Category(
  id: 'id-$slug',
  name: name ?? slug,
  iconKey: 'house',
  colorToken: 'cat-rose',
  slug: slug,
  archivedAt: archivedAt,
);

final seedSlugs = [for (final s in kCategorySeeds) s.slug];

void main() {
  group('Category', () {
    test('rejects a blank name', () {
      expect(
        () => cat('x', name: '   '),
        throwsA(isA<EmptyCategoryNameError>()),
      );
      expect(() => cat('x', name: ''), throwsA(isA<EmptyCategoryNameError>()));
    });

    test('isArchived, copyWith and equality', () {
      final c = cat('food', name: 'Food');
      expect(c.isArchived, isFalse);
      final archived = c.copyWith(archivedAt: 5);
      expect(archived.isArchived, isTrue);
      expect(archived.slug, 'food');
      expect(archived.copyWith(clearArchivedAt: true), c);
      expect(c.copyWith(name: 'Eats').name, 'Eats');
      expect(cat('food', name: 'Food'), c);
      expect(cat('food', name: 'Food').hashCode, c.hashCode);
      expect(c == archived, isFalse);
      expect(
        () => c.copyWith(name: ' '),
        throwsA(isA<EmptyCategoryNameError>()),
      );
    });
  });

  group('kCategorySeeds', () {
    test('are the eight Kharcha categories in order, then Investments', () {
      expect(seedSlugs, [
        'food',
        'groceries',
        'travel',
        'bills',
        'shopping',
        'health',
        'entertainment',
        'transfers',
        'investments',
      ]);
      expect(
        [for (final s in kCategorySeeds) s.name],
        [
          'Food & dining',
          'Groceries',
          'Travel',
          'Bills',
          'Shopping',
          'Health',
          'Entertainment',
          'Transfers',
          'Investments',
        ],
      );
      for (final s in kCategorySeeds.take(8)) {
        expect(s.colorToken, 'cat-${s.slug}');
      }
      final investments = kCategorySeeds.last;
      expect(investments.iconKey, 'piggyBank');
      expect(investments.colorToken, 'cat-emerald');
      expect(kTransfersSlug, 'transfers');
      expect(kInvestmentsSlug, 'investments');
    });
  });

  group('slugFor', () {
    test('lowercases and dashes runs of other characters', () {
      expect(slugFor('Coffee', const []), 'coffee');
      expect(slugFor('  Eating Out!! ', const []), 'eating-out');
      expect(slugFor('Kids & School', const []), 'kids-school');
      expect(slugFor('--a--b--', const []), 'a-b');
      expect(slugFor('Café 2', const []), 'caf-2');
    });

    test('a clash appends -2, -3 and so on (matrix: slug clash)', () {
      expect(slugFor('Food', seedSlugs), 'food-2');
      expect(slugFor('Food!', [...seedSlugs, 'food-2']), 'food-3');
    });

    test('a non-ASCII name becomes category (matrix: non-ASCII)', () {
      expect(slugFor('खाना', const []), 'category');
      expect(slugFor('खाना', ['category']), 'category-2');
      expect(slugFor('!!!', ['category', 'category-2']), 'category-3');
    });
  });

  group('checkCategoryName', () {
    final others = [
      cat('groceries', name: 'Groceries'),
      cat('old', name: 'Old', archivedAt: 1),
    ];

    test('returns the trimmed name', () {
      expect(checkCategoryName('  Trips ', others), 'Trips');
    });

    test('a blank name throws EmptyCategoryNameError (matrix: empty)', () {
      expect(
        () => checkCategoryName('   ', others),
        throwsA(isA<EmptyCategoryNameError>()),
      );
    });

    test('a name taken ignoring case throws (matrix: duplicate)', () {
      expect(
        () => checkCategoryName('groceries', others),
        throwsA(
          isA<DuplicateCategoryNameError>().having(
            (e) => e.name,
            'name',
            'groceries',
          ),
        ),
      );
      expect(
        () => checkCategoryName(' OLD ', others),
        throwsA(isA<DuplicateCategoryNameError>()),
        reason: 'archived names count',
      );
    });
  });

  group('checkCanRemove', () {
    Matcher refused(CategoryRemovalReason reason) => throwsA(
      isA<CategoryRemovalRefusedError>().having(
        (e) => e.reason,
        'reason',
        reason,
      ),
    );

    test('refuses transfers (matrix: archive transfers)', () {
      final all = [cat('transfers'), cat('food')];
      expect(
        () => checkCanRemove(all.first, all),
        refused(CategoryRemovalReason.transfers),
      );
    });

    test('refuses the last unarchived category (matrix: archive last)', () {
      final all = [cat('food'), cat('travel', archivedAt: 1)];
      expect(
        () => checkCanRemove(all.first, all),
        refused(CategoryRemovalReason.lastActive),
      );
    });

    test('allows another active one, or an archived one', () {
      final all = [cat('food'), cat('travel'), cat('old', archivedAt: 1)];
      checkCanRemove(all[0], all);
      checkCanRemove(all[2], [all[0], all[2]]);
    });
  });
}
