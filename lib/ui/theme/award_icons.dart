import 'package:flutter/widgets.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../domain/game/model/catalog.dart';

/// The Phosphor Fill glyph each award's medal shows.
abstract final class AwardIcons {
  /// The glyph for award [awardId].
  ///
  /// Throws [ArgumentError] when [awardId] is not in `GameCatalog.awardIds`.
  static IconData of(String awardId) {
    if (!GameCatalog.awardIds.contains(awardId)) {
      throw ArgumentError.value(
        awardId,
        'awardId',
        'is not a catalog award id',
      );
    }
    if (GameCatalog.logStreakAwards.containsKey(awardId)) {
      return PhosphorIconsFill.fire;
    }
    if (GameCatalog.periodStreakAwards.containsKey(awardId)) {
      return PhosphorIconsFill.calendarCheck;
    }
    if (GameCatalog.levelAwards.containsKey(awardId)) {
      return PhosphorIconsFill.star;
    }
    return switch (awardId) {
      'first-log' => PhosphorIconsFill.receipt,
      'first-budget' => PhosphorIconsFill.heart,
      'first-sms' => PhosphorIconsFill.chatText,
      'survivor' => PhosphorIconsFill.shieldCheck,
      'untouched' => PhosphorIconsFill.sparkle,
      'comeback' => PhosphorIconsFill.arrowUUpLeft,
      'full-house' => PhosphorIconsFill.house,
      _ => throw ArgumentError.value(awardId, 'awardId', 'has no glyph'),
    };
  }
}
