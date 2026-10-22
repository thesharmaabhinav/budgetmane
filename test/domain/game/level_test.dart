import 'package:budgetmane/domain/game/rules/level.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('xpForLevel follows 50 × n × (n − 1)', () {
    expect(xpForLevel(1), 0);
    expect(xpForLevel(2), 100);
    expect(xpForLevel(3), 300);
    expect(xpForLevel(5), 1000);
    expect(xpForLevel(10), 4500);
    expect(xpForLevel(20), 19000);
    expect(xpForLevel(30), 43500);
    expect(() => xpForLevel(0), throwsArgumentError);
  });

  test('level is the largest n with xpForLevel(n) ≤ total XP', () {
    const table = {
      0: 1,
      99: 1,
      100: 2,
      299: 2,
      300: 3,
      1000: 5,
      2800: 8,
      3599: 8,
      4500: 10,
      19000: 20,
      43500: 30,
    };
    for (final MapEntry(key: xp, value: expected) in table.entries) {
      expect(level(xp), expected, reason: 'XP $xp');
    }
  });

  test('there is no level cap', () {
    expect(level(xpForLevel(200)), 200);
    expect(level(xpForLevel(200) - 1), 199);
  });

  test('at 3200 XP: 400 into level 8, 800 to the next', () {
    expect(level(3200), 8);
    expect(xpIntoLevel(3200), 400);
    expect(xpForNextLevel(3200), 800);
  });

  test('xpForNextLevel is 100 × level', () {
    for (final xp in [0, 99, 100, 300, 1000, 4500, 43500, 100000]) {
      expect(xpForNextLevel(xp), 100 * level(xp), reason: 'XP $xp');
      expect(xpIntoLevel(xp), inInclusiveRange(0, xpForNextLevel(xp) - 1));
    }
  });

  test('negative XP throws ArgumentError', () {
    expect(() => level(-1), throwsArgumentError);
    expect(() => xpIntoLevel(-1), throwsArgumentError);
    expect(() => xpForNextLevel(-1), throwsArgumentError);
  });
}
