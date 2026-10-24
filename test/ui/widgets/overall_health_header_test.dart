import 'package:budgetmane/domain/budget/model/hp_band.dart';
import 'package:budgetmane/domain/budget/rules/display.dart';
import 'package:budgetmane/l10n/app_localizations.dart';
import 'package:budgetmane/ui/theme/app_colors.dart';
import 'package:budgetmane/ui/theme/app_typography.dart';
import 'package:budgetmane/ui/widgets/overall_health_header.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/budget_card_fixtures.dart';
import '../shell/shell_harness.dart' show english;

void main() {
  late AppLocalizations l10n;
  const colors = AppColors.light;
  const percentKey = ValueKey('percent');
  const bandKey = ValueKey('band');

  setUpAll(() async => l10n = await english());

  /// Pumps the header for [overall] the way `homeHealthProvider` derives
  /// its percent and band.
  Future<void> pump(WidgetTester tester, double overall) => tester.pumpWidget(
    budgetHarness(
      OverallHealthHeader(
        percent: healthPercent(overall),
        band: hpBandOf(overall),
        percentKey: percentKey,
        bandKey: bandKey,
      ),
    ),
  );

  Text textOf(WidgetTester tester, Key key) =>
      tester.widget<Text>(find.byKey(key));

  for (final (overall, percent, band, label, color) in [
    (0.62, '62%', HpBand.healthy, 'Healthy', colors.hpHealthy),
    (0.25, '25%', HpBand.low, 'Low', colors.hpLow),
    (-0.15, '0%', HpBand.debt, 'Debt', colors.hpDebt),
  ]) {
    testWidgets('$overall: $percent in ${band.name}, "$label" beside it', (
      tester,
    ) async {
      await pump(tester, overall);
      final p = textOf(tester, percentKey);
      expect(p.data, percent);
      expect(p.style!.color, color);
      expect(p.style!.fontSize, AppTypography.display.fontSize);
      final b = textOf(tester, bandKey);
      expect(b.data, label);
      expect(b.style!.color, colors.inkSecondary);
      expect(b.style!.fontSize, AppTypography.headline.fontSize);
      expect(find.text(l10n.budgetOverallTitle.toUpperCase()), findsOneWidget);
    });
  }

  testWidgets('TalkBack reads one header node', (tester) async {
    final handle = tester.ensureSemantics();
    await pump(tester, 0.62);
    final node = tester.getSemantics(find.byType(OverallHealthHeader));
    expect(node.label, 'Overall health, 62 percent, healthy');
    expect(node.flagsCollection.isHeader, isTrue);
    expect(
      find.bySemanticsLabel(l10n.budgetOverallTitle.toUpperCase()),
      findsNothing,
    );
    handle.dispose();
  });

  testWidgets('a negative value reads "in debt"', (tester) async {
    final handle = tester.ensureSemantics();
    await pump(tester, -0.4);
    expect(
      tester.getSemantics(find.byType(OverallHealthHeader)).label,
      l10n.budgetOverallSemantics(0, l10n.budgetBand('debt')),
    );
    handle.dispose();
  });
}
