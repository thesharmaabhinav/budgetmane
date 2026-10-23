import 'package:budgetmane/domain/game/model/award_shelf_item.dart';
import 'package:budgetmane/domain/game/model/award_unlock.dart';
import 'package:budgetmane/domain/game/model/catalog.dart';
import 'package:budgetmane/state/game/awards_shelf_provider.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fixed_clock.dart';

void main() {
  final clock = FixedClock(0, offsetAt: fixedZone(ist));
  const t = 1800000000000;

  AwardShelfItem item(List<AwardShelfItem> items, String id) =>
      items.singleWhere((i) => i.awardId == id);

  test('no unlocks: 18 locked items in catalog order, none new', () {
    final items = shelfItems(const [], openedAt: null, clock: clock);
    expect([for (final i in items) i.awardId], GameCatalog.awardIds);
    expect(items.every((i) => !i.isUnlocked && !i.isNew), isTrue);
    expect(items.every((i) => i.unlockedOn == null), isTrue);
  });

  test('catalog order regardless of row order', () {
    final items = shelfItems(
      const [
        AwardUnlock(awardId: 'level-30', unlockedAt: t),
        AwardUnlock(awardId: 'first-log', unlockedAt: t + 5),
      ],
      openedAt: null,
      clock: clock,
    );
    expect([for (final i in items) i.awardId], GameCatalog.awardIds);
    expect(items.first.isUnlocked, isTrue);
    expect(items.last.isUnlocked, isTrue);
    expect(items.where((i) => i.isUnlocked), hasLength(2));
  });

  test('openedAt null: every unlocked award is new', () {
    final items = shelfItems(
      const [
        AwardUnlock(awardId: 'first-log', unlockedAt: t),
        AwardUnlock(awardId: 'survivor', unlockedAt: t + 1),
      ],
      openedAt: null,
      clock: clock,
    );
    expect(item(items, 'first-log').isNew, isTrue);
    expect(item(items, 'survivor').isNew, isTrue);
    expect(item(items, 'first-budget').isNew, isFalse);
  });

  test('new only when unlocked strictly after openedAt', () {
    final items = shelfItems(
      const [
        AwardUnlock(awardId: 'first-log', unlockedAt: t - 1),
        AwardUnlock(awardId: 'first-budget', unlockedAt: t),
        AwardUnlock(awardId: 'survivor', unlockedAt: t + 1),
      ],
      openedAt: t,
      clock: clock,
    );
    expect(item(items, 'first-log').isNew, isFalse);
    expect(item(items, 'first-budget').isNew, isFalse);
    expect(item(items, 'survivor').isNew, isTrue);
  });

  test('a non-catalog row is ignored', () {
    final items = shelfItems(
      const [
        AwardUnlock(awardId: 'retired-award', unlockedAt: t),
        AwardUnlock(awardId: 'first-log', unlockedAt: t),
      ],
      openedAt: null,
      clock: clock,
    );
    expect(items, hasLength(18));
    expect(items.where((i) => i.isUnlocked), hasLength(1));
    expect(items.any((i) => i.awardId == 'retired-award'), isFalse);
  });

  test('unlockedOn is the local wall clock', () {
    // 2026-10-22 20:00 UTC is 2026-10-23 01:30 in IST.
    final at = DateTime.utc(2026, 10, 22, 20).millisecondsSinceEpoch;
    final items = shelfItems(
      [AwardUnlock(awardId: 'first-log', unlockedAt: at)],
      openedAt: null,
      clock: clock,
    );
    final on = item(items, 'first-log').unlockedOn!;
    expect(
      (on.year, on.month, on.day, on.hour, on.minute),
      (2026, 10, 23, 1, 30),
    );
    expect(item(items, 'first-log').unlockedAt, at);
  });

  test('AwardShelfItem has value equality', () {
    const a = AwardShelfItem(
      awardId: 'first-log',
      unlockedAt: 1,
      unlockedOn: null,
      isNew: true,
    );
    const b = AwardShelfItem(
      awardId: 'first-log',
      unlockedAt: 1,
      unlockedOn: null,
      isNew: true,
    );
    expect(a, b);
    expect(a.hashCode, b.hashCode);
    expect(a.isUnlocked, isTrue);
    expect(a.toString(), contains('first-log'));
  });
}
