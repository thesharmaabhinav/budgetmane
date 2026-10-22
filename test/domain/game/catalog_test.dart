import 'dart:io';

import 'package:budgetmane/domain/game/model/catalog.dart';
import 'package:flutter_test/flutter_test.dart';

/// The authority for every catalog value (read-only).
const _catalogPath =
    'BudgetBmad/_bmad-output/specs/spec-budgetmane/game-catalog.md';

void main() {
  final source = File(_catalogPath).readAsStringSync();

  /// The lines of the markdown section headed `## [heading]`.
  List<String> section(String heading) {
    final lines = source.split(RegExp(r'\r?\n'));
    final start = lines.indexOf('## $heading');
    expect(start, isNot(-1), reason: 'game-catalog.md has no "$heading"');
    final rest = lines.skip(start + 1);
    return rest.takeWhile((l) => !l.startsWith('## ')).toList();
  }

  test('the catalog is version 1', () {
    expect(GameCatalog.version, 1);
  });

  group('award ids', () {
    test('match game-catalog.md, in order', () {
      final ids = [
        for (final line in section('Awards'))
          if (RegExp(r'^\| `([a-z0-9-]+)` \|').firstMatch(line) case final m?)
            m.group(1)!,
      ];
      expect(ids, hasLength(18));
      expect(GameCatalog.awardIds, ids);
    });

    test('are the 18 catalog ids, unique and in order', () {
      expect(GameCatalog.awardIds, const [
        'first-log',
        'first-budget',
        'first-sms',
        'log-streak-7',
        'log-streak-30',
        'log-streak-100',
        'log-streak-365',
        'survivor',
        'period-streak-3',
        'period-streak-6',
        'period-streak-12',
        'untouched',
        'comeback',
        'full-house',
        'level-5',
        'level-10',
        'level-20',
        'level-30',
      ]);
      expect(GameCatalog.awardIds.toSet(), hasLength(18));
    });
  });

  group('award thresholds', () {
    /// The threshold in the Awards row of [id], from "≥ n" or "≥ 1".
    int thresholdOf(String id) {
      final row = section('Awards').firstWhere((l) => l.startsWith('| `$id` '));
      return int.parse(RegExp(r'≥ ([0-9.]+)').firstMatch(row)!.group(1)!);
    }

    test('log streaks are 7, 30, 100 and 365', () {
      expect(GameCatalog.logStreakAwards, const {
        'log-streak-7': 7,
        'log-streak-30': 30,
        'log-streak-100': 100,
        'log-streak-365': 365,
      });
      for (final MapEntry(:key, :value)
          in GameCatalog.logStreakAwards.entries) {
        expect(thresholdOf(key), value, reason: key);
      }
    });

    test('period streaks are 3, 6 and 12', () {
      expect(GameCatalog.periodStreakAwards, const {
        'period-streak-3': 3,
        'period-streak-6': 6,
        'period-streak-12': 12,
      });
      for (final MapEntry(:key, :value)
          in GameCatalog.periodStreakAwards.entries) {
        expect(thresholdOf(key), value, reason: key);
      }
    });

    test('levels are 5, 10, 20 and 30', () {
      expect(GameCatalog.levelAwards, const {
        'level-5': 5,
        'level-10': 10,
        'level-20': 20,
        'level-30': 30,
      });
      for (final MapEntry(:key, :value) in GameCatalog.levelAwards.entries) {
        expect(thresholdOf(key), value, reason: key);
      }
    });

    test('every threshold map key is a catalog id', () {
      for (final key in [
        ...GameCatalog.logStreakAwards.keys,
        ...GameCatalog.periodStreakAwards.keys,
        ...GameCatalog.levelAwards.keys,
      ]) {
        expect(GameCatalog.awardIds, contains(key));
      }
    });

    test('every thresholded catalog id has a threshold', () {
      for (final id in GameCatalog.awardIds) {
        final map = id.startsWith('log-streak-')
            ? GameCatalog.logStreakAwards
            : id.startsWith('period-streak-')
            ? GameCatalog.periodStreakAwards
            : id.startsWith('level-')
            ? GameCatalog.levelAwards
            : null;
        if (map != null) expect(map, contains(id), reason: id);
      }
    });

    test('untouched needs hpRatio ≥ 0.5', () {
      expect(GameCatalog.untouchedMinHpRatio, 0.5);
      final row = section('Awards')
          .firstWhere((l) => l.startsWith('| `untouched` '));
      expect(row, contains('`hpRatio` ≥ 0.5'));
    });

    test('full house needs ≥ 3 eligible budgets', () {
      expect(GameCatalog.fullHouseMinEligible, 3);
      expect(thresholdOf('full-house'), 3);
    });
  });

  group('XP sources', () {
    /// The XP column of the XP-sources row named [name].
    String xpOf(String name) {
      final row = section('XP sources')
          .firstWhere((l) => l.startsWith('| $name |'));
      return row.split('|')[2].trim();
    }

    test('match game-catalog.md', () {
      expect(GameCatalog.dayLoggedXp, 10);
      expect(GameCatalog.dayUnderBudgetXp, 10);
      expect(GameCatalog.periodCloseXp, 100);
      expect(GameCatalog.cleanSweepXp, 50);
      expect(GameCatalog.cleanSweepMinEligible, 2);

      expect(xpOf('Day logged'), '${GameCatalog.dayLoggedXp} per local date');
      expect(
        xpOf('Day under budget'),
        '⌊${GameCatalog.dayUnderBudgetXp} × share⌋ per local date',
      );
      expect(
        xpOf('Period close'),
        '⌊${GameCatalog.periodCloseXp} × share⌋ per calendar boundary',
      );
      expect(
        xpOf('Clean sweep'),
        '${GameCatalog.cleanSweepXp} per calendar boundary',
      );
      final sweep = section('XP sources')
          .firstWhere((l) => l.startsWith('| Clean sweep |'));
      expect(
        sweep,
        contains('≥ ${GameCatalog.cleanSweepMinEligible} eligible budgets'),
      );
    });

    test('the daily maximum is 20 and the per-boundary maximum is 150', () {
      expect(GameCatalog.dayLoggedXp + GameCatalog.dayUnderBudgetXp, 20);
      expect(GameCatalog.periodCloseXp + GameCatalog.cleanSweepXp, 150);
      expect(
        section('XP sources').join('\n'),
        contains('The daily maximum is 20, plus up to 150 per boundary'),
      );
    });
  });

  group('level curve', () {
    test('the factor is 50', () {
      expect(GameCatalog.levelXpFactor, 50);
      expect(
        section('Levels').join('\n'),
        contains('`${GameCatalog.levelXpFactor} × n × (n − 1)`'),
      );
    });

    test('gives the table in game-catalog.md', () {
      final lines = section('Levels').where((l) => l.startsWith('| ')).toList();
      List<int> cells(String line) => [
        for (final cell in line.split('|').skip(2))
          if (cell.trim().isNotEmpty)
            int.parse(cell.trim().replaceAll(',', '')),
      ];
      final levels = cells(lines.firstWhere((l) => l.startsWith('| Level ')));
      final totals = cells(
        lines.firstWhere((l) => l.startsWith('| Total XP ')),
      );
      expect(levels, const [2, 3, 5, 10, 20, 30]);
      expect(totals, const [100, 300, 1000, 4500, 19000, 43500]);
      for (var i = 0; i < levels.length; i++) {
        final n = levels[i];
        expect(GameCatalog.levelXpFactor * n * (n - 1), totals[i]);
      }
    });
  });
}
