import 'package:budgetmane/ui/screens/you/you_screen.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Scrolls the You tab's list until [finder] is built and visible. Its
/// sections are built lazily, so one far below the fold has no element
/// until the list scrolls near it.
Future<void> scrollYouTo(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    200,
    scrollable: find
        .descendant(
          of: find.byType(YouScreen),
          matching: find.byType(Scrollable),
        )
        .first,
  );
  await tester.pumpAndSettle();
}
