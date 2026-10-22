import 'dart:async';

import 'package:budgetmane/data/db/app_database.dart';
import 'package:budgetmane/domain/parsing/model/sms_capture_state.dart';
import 'package:budgetmane/domain/settings/model/app_settings.dart';
import 'package:budgetmane/l10n/app_localizations.dart';
import 'package:budgetmane/main.dart';
import 'package:budgetmane/state/categories/categories_provider.dart';
import 'package:budgetmane/state/clock_provider.dart';
import 'package:budgetmane/state/database_provider.dart';
import 'package:budgetmane/state/settings/settings_provider.dart';
import 'package:budgetmane/state/sms/sender_repository_provider.dart';
import 'package:budgetmane/state/sms/sms_capture_available_provider.dart';
import 'package:budgetmane/state/sms/sms_import_notifier.dart';
import 'package:budgetmane/ui/screens/home/home_screen.dart';
import 'package:budgetmane/ui/screens/inbox/inbox_screen.dart';
import 'package:budgetmane/ui/shell/nav_pill.dart';
import 'package:budgetmane/ui/shell/registrations.dart';
import 'package:budgetmane/ui/widgets/sms_import_progress.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_sms_channels.dart';
import '../../support/fixed_clock.dart';
import '../../support/onboarded.dart';
import '../../support/still_clock_tick.dart';
import '../../support/test_database.dart';
import '../shell/shell_harness.dart' show english;

/// A UPI debit to Swiggy in HDFC's format: a confident match.
const _swiggy =
    'Rs.250.00 debited from A/c XX4521 on 12-10-26 to VPA swiggy@icici. '
    'UPI Ref 628512341111.';

/// A generic spend: a low-confidence match.
const _generic = 'Rs. 92.50 was spent on your card';

const _hdfc = 'VM-HDFCBK-T';

