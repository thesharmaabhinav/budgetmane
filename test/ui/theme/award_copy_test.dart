import 'package:budgetmane/domain/game/model/catalog.dart';
import 'package:budgetmane/l10n/app_localizations.dart';
import 'package:budgetmane/ui/theme/award_copy.dart';
import 'package:budgetmane/ui/theme/award_icons.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppLocalizations l10n;

  setUpAll(() async {
    l10n = await AppLocalizations.delegate.load(const Locale('en'));
  });

  test('every catalog id has a title, a condition and a glyph', () {
    final titles = <String>{};
    for (final id in GameCatalog.awardIds) {
      final copy = AwardCopy.of(l10n, id);
      expect(copy.title, isNotEmpty, reason: id);
      expect(copy.condition, isNotEmpty, reason: id);
      expect(AwardCopy.title(l10n, id), copy.title, reason: id);
      expect(AwardIcons.of(id), isA<IconData>(), reason: id);
      titles.add(copy.title);
    }
    expect(titles, hasLength(GameCatalog.awardIds.length));
  });

  test('the parametrised ids carry their numbers', () {
    final numbered = {
      ...GameCatalog.logStreakAwards,
      ...GameCatalog.periodStreakAwards,
      ...GameCatalog.levelAwards,
    };
    for (final MapEntry(key: id, value: n) in numbered.entries) {
      final copy = AwardCopy.of(l10n, id);
      expect(copy.title, contains('$n'), reason: id);
      expect(copy.condition, contains('$n'), reason: id);
    }
    expect(AwardCopy.of(l10n, 'log-streak-7').title, '7-day streak');
    expect(
      AwardCopy.of(l10n, 'period-streak-3').condition,
      'One budget survived 3 periods in a row',
    );
    expect(AwardCopy.of(l10n, 'level-10').title, 'Level 10');
    expect(AwardCopy.of(l10n, 'first-log'), (
      title: 'First log',
      condition: 'Logged your first transaction',
    ));
  });

  test('an unknown id throws ArgumentError', () {
    expect(() => AwardCopy.of(l10n, 'not-an-award'), throwsArgumentError);
    expect(() => AwardIcons.of('not-an-award'), throwsArgumentError);
  });

  test('the summary heading is a plural', () {
    expect(l10n.gameAwardsUnlockedSummary(4), '4 awards unlocked');
    expect(l10n.gameAwardsUnlockedSummary(1), '1 award unlocked');
  });
}
