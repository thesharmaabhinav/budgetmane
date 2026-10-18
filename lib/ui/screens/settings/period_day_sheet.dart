import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_tokens.dart';
import '../../theme/app_typography.dart';
import '../../widgets/sheets/app_sheet.dart';
import 'settings_sheet_parts.dart';

/// Opens the period start day picker; completes with the tapped day, or
/// `null` when dismissed.
Future<int?> showPeriodDaySheet(BuildContext context, {required int current}) =>
    showAppSheet<int>(
      context: context,
      isScrollControlled: true,
      builder: (_) => PeriodDaySheet(current: current),
    );

/// A seven-column grid of the days 1–31, with a hint that short months use
/// their last day.
class PeriodDaySheet extends StatelessWidget {
  const PeriodDaySheet({super.key, required this.current});

  static const int columns = 7;
  static const int lastDay = 31;

  /// The day currently stored, shown selected.
  final int current;

  /// The key of the cell for [day], for tests.
  static Key dayKey(int day) => ValueKey('periodDay$day');

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final rows = (lastDay / columns).ceil();
    return SingleChildScrollView(
      padding: settingsSheetPadding(context)
          .copyWith(left: AppSpacing.s3, right: AppSpacing.s3),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s2),
            child: SettingsSheetTitle(l10n.settingsPeriodStartDay),
          ),
          const SizedBox(height: AppSpacing.s4),
          for (var r = 0; r < rows; r++)
            Row(
              children: [
                for (var c = 0; c < columns; c++)
                  Expanded(
                    child: AspectRatio(
                      aspectRatio: 1,
                      child: switch (r * columns + c + 1) {
                        final day when day <= lastDay => _DayCell(
                          key: dayKey(day),
                          day: day,
                          selected: day == current,
                        ),
                        _ => const SizedBox.shrink(),
                      },
                    ),
                  ),
              ],
            ),
          const SizedBox(height: AppSpacing.s3),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s2),
            child: Text(
              l10n.settingsPeriodStartDayHint,
              style: AppTypography.meta.copyWith(color: colors.inkSecondary),
            ),
          ),
        ],
      ),
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({super.key, required this.day, required this.selected});

  final int day;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final text = day.toString();
    void pick() => Navigator.of(context).pop(day);
    return Semantics(
      button: true,
      selected: selected,
      label: text,
      excludeSemantics: true,
      onTap: pick,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.s1 / 2),
        child: Material(
          color: selected ? colors.ember : colors.surfaceRaised2,
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: pick,
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  text,
                  style: AppTypography.headline.copyWith(
                    color: selected ? colors.onEmber : colors.inkPrimary,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
