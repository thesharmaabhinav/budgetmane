import 'package:budgetmane/ui/shell/shell_entries.dart';
import 'package:budgetmane/ui/shell/shell_navigation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'shell_harness.dart';

void main() {
  /// Two plain tabs, 'first' and 'second'; each root shows its id.
  AppRegistrations twoTabs() {
    final r = AppRegistrations();
    for (final (order, id) in [(0, 'first'), (10, 'second')]) {
      r.addTab(
        order,
        TabEntry(
          id: id,
          label: (l10n) => l10n.appTabHome,
          regular: PhosphorIconsRegular.house,
          fill: PhosphorIconsFill.house,
          root: (_) => Center(child: Text('root-$id')),
        ),
      );
    }
    return r;
  }

  ShellNavigation navigation(WidgetTester tester) => ShellNavigation.maybeOf(
    tester.element(find.text('root-first', skipOffstage: false)),
  )!;

  bool onstage(WidgetTester tester, String id) =>
      find.text('root-$id').hitTestable().evaluate().isNotEmpty;

  testWidgets('selectTab switches to the tab with that id', (tester) async {
    await pumpShell(tester, registrations: twoTabs());
    expect(onstage(tester, 'first'), isTrue);
    expect(onstage(tester, 'second'), isFalse);

    navigation(tester).selectTab('second');
    await tester.pumpAndSettle();
    expect(onstage(tester, 'second'), isTrue);
    expect(onstage(tester, 'first'), isFalse);

    navigation(tester).selectTab('first');
    await tester.pumpAndSettle();
    expect(onstage(tester, 'first'), isTrue);
  });

  testWidgets('an unknown id is ignored', (tester) async {
    await pumpShell(tester, registrations: twoTabs());
    navigation(tester).selectTab('nope');
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(onstage(tester, 'first'), isTrue);
    expect(onstage(tester, 'second'), isFalse);
  });

  testWidgets('maybeOf is null outside the shell', (tester) async {
    await tester.pumpWidget(const SizedBox());
    expect(
      ShellNavigation.maybeOf(tester.element(find.byType(SizedBox))),
      isNull,
    );
  });
}
