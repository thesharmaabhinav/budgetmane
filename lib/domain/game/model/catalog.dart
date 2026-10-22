/// The game catalog (AD-8): every XP number, level-curve value, award id and
/// award threshold, in one versioned place.
///
/// `game-catalog.md` is the authority; `test/domain/game/catalog_test.dart`
/// checks every value here against it. Award ids are stable slugs and are
/// never reused. Bump [version] whenever a value changes.
abstract final class GameCatalog {
  /// The catalog version.
  static const version = 1;

  /// XP per local date on which a counted transaction was created.
  static const dayLoggedXp = 10;

  /// XP per ended local date, scaled by the share of eligible budgets under
  /// budget on it.
  static const dayUnderBudgetXp = 10;

  /// XP per final calendar boundary, scaled by the share of eligible budgets
  /// that survived the closing window.
  static const periodCloseXp = 100;

  /// XP per final calendar boundary at which every eligible budget survived,
  /// given at least [cleanSweepMinEligible] of them.
  static const cleanSweepXp = 50;

  /// The fewest eligible budgets a clean sweep needs.
  static const cleanSweepMinEligible = 2;

  /// Reaching level n takes `levelXpFactor × n × (n − 1)` total XP.
  static const levelXpFactor = 50;

  /// Every award id, in catalog order.
  static const awardIds = [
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
  ];

  /// The `logStreak` each `log-streak-*` award needs.
  static const logStreakAwards = {
    'log-streak-7': 7,
    'log-streak-30': 30,
    'log-streak-100': 100,
    'log-streak-365': 365,
  };

  /// The `periodStreak` each `period-streak-*` award needs.
  static const periodStreakAwards = {
    'period-streak-3': 3,
    'period-streak-6': 6,
    'period-streak-12': 12,
  };

  /// The level each `level-*` award needs.
  static const levelAwards = {
    'level-5': 5,
    'level-10': 10,
    'level-20': 20,
    'level-30': 30,
  };

  /// The lowest `hpRatio` at close that unlocks `untouched`.
  static const untouchedMinHpRatio = 0.5;

  /// The fewest eligible budgets, all survived at one boundary, that unlock
  /// `full-house`.
  static const fullHouseMinEligible = 3;
}
