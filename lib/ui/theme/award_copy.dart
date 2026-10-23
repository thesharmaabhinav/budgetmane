import '../../domain/game/model/catalog.dart';
import '../../l10n/app_localizations.dart';

/// An award's localized name and unlock condition.
typedef AwardCopyText = ({String title, String condition});

/// The localized copy of every catalog award.
abstract final class AwardCopy {
  /// The title and condition of award [awardId] in [l10n].
  ///
  /// Throws [ArgumentError] when [awardId] is not in `GameCatalog.awardIds`.
  static AwardCopyText of(AppLocalizations l10n, String awardId) {
    if (!GameCatalog.awardIds.contains(awardId)) {
      throw ArgumentError.value(
        awardId,
        'awardId',
        'is not a catalog award id',
      );
    }
    final logStreak = GameCatalog.logStreakAwards[awardId];
    if (logStreak != null) {
      return (
        title: l10n.gameAwardLogStreakTitle(logStreak),
        condition: l10n.gameAwardLogStreakCondition(logStreak),
      );
    }
    final periodStreak = GameCatalog.periodStreakAwards[awardId];
    if (periodStreak != null) {
      return (
        title: l10n.gameAwardPeriodStreakTitle(periodStreak),
        condition: l10n.gameAwardPeriodStreakCondition(periodStreak),
      );
    }
    final level = GameCatalog.levelAwards[awardId];
    if (level != null) {
      return (
        title: l10n.gameAwardLevelTitle(level),
        condition: l10n.gameAwardLevelCondition(level),
      );
    }
    return switch (awardId) {
      'first-log' => (
        title: l10n.gameAwardFirstLogTitle,
        condition: l10n.gameAwardFirstLogCondition,
      ),
      'first-budget' => (
        title: l10n.gameAwardFirstBudgetTitle,
        condition: l10n.gameAwardFirstBudgetCondition,
      ),
      'first-sms' => (
        title: l10n.gameAwardFirstSmsTitle,
        condition: l10n.gameAwardFirstSmsCondition,
      ),
      'survivor' => (
        title: l10n.gameAwardSurvivorTitle,
        condition: l10n.gameAwardSurvivorCondition,
      ),
      'untouched' => (
        title: l10n.gameAwardUntouchedTitle,
        condition: l10n.gameAwardUntouchedCondition,
      ),
      'comeback' => (
        title: l10n.gameAwardComebackTitle,
        condition: l10n.gameAwardComebackCondition,
      ),
      'full-house' => (
        title: l10n.gameAwardFullHouseTitle,
        condition: l10n.gameAwardFullHouseCondition,
      ),
      _ => throw ArgumentError.value(awardId, 'awardId', 'has no copy'),
    };
  }

  /// The title of award [awardId] in [l10n].
  static String title(AppLocalizations l10n, String awardId) =>
      of(l10n, awardId).title;
}
