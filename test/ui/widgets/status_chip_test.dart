import 'package:budgetmane/domain/budget/model/period_status.dart';
import 'package:budgetmane/l10n/app_localizations.dart';
import 'package:budgetmane/ui/theme/app_colors.dart';
import 'package:budgetmane/ui/theme/app_tokens.dart';
import 'package:budgetmane/ui/theme/app_typography.dart';
import 'package:budgetmane/ui/widgets/status_chip.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../support/budget_card_fixtures.dart';
import '../../support/contrast.dart';
import '../shell/shell_harness.dart' show english;

void main() {
  late AppLocalizations l10n;

  setUpAll(() async => l10n = await english());

  final colors = AppColors.light;
  final cases = {
    PeriodStatus.survived: (
      PhosphorIconsRegular.checkCircle,
      colors.hpHealthy,
      'Survived',
    ),
    PeriodStatus.debt: (
      PhosphorIconsRegular.warningCircle,
      colors.hpDebt,
      'Debt',
    ),
    PeriodStatus.partial: (
      PhosphorIconsRegular.circleHalf,
      colors.inkSecondary,
      'Partial',
    ),
    PeriodStatus.inGrace: (
      PhosphorIconsRegular.hourglassMedium,
      colors.inkSecondary,
      'In grace',
    ),
  };

  for (final MapEntry(key: status, value: (icon, iconColor, label))
      in cases.entries) {
    testWidgets('$status: its glyph in its color and "$label" in meta, '
        'inkPrimary, on a surfaceRaised2 pill', (tester) async {
      await tester.pumpWidget(budgetHarness(StatusChip(status: status)));
      final glyph = tester.widget<Icon>(find.byType(Icon));
      expect(glyph.icon, icon);
      expect(glyph.color, iconColor);
      expect(glyph.size, AppIconSize.small.value);

      final text = tester.widget<Text>(find.byType(Text));
      expect(text.data, label);
      expect(text.style!.color, colors.inkPrimary);
      expect(text.style!.fontSize, AppTypography.meta.fontSize);

      final box = tester.widget<DecoratedBox>(
        find
            .descendant(
              of: find.byType(StatusChip),
              matching: find.byType(DecoratedBox),
            )
            .first,
      );
      final decoration = box.decoration as BoxDecoration;
      expect(decoration.color, colors.surfaceRaised2);
      expect(decoration.borderRadius, BorderRadius.circular(AppRadius.full));
    });
  }

  test('the labels come from l10n', () {
    expect(l10n.budgetStatusSurvived, 'Survived');
    expect(l10n.budgetStatusDebt, 'Debt');
    expect(l10n.budgetStatusPartial, 'Partial');
    expect(l10n.budgetStatusInGrace, 'In grace');
  });

  test('chip text reaches 4.5:1 on surfaceRaised2 in every theme', () {
    for (final c in [AppColors.light, AppColors.dark, AppColors.amoled]) {
      expect(
        contrastRatio(c.inkPrimary, c.surfaceRaised2),
        greaterThanOrEqualTo(4.5),
      );
    }
  });
}
