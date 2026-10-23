import 'package:budgetmane/ui/theme/app_colors.dart';
import 'package:budgetmane/ui/theme/app_theme.dart';
import 'package:budgetmane/ui/theme/award_icons.dart';
import 'package:budgetmane/ui/widgets/award_medal.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/budget_card_fixtures.dart';
import '../../support/missing_badge_art.dart';

void main() {
  for (final size in [48.0, 120.0, 300.0]) {
    testWidgets(
      'without art, the fallback disc shows the glyph in brass at $size',
      (tester) async {
        await tester.pumpWidget(
          budgetHarness(
            withoutBadgeArt(
              Center(
                child: AwardMedal(awardId: 'first-log', size: size),
              ),
            ),
          ),
        );
        await settleBadgeArt(tester);
        expect(tester.getSize(find.byType(AwardMedal)), Size.square(size));
        final icon = tester.widget<Icon>(
          find.byIcon(AwardIcons.of('first-log')),
        );
        final colors = AppTheme.light.extension<AppColors>()!;
        expect(icon.color, colors.brass);
        final box = tester.widget<DecoratedBox>(
          find.descendant(
            of: find.byType(AwardMedal),
            matching: find.byType(DecoratedBox),
          ),
        );
        final decoration = box.decoration as BoxDecoration;
        expect(decoration.shape, BoxShape.circle);
        expect(decoration.color, colors.surfaceRaised2);
        expect(decoration.border!.top.color, colors.brass);
        expect(decoration.border!.top.width, AwardMedal.fallbackRim);
      },
    );
  }

  testWidgets('it reads as one image named after the award', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      budgetHarness(
        const Column(
          children: [
            AwardMedal(awardId: 'level-5', size: 80),
            AwardMedal(awardId: 'survivor', size: 80, locked: true),
          ],
        ),
      ),
    );
    expect(
      tester.getSemantics(find.byType(AwardMedal).first),
      matchesSemantics(label: 'Level 5', isImage: true),
    );
    expect(
      tester.getSemantics(find.byType(AwardMedal).last),
      matchesSemantics(label: 'Survivor, locked', isImage: true),
    );
    handle.dispose();
  });

  testWidgets('an unknown id throws', (tester) async {
    await tester.pumpWidget(
      budgetHarness(const AwardMedal(awardId: 'nope', size: 40)),
    );
    expect(tester.takeException(), isArgumentError);
  });

  testWidgets('without art, a locked fallback disc is muted, not brass', (
    tester,
  ) async {
    await tester.pumpWidget(
      budgetHarness(
        withoutBadgeArt(
          const AwardMedal(awardId: 'survivor', size: 80, locked: true),
        ),
      ),
    );
    await settleBadgeArt(tester);
    final colors = AppTheme.light.extension<AppColors>()!;
    final icon = tester.widget<Icon>(find.byIcon(AwardIcons.of('survivor')));
    expect(icon.color, isNot(colors.brass));
    expect(icon.color, colors.inkSecondary);
    final decoration =
        tester
                .widget<DecoratedBox>(
                  find.descendant(
                    of: find.byType(AwardMedal),
                    matching: find.byType(DecoratedBox),
                  ),
                )
                .decoration
            as BoxDecoration;
    expect(decoration.border!.top.color, isNot(colors.brass));
  });

  // flutter_tester cannot run FragmentProgram.fromAsset on this shader: it
  // renders with SkSL while the bundle holds only Vulkan stage data
  // ("does not contain appropriate runtime stage data for current backend
  // (SkSL)"). So this only checks that the shader compiled into the bundle.
  testWidgets('the medal shader is compiled into the asset bundle', (
    tester,
  ) async {
    final data = await tester.runAsync(
      () => rootBundle.load('assets/shaders/medal.frag'),
    );
    final bytes = data!.buffer.asUint8List(
      data.offsetInBytes,
      data.lengthInBytes,
    );
    // A compiled runtime stage, not the GLSL source.
    expect(String.fromCharCodes(bytes.sublist(4, 8)), 'IPLR');
  });

  testWidgets(
    'without art, a failing shader load keeps the fallback disc, caught',
    (tester) async {
      final original = AwardMedal.debugLoadProgram;
      addTearDown(() {
        AwardMedal.debugLoadProgram = original;
        AwardMedal.debugResetProgram();
      });
      var loads = 0;
      AwardMedal.debugLoadProgram = (_) async {
        loads++;
        throw Exception('no shader');
      };
      AwardMedal.debugResetProgram();

      await tester.pumpWidget(
        budgetHarness(
          withoutBadgeArt(const AwardMedal(awardId: 'first-log', size: 120)),
        ),
      );
      await settleBadgeArt(tester);

      expect(loads, 1);
      expect(tester.takeException(), isNull);
      expect(find.byIcon(AwardIcons.of('first-log')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(AwardMedal),
          matching: find.byType(CustomPaint),
        ),
        findsNothing,
      );
    },
  );
}
