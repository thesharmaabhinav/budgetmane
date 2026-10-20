import 'package:budgetmane/domain/budget/model/hp_band.dart';
import 'package:budgetmane/ui/animation/damage_shake.dart';
import 'package:budgetmane/ui/theme/app_colors.dart';
import 'package:budgetmane/ui/widgets/health_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/damage_harness.dart';

void main() {
  const food = 'Food';

  Future<void> pumpMs(WidgetTester tester, int ms) =>
      tester.pump(Duration(milliseconds: ms));

  double shakeOffset(WidgetTester tester) =>
      tester.state<DamageShakeState>(find.byType(DamageShake).first).offset;

  testWidgets('a single hit: snap, trail, number, flash, haptic, band', (
    tester,
  ) async {
    final h = DamageHarness(tester);
    final before = card(food, spent: 4000);
    final after = card(food, spent: 5000);
    await h.start([before]);
    final change = changeOf(before, after, hits: [1000]);
    expect(change.fromBand, HpBand.healthy);
    expect(change.toBand, HpBand.low);

    await h.apply([after], [change]);
    expect(h.haptics, [medium]);
    expect(find.text('−₹1,000'), findsOneWidget);
    expect(h.painter(food).flash, HealthBar.flashAlpha);
    expect(h.painter(food).trail, closeTo(0.5, 1e-9));

    await pumpMs(tester, 60);
    // Mid-snap the label rolls between the two values.
    expect(h.painter(food).ratio, lessThan(0.5));
    expect(h.painter(food).ratio, greaterThan(0.375));
    await pumpMs(tester, 70);
    expect(h.painter(food).ratio, closeTo(0.375, 1e-9));
    expect(h.label(food), '₹3,000 / ₹8,000');
    expect(shakeOffset(tester), isNot(0));

    await pumpMs(tester, 100); // 230ms
    expect(h.painter(food).flash, 0);
    expect(h.painter(food).trail, closeTo(0.5, 1e-9));
    expect(h.painter(food).band, HpBand.healthy);
    expect(shakeOffset(tester), 0);

    await pumpMs(tester, 60); // 290ms
    expect(h.painter(food).trail, closeTo(0.5, 1e-9));
    await pumpMs(tester, 300); // 590ms: draining
    final draining = h.painter(food).trail!;
    expect(draining, lessThan(0.5));
    expect(draining, greaterThan(0.375));
    expect(h.painter(food).band, HpBand.healthy);

    await pumpMs(tester, 290); // 880ms
    expect(h.painter(food).trail, closeTo(0.375, 0.002));
    expect(find.text('−₹1,000'), findsOneWidget);
    await pumpMs(tester, 40); // 920ms
    expect(h.painter(food).trail, isNull);
    expect(h.painter(food).band, HpBand.low);
    expect(h.painter(food).fillColor, AppColors.light.hpLow);

    await pumpMs(tester, 300); // 1220ms
    expect(find.text('−₹1,000'), findsNothing);
    await tester.pumpAndSettle();
    expect(h.haptics, [medium]);
  });

  testWidgets('a hit that crosses below 0 is heavy', (tester) async {
    final h = DamageHarness(tester);
    final before = card(food, spent: 7800);
    final after = card(food, spent: 8300);
    await h.start([before]);
    await h.apply(
      [after],
      [
        changeOf(before, after, hits: [500]),
      ],
    );
    await tester.pumpAndSettle();
    expect(h.haptics, [heavy]);
    expect(h.label(food), '−₹300 debt');
  });

  testWidgets('a combo of three: numbers and haptics 250ms apart, one '
      'drain after the third', (tester) async {
    final h = DamageHarness(tester);
    final before = card(food);
    final after = card(food, spent: 600);
    await h.start([before]);
    await h.apply(
      [after],
      [
        changeOf(before, after, hits: [100, 200, 300]),
      ],
    );
    expect(h.haptics, hasLength(1));
    expect(find.text('−₹100'), findsOneWidget);
    expect(find.text('−₹200'), findsNothing);

    await pumpMs(tester, 249);
    expect(h.haptics, hasLength(1));
    await pumpMs(tester, 2); // 251
    expect(h.haptics, hasLength(2));
    expect(find.text('−₹200'), findsOneWidget);
    expect(h.painter(food).trail, 1);

    await pumpMs(tester, 250); // 501
    expect(h.haptics, [medium, medium, medium]);
    expect(find.text('−₹300'), findsOneWidget);
    expect(find.text('−₹100'), findsOneWidget);

    await pumpMs(tester, 290); // 791: still holding after the third
    expect(h.painter(food).trail, 1);
    await pumpMs(tester, 100); // 891: draining
    expect(h.painter(food).trail, lessThan(1));
    await tester.pumpAndSettle();
    expect(h.haptics, hasLength(3));
    expect(h.painter(food).trail, isNull);
    expect(h.painter(food).ratio, closeTo(7400 / 8000, 1e-9));
  });

  testWidgets('a trail-only drop drains with no number, flash, shake or '
      'haptic', (tester) async {
    final h = DamageHarness(tester);
    final before = card(food);
    final after = card(food, limit: 6000, spent: 2000);
    await h.start([before]);
    final change = changeOf(before, after);
    expect(change.isTrailOnly, isTrue);
    await h.apply([after], [change]);
    for (var t = 0; t < 1000; t += 50) {
      expect(h.painter(food).flash, 0);
      expect(find.textContaining('−'), findsNothing);
      expect(shakeOffset(tester), 0);
      await pumpMs(tester, 50);
    }
    await tester.pumpAndSettle();
    expect(h.haptics, isEmpty);
    expect(h.painter(food).trail, isNull);
  });

  testWidgets('the trail of a trail-only drop holds, then drains', (
    tester,
  ) async {
    final h = DamageHarness(tester);
    final before = card(food);
    final after = card(food, limit: 6000, spent: 2000);
    await h.start([before]);
    await h.apply([after], [changeOf(before, after)]);
    await pumpMs(tester, 200);
    expect(h.painter(food).trail, 1);
    expect(h.painter(food).ratio, closeTo(4000 / 6000, 1e-9));
    await pumpMs(tester, 300);
    expect(h.painter(food).trail, lessThan(1));
  });

  testWidgets('a new drop mid-hit retargets from the shown ratio; taps '
      'still reach the card', (tester) async {
    final h = DamageHarness(tester);
    final a = card(food);
    final b = card(food, spent: 2000);
    final c = card(food, spent: 3000);
    await h.start([a]);
    await h.apply(
      [b],
      [
        changeOf(a, b, hits: [2000]),
      ],
    );
    await pumpMs(tester, 60);
    final mid = h.painter(food).ratio;
    expect(mid, lessThan(1));
    expect(mid, greaterThan(0.75));

    await tester.tap(find.byKey(const ValueKey(food)));
    expect(h.taps, 1);

    await h.apply(
      [c],
      [
        changeOf(b, c, hits: [1000]),
      ],
    );
    // No jump back to 0.75's start or up to 1.
    expect(h.painter(food).ratio, closeTo(mid, 0.02));
    expect(h.painter(food).trail, closeTo(1, 1e-9));
    await pumpMs(tester, 130);
    expect(h.painter(food).ratio, closeTo(5000 / 8000, 1e-9));
    await tester.pumpAndSettle();
    expect(h.haptics, [medium, medium]);
    expect(h.painter(food).ratio, closeTo(5000 / 8000, 1e-9));
  });

  testWidgets('an increase mid-play clears the trail and fills from the '
      'shown ratio', (tester) async {
    final h = DamageHarness(tester);
    final a = card(food);
    final b = card(food, spent: 2000);
    final c = card(food, spent: 1000);
    await h.start([a]);
    await h.apply(
      [b],
      [
        changeOf(a, b, hits: [2000]),
      ],
    );
    await pumpMs(tester, 100);
    final shown = h.painter(food).ratio;
    expect(h.painter(food).trail, isNotNull);

    final increase = changeOf(b, c);
    expect(increase.isDrop, isFalse);
    await h.apply([c], [increase]);
    expect(h.painter(food).trail, isNull);
    expect(h.label(food), '₹7,000 / ₹8,000');
    await pumpMs(tester, 100);
    final rising = h.painter(food).ratio;
    expect(rising, greaterThan(shown));
    expect(rising, lessThan(7000 / 8000));
    // Well before the drop's play (1200ms) would have ended.
    await pumpMs(tester, 500); // 700ms in
    expect(h.painter(food).trail, isNull);
    expect(h.painter(food).ratio, closeTo(7000 / 8000, 1e-9));
    expect(h.label(food), '₹7,000 / ₹8,000');
    await tester.pumpAndSettle();
    expect(h.haptics, [medium]);
  });

  testWidgets('with animations disabled: the final value at once, a static '
      'total for 1.5s, no trail or flash, one haptic', (tester) async {
    final h = DamageHarness(tester);
    final before = card(food, spent: 7000);
    final after = card(food, spent: 9000);
    await h.start([before], disableAnimations: true);
    await h.apply(
      [after],
      [
        changeOf(before, after, hits: [500, 1500]),
      ],
    );
    expect(h.painter(food).ratio, closeTo(-0.125, 1e-9));
    expect(h.painter(food).trail, isNull);
    expect(h.painter(food).flash, 0);
    expect(find.text('−₹2,000'), findsOneWidget);
    expect(h.haptics, [heavy]);
    await pumpMs(tester, 1400);
    expect(find.text('−₹2,000'), findsOneWidget);
    expect(shakeOffset(tester), 0);
    await pumpMs(tester, 200);
    expect(find.text('−₹2,000'), findsNothing);
    await tester.pumpAndSettle();
    expect(h.haptics, [heavy]);
  });

  testWidgets('number is hidden from TalkBack and the bar reads current '
      'data', (tester) async {
    final handle = tester.ensureSemantics();
    final h = DamageHarness(tester);
    final before = card(food);
    final after = card(food, spent: 450);
    await h.start([before]);
    await h.apply(
      [after],
      [
        changeOf(before, after, hits: [450]),
      ],
    );
    expect(find.bySemanticsLabel(RegExp('−₹450')), findsNothing);
    expect(
      find.bySemanticsLabel(RegExp(r'Food budget, ₹7,550 of ₹8,000 left')),
      findsOneWidget,
    );
    await tester.pumpAndSettle();
    handle.dispose();
  });
}