void main() {
  // 2026-10-18 14:35 IST.
  final now = localMs(ist, 2026, 10, 18, 14, 35);
  final received = now - const Duration(minutes: 5).inMilliseconds;
  late AppLocalizations l10n;
  late AppDatabase db;
  late FakePlatformChannel platform;
  late FakeSmsChannel sms;
  late ProviderContainer container;

  setUpAll(() async {
    l10n = await english();
  });

  setUp(() async {
    db = openTestDatabase();
    platform = FakePlatformChannel();
    sms = FakeSmsChannel();
    container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        stillClockTickOverride(),
        clockProvider.overrideWithValue(
          FixedClock(now, offsetAt: fixedZone(ist)),
        ),
        ...fakeSmsChannelOverrides(platform, sms),
      ],
    );
    await container.read(categoryRepositoryProvider).seedIfEmpty();
    await container.read(senderRepositoryProvider).applyRegistry();
    await markOnboarded(container);
    container
        .read(settingsProvider.notifier)
        .adopt(AppSettings(onboardingDone: true, readSms: true));
  });

  tearDown(() async {
    container.dispose();
    await db.close();
  });

  void useTallView(WidgetTester tester) {
    tester.view.devicePixelRatio = 2;
    tester.view.physicalSize = const Size(400 * 2, 1600 * 2);
    addTearDown(tester.view.reset);
  }

  /// Pumps the app; the start drain runs and reports.
  Future<void> pumpApp(WidgetTester tester) async {
    useTallView(tester);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: BudgetManeApp(registrations: buildRegistrations()),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder listIn(Type screen) =>
      find.descendant(of: find.byType(screen), matching: find.byType(ListView));

  Future<void> pull(WidgetTester tester, Type screen) async {
    await tester.fling(listIn(screen), const Offset(0, 500), 1000);
    await tester.pumpAndSettle();
  }

  Finder progressBar() => find.descendant(
    of: find.byType(SmsImportProgress),
    matching: find.byType(LinearProgressIndicator),
  );

  testWidgets('an import shows "4 added · 2 to review", read as one '
      'sentence', (tester) async {
    final semantics = tester.ensureSemantics();
    for (var i = 0; i < 4; i++) {
      sms.addPending(_hdfc, _swiggy, received + i);
    }
    for (var i = 0; i < 2; i++) {
      sms.addPending(_hdfc, _generic, received + 10 + i);
    }
    await pumpApp(tester);

    final text = find.text(l10n.smsImportAddedAndReview(4, 2));
    expect(text, findsOneWidget);
    expect(
      tester.widget<Text>(text).semanticsLabel,
      l10n.smsImportResultSemantics(4, 2),
    );
    expect(
      find.bySemanticsLabel(l10n.smsImportResultSemantics(4, 2)),
      findsOneWidget,
    );
    expect(l10n.smsImportAddedAndReview(4, 2), '4 added · 2 to review');
    expect(
      l10n.smsImportResultSemantics(4, 2),
      '4 transactions added and 2 waiting for review.',
    );
    expect(
      tester.widget<SnackBar>(find.byType(SnackBar)).behavior,
      SnackBarBehavior.floating,
    );
    semantics.dispose();
  });

  testWidgets('only added, or only to review, uses the short forms', (
    tester,
  ) async {
    sms.addPending(_hdfc, _swiggy, received);
    await pumpApp(tester);
    expect(find.text(l10n.smsImportAdded(1)), findsOneWidget);
    expect(
      tester.widget<Text>(find.text(l10n.smsImportAdded(1))).semanticsLabel,
      '1 transaction added.',
    );

    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    sms.addPending(_hdfc, _generic, received + 1);
    await pull(tester, HomeScreen);
    expect(find.text(l10n.smsImportToReview(1)), findsOneWidget);
  });

  testWidgets('a start drain with nothing new shows nothing; a pull on Home '
      'drains and says "Nothing new"', (tester) async {
    await pumpApp(tester);
    expect(sms.fetches, [0]);
    expect(find.byType(SnackBar), findsNothing);

    await pull(tester, HomeScreen);
    expect(sms.fetches, [0, 0]);
    expect(find.text(l10n.smsImportNothingNew), findsOneWidget);
  });

  testWidgets('a pull on the Inbox drains and imports', (tester) async {
    await pumpApp(tester);
    await tester.tap(
      find.descendant(
        of: find.byType(NavPill),
        matching: find.text(l10n.smsTab),
      ),
    );
    await tester.pumpAndSettle();
    sms.addPending(_hdfc, _generic, received);

    await pull(tester, InboxScreen);
    expect(sms.fetches, [0, 0]);
    expect(find.text(l10n.smsImportToReview(1)), findsOneWidget);
    expect(find.byType(InboxScreen), findsOneWidget);
  });

  testWidgets('dropped messages show the one-time snackbar after the result, '
      'once, and are acknowledged after it closes', (tester) async {
    sms
      ..dropped = 3
      ..addPending(_hdfc, _swiggy, received);
    await pumpApp(tester);
    expect(find.text(l10n.smsImportAdded(1)), findsOneWidget);
    expect(find.text(l10n.smsImportDropped), findsNothing);
    expect(sms.droppedAcks, isEmpty);

    // A drain before the note is acknowledged reports the same drop: it
    // queues "Nothing new" but no second note.
    await pull(tester, HomeScreen);
    expect(sms.fetches, [0, 0]);

    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text(l10n.smsImportDropped), findsOneWidget);
    expect(sms.droppedAcks, isEmpty);

    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(sms.droppedAcks, [(7, 3)]);
    expect(sms.dropped, 0);
    expect(find.text(l10n.smsImportNothingNew), findsOneWidget);

    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing);
    await pull(tester, HomeScreen);
    expect(find.text(l10n.smsImportNothingNew), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text(l10n.smsImportDropped), findsNothing);
    expect(sms.droppedAcks, [(7, 3)]);
  });

  testWidgets('a report finished before the first frame is shown once, '
      'after it', (tester) async {
    sms
      ..dropped = 2
      ..addPending(_hdfc, _swiggy, received);
    await tester.runAsync(() async {
      container.listen(smsImportNotifierProvider, (_, _) {});
      for (var i = 0; i < 50; i++) {
        if (container.read(smsImportNotifierProvider).report != null) break;
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    });
    expect(container.read(smsImportNotifierProvider).report, isNotNull);

    await pumpApp(tester);
    expect(find.text(l10n.smsImportAdded(1)), findsOneWidget);
    // Rebuilds don't show it again.
    container
        .read(settingsProvider.notifier)
        .adopt(AppSettings(onboardingDone: true, readSms: true));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text(l10n.smsImportAdded(1)), findsNothing);
    expect(find.text(l10n.smsImportDropped), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing);
    expect(sms.droppedAcks, [(7, 2)]);
  });

  testWidgets('under accessible navigation the snackbars persist with a close '
      'icon', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(accessibleNavigation: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    sms.addPending(_hdfc, _swiggy, received);
    await pumpApp(tester);
    final bar = tester.widget<SnackBar>(find.byType(SnackBar));
    expect(bar.persist, isTrue);
    expect(bar.showCloseIcon, isTrue);
    expect(
      find.descendant(
        of: find.byType(SnackBar),
        matching: find.byIcon(Icons.close),
      ),
      findsOneWidget,
    );
  });

  testWidgets('with the Inbox showing, a long drain shows the bar in the '
      'Inbox', (tester) async {
    await pumpApp(tester);
    await tester.tap(
      find.descendant(
        of: find.byType(NavPill),
        matching: find.text(l10n.smsTab),
      ),
    );
    await tester.pumpAndSettle();
    final gate = sms.fetchGate = Completer<void>();
    sms.tickController.add(null);
    await tester.pump(const Duration(milliseconds: 400));
    expect(
      find.descendant(
        of: find.byType(InboxScreen),
        matching: find.byType(LinearProgressIndicator),
      ),
      findsOneWidget,
    );
    gate.complete();
    await tester.pump();
    await tester.pump();
    expect(progressBar(), findsNothing);
  });

  testWidgets('the progress bar shows only after 300 ms and hides when the '
      'drain ends', (tester) async {
    await pumpApp(tester);

    // A 100 ms drain shows nothing.
    var gate = sms.fetchGate = Completer<void>();
    sms.tickController.add(null);
    await tester.pump(const Duration(milliseconds: 100));
    gate.complete();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(progressBar(), findsNothing);

    // A 1 s drain shows the bar from 300 ms until it ends.
    gate = sms.fetchGate = Completer<void>();
    sms.tickController.add(null);
    await tester.pump(const Duration(milliseconds: 250));
    expect(progressBar(), findsNothing);
    await tester.pump(const Duration(milliseconds: 100));
    expect(progressBar(), findsWidgets);
    final bar = tester.widget<LinearProgressIndicator>(progressBar().first);
    expect(bar.value, isNull);
    expect(
      find.ancestor(
        of: progressBar().first,
        matching: find.byType(ExcludeSemantics),
      ),
      findsWidgets,
    );
    await tester.pump(const Duration(milliseconds: 650));
    expect(progressBar(), findsWidgets);
    gate.complete();
    await tester.pump();
    await tester.pump();
    expect(progressBar(), findsNothing);
    expect(container.read(smsImportNotifierProvider).draining, isFalse);
  });

  testWidgets('revocation clears the bar and re-derives capture as off', (
    tester,
  ) async {
    await pumpApp(tester);
    final gate = sms.fetchGate = Completer<void>();
    sms.errors['fetchPending'] = channelError('fetchPending');
    sms.currentStatus = captureStatus(listenerEnabled: false);
    sms.tickController.add(null);
    await tester.pump(const Duration(milliseconds: 400));
    expect(progressBar(), findsWidgets);

    gate.complete();
    await tester.pump();
    await tester.pump();
    expect(progressBar(), findsNothing);
    await tester.pumpAndSettle();
    expect(
      container.read(smsCaptureAvailableProvider).value,
      const SmsCaptureOff(apiLevel: 34),
    );
  });
}
