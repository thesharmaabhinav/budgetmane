import 'dart:async';

import 'package:budgetmane/l10n/app_localizations.dart';
import 'package:budgetmane/ui/shell/nav_pill.dart';
import 'package:budgetmane/ui/shell/shell_entries.dart';
import 'package:budgetmane/ui/theme/app_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'shell_harness.dart';

void main() {
  late AppLocalizations l10n;

  setUpAll(() async => l10n = await english());

  /// Home carries [badge]; You never does.
  AppRegistrations withBadge(Stream<int> Function()? badge) =>
      AppRegistrations()
        ..addTab(
          0,
          TabEntry(
            id: 'home',
            label: (l) => l.appTabHome,
            regular: PhosphorIconsRegular.house,
            fill: PhosphorIconsFill.house,
            root: (_) => const SizedBox.shrink(),
            badgeCount: badge == null ? null : (_) => badge(),
          ),
        )
        ..addTab(
          40,
          TabEntry(
            id: 'you',
            label: (l) => l.appTabYou,
            regular: PhosphorIconsRegular.user,
            fill: PhosphorIconsFill.user,
            root: (_) => const SizedBox.shrink(),
          ),
        );

  Finder badgeBox() => find.descendant(
    of: find.byType(NavPill),
    matching: find.byWidgetPredicate(
      (w) =>
          w is Container &&
          w.decoration is BoxDecoration &&
          (w.decoration! as BoxDecoration).color == AppColors.light.review,
    ),
  );

  for (final (name, stream) in <(String, Stream<int> Function()?)>[
    ('no badge stream', null),
    ('a zero count', () => Stream.value(0)),
  ]) {
    testWidgets('$name shows no badge and reads the label alone', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpShell(tester, registrations: withBadge(stream));

      expect(badgeBox(), findsNothing);
      expect(find.bySemanticsLabel(l10n.appTabHome), findsOneWidget);
      handle.dispose();
    });
  }

  for (final (count, shown, spoken) in [
    (5, '5', 'Home, 5 messages need review'),
    (150, '99+', 'Home, 150 messages need review'),
    (99, '99', 'Home, 99 messages need review'),
    (1, '1', 'Home, 1 message needs review'),
  ]) {
    testWidgets('a count of $count shows "$shown" and reads "$spoken"', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpShell(
        tester,
        registrations: withBadge(() => Stream.value(count)),
      );

      expect(badgeBox(), findsOneWidget);
      final text = tester.widget<Text>(
        find.descendant(of: badgeBox(), matching: find.byType(Text)),
      );
      expect(text.data, shown);
      expect(text.style!.color, AppColors.light.onReview);
      expect(find.bySemanticsLabel(spoken), findsOneWidget);
      expect(l10n.appNavBadgeSemantics(l10n.appTabHome, count), spoken);
      handle.dispose();
    });
  }

  testWidgets('the badge follows the stream and survives the keyboard', (
    tester,
  ) async {
    final counts = StreamController<int>();
    addTearDown(counts.close);
    addTearDown(tester.view.reset);
    var listens = 0;
    await pumpShell(
      tester,
      registrations: withBadge(() {
        listens++;
        return counts.stream;
      }),
    );
    expect(badgeBox(), findsNothing);

    counts.add(3);
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: badgeBox(), matching: find.text('3')),
      findsOneWidget,
    );

    tester.view.viewInsets = const FakeViewPadding(bottom: 900);
    await tester.pumpAndSettle();
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();

    counts.add(0);
    await tester.pumpAndSettle();
    expect(badgeBox(), findsNothing);
    expect(listens, 1);
  });
}
