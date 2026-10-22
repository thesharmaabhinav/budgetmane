import 'dart:async';

import 'package:budgetmane/data/db/app_database.dart';
import 'package:budgetmane/domain/ledger/model/transaction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_direction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_origin.dart';
import 'package:budgetmane/domain/ledger/model/transaction_status.dart';
import 'package:budgetmane/domain/money/model/money.dart';
import 'package:budgetmane/domain/settings/model/app_settings.dart';
import 'package:budgetmane/l10n/app_localizations.dart';
import 'package:budgetmane/main.dart';
import 'package:budgetmane/state/budget/budgets_provider.dart';
import 'package:budgetmane/state/categories/categories_provider.dart';
import 'package:budgetmane/state/clock_provider.dart';
import 'package:budgetmane/state/database_provider.dart';
import 'package:budgetmane/state/settings/settings_provider.dart';
import 'package:budgetmane/state/sms/sender_repository_provider.dart';
import 'package:budgetmane/state/sms/sms_import_notifier.dart';
import 'package:budgetmane/state/transactions/transactions_provider.dart';
import 'package:budgetmane/ui/screens/inbox/inbox_screen.dart';
import 'package:budgetmane/ui/screens/transaction_sheet/transaction_sheet.dart';
import 'package:budgetmane/ui/shell/nav_pill.dart';
import 'package:budgetmane/ui/shell/registrations.dart';
import 'package:budgetmane/ui/theme/app_tokens.dart';
import 'package:budgetmane/ui/widgets/health_bar.dart';
import 'package:budgetmane/ui/widgets/review_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/damage_harness.dart' show medium;
import '../../support/fake_sms_channels.dart';
import '../../support/fixed_clock.dart';
import '../../support/lifecycle.dart';
import '../../support/onboarded.dart';
import '../../support/still_clock_tick.dart';
import '../../support/test_database.dart';
import '../shell/shell_harness.dart' show english;

/// A UPI debit of ₹250 to Swiggy in HDFC's format: a confident match in
/// `food`.
const _swiggy =
    'Rs.250.00 debited from A/c XX4521 on 12-10-26 to VPA swiggy@icici. '
    'UPI Ref 628512341111.';

const _hdfc = 'VM-HDFCBK-T';

/// The part of the Food bar's sentence that carries its value.
String _left(String hp) => 'budget, $hp of ₹8,000 left';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();

  // 2026-10-18 14:35 IST.
  final now = localMs(ist, 2026, 10, 18, 14, 35);
  final received = now - const Duration(minutes: 5).inMilliseconds;
  late AppLocalizations l10n;
  late AppDatabase db;
  late FakePlatformChannel platform;
  late FakeSmsChannel sms;
  late ProviderContainer container;
  late String food;
  late MutableClock clock;
  final haptics = <Object?>[];

  setUpAll(() async => l10n = await english());

  /// Food: ₹8,000 a month, ₹3,000 already spent (HP ₹5,000).
  setUp(() async {
    db = openTestDatabase();
    platform = FakePlatformChannel();
    sms = FakeSmsChannel();
    container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        stillClockTickOverride(),
        clockProvider.overrideWithValue(
          clock = MutableClock(
            localMs(ist, 2026, 10, 1, 9),
            offsetAt: fixedZone(ist),
          ),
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
    food = (await db.select(db.categories).get())
        .firstWhere((c) => c.slug == 'food')
        .id;
    await container
        .read(budgetsProvider.notifier)
        .create(
          categoryId: food,
          amountText: '8000',
          currency: 'INR',
          carryPenalty: false,
        );
    // Created on the 1st, so messages received before now count.
    clock.now = now;
    await container
        .read(transactionRepositoryProvider)
        .restore(
          Transaction(
            id: 'old',
            direction: TransactionDirection.debit,
            amount: Money(300000, 'INR'),
            merchant: 'Market',
            categoryId: food,
            occurredAt: now,
            createdAt: now,
            origin: TransactionOrigin.manual,
            status: TransactionStatus.manual,
          ),
        );
    haptics.clear();
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  });

  tearDown(() async {
    container.dispose();
    await db.close();
  });

  Finder onBar(String text) =>
      find.descendant(of: find.byType(HealthBar), matching: find.text(text));

  Finder inPill(String label) =>
      find.descendant(of: find.byType(NavPill), matching: find.text(label));

  List<Object?> mediums() => [
    for (final h in haptics)
      if (h == medium) h,
  ];

  /// Records haptics and pumps the app on Home; the start drain runs on an
  /// empty store.
  Future<void> pumpApp(WidgetTester tester) async {
    tester.view.devicePixelRatio = 2;
    tester.view.physicalSize = const Size(400 * 2, 1600 * 2);
    addTearDown(tester.view.reset);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'HapticFeedback.vibrate') {
          haptics.add(call.arguments);
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: BudgetManeApp(registrations: buildRegistrations()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('₹5,000 / ₹8,000'), findsOneWidget);
    expect(haptics, isEmpty);
  }

  /// Pumps 10ms frames until [n] more medium haptics have fired, at most
  /// [maxMs], then one more frame so a play started after a frame has built.
  /// Returns the fake time (ms) of each new medium haptic.
  Future<List<int>> pumpUntilHits(
    WidgetTester tester,
    int n, {
    int maxMs = 3000,
  }) async {
    final times = <int>[];
    var seen = mediums().length;
    for (var t = 0; t <= maxMs && times.length < n; t += 10) {
      await tester.pump(const Duration(milliseconds: 10));
      final count = mediums().length;
      for (; seen < count; seen++) {
        times.add(tester.binding.clock.now().millisecondsSinceEpoch);
      }
    }
    await tester.pump();
    return times;
  }

  /// Each hit of a combo starts one [AppMotion.damageComboGap] after the
  /// previous, within the two 10ms frames [pumpUntilHits] can add.
  void expectComboSpacing(List<int> times) {
    final gap = AppMotion.damageComboGap.inMilliseconds;
    for (var i = 1; i < times.length; i++) {
      expect(times[i] - times[i - 1], inInclusiveRange(gap, gap + 20));
    }
  }

  Future<void> selectTab(WidgetTester tester, String label) async {
    await tester.tap(inPill(label));
    await tester.pumpAndSettle();
  }

  /// The Food bar's TalkBack sentence for the current data.
  String foodSentence() {
    final card = container
        .read(budgetCardsProvider)
        .value!
        .singleWhere((c) => c.view.budget.categoryId == food);
    return HealthBar.semanticsLabel(l10n, card);
  }

  /// Announcements that carry a bar's value.
  List<String> barAnnouncements(WidgetTester tester) => [
    for (final a in tester.takeAnnouncements())
      if (a.message.contains(' of ₹8,000 left')) a.message,
  ];

  testWidgets('a live drain of one SMS hits the Food bar once, silently', (
    tester,
  ) async {
    await pumpApp(tester);
    tester.takeAnnouncements();
    sms.addPending(_hdfc, _swiggy, received);
    sms.tickController.add(null);

    expect(await pumpUntilHits(tester, 1), hasLength(1));
    expect(onBar('−₹250'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(haptics, [medium]);
    expect(find.text('₹4,750 / ₹8,000'), findsOneWidget);
    expect(onBar('−₹250'), findsNothing);
    final all = tester.takeAnnouncements();
    expect(
      all.where(
        (a) =>
            a.message == foodSentence() || a.message.contains(_left('₹4,750')),
      ),
      isEmpty,
    );
  });

  testWidgets('a resume drain of three SMS plays one combo 250ms apart, '
      'with one trail, silently', (tester) async {
    await pumpApp(tester);
    tester.takeAnnouncements();
    pauseAndResume(binding, () {
      for (var i = 0; i < 3; i++) {
        sms.addPending(_hdfc, _swiggy, received + i);
      }
    });

    final first = await pumpUntilHits(tester, 1);
    expect(first, hasLength(1));
    expect(onBar('−₹250'), findsOneWidget);
    // The bar shows the pre-drain value under the trail for the whole combo.
    expect(_painter(tester).trail, closeTo(5000 / 8000, 1e-9));
    final rest = await pumpUntilHits(tester, 2);
    expect(rest, hasLength(2));
    final times = [first.single, ...rest];
    expectComboSpacing(times);
    expect(onBar('−₹250'), findsNWidgets(3));
    expect(_painter(tester).trail, closeTo(5000 / 8000, 1e-9));

    await tester.pumpAndSettle();
    expect(haptics, [medium, medium, medium]);
    expect(find.text('₹4,250 / ₹8,000'), findsOneWidget);
    expect(barAnnouncements(tester), isEmpty);
  });

  testWidgets('a drain of seven plays five hits; the fifth carries the '
      'last three', (tester) async {
    await pumpApp(tester);
    tester.takeAnnouncements();
    for (var i = 0; i < 7; i++) {
      sms.addPending(_hdfc, _swiggy, received + i);
    }
    sms.tickController.add(null);

    final times = await pumpUntilHits(tester, 5);
    expect(times, hasLength(5));
    expectComboSpacing(times);
    expect(onBar('−₹250'), findsNWidgets(4));
    expect(onBar('−₹750'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(haptics, List.filled(5, medium));
    expect(find.text('₹3,250 / ₹8,000'), findsOneWidget);
    expect(barAnnouncements(tester), isEmpty);
  });

  testWidgets('a drain while the Inbox shows plays nothing until Home '
      'shows', (tester) async {
    await pumpApp(tester);
    await selectTab(tester, l10n.smsTab);
    expect(find.byType(InboxScreen), findsOneWidget);
    tester.takeAnnouncements();
    for (var i = 0; i < 3; i++) {
      sms.addPending(_hdfc, _swiggy, received + i);
    }
    sms.tickController.add(null);
    await tester.pumpAndSettle();
    expect(haptics, isEmpty);

    await tester.tap(inPill(l10n.appTabHome));
    final times = await pumpUntilHits(tester, 3);
    expect(times, hasLength(3));
    expectComboSpacing(times);
    await tester.pumpAndSettle();
    expect(haptics, [medium, medium, medium]);
    expect(find.text('₹4,250 / ₹8,000'), findsOneWidget);
    expect(barAnnouncements(tester), isEmpty);
  });

  group('auto-add off', () {
    setUp(
      () => container
          .read(settingsProvider.notifier)
          .adopt(
            AppSettings(onboardingDone: true, readSms: true, autoAdd: false),
          ),
    );

    /// Drains one Swiggy SMS into a review row and returns its id.
    Future<String> drainReviewRow(WidgetTester tester) async {
      sms.addPending(_hdfc, _swiggy, received);
      sms.tickController.add(null);
      await tester.pumpAndSettle();
      final rows = (await tester.runAsync(
        () => db.select(db.transactions).get(),
      ))!;
      return rows.singleWhere((r) => r.status == 'review').id;
    }

    testWidgets('a review row changes no bar', (tester) async {
      await pumpApp(tester);
      await drainReviewRow(tester);
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(haptics, isEmpty);
      expect(
        find.descendant(
          of: find.byType(HealthBar),
          matching: find.textContaining('−₹'),
        ),
        findsNothing,
      );
      expect(find.text('₹5,000 / ₹8,000'), findsOneWidget);
    });

    testWidgets('Approve on the Inbox announces the new value once; the bar '
        'plays the hit on Home', (tester) async {
      await pumpApp(tester);
      final id = await drainReviewRow(tester);
      await selectTab(tester, l10n.smsTab);
      tester.takeAnnouncements();

      await tester.ensureVisible(find.byKey(ReviewCard.approveKey(id)));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ReviewCard.approveKey(id)));
      await tester.pumpAndSettle();
      expect(barAnnouncements(tester), [foodSentence()]);
      expect(foodSentence(), contains(_left('₹4,750')));
      expect(mediums(), isEmpty);

      await tester.tap(inPill(l10n.appTabHome));
      expect(await pumpUntilHits(tester, 1), hasLength(1));
      expect(onBar('−₹250'), findsOneWidget);
      await tester.pumpAndSettle();
      expect(mediums(), [medium]);
      expect(find.text('₹4,750 / ₹8,000'), findsOneWidget);
      expect(barAnnouncements(tester), isEmpty);
    });

    testWidgets('Save in the sheet on a review row approves like Approve', (
      tester,
    ) async {
      await pumpApp(tester);
      final id = await drainReviewRow(tester);
      await selectTab(tester, l10n.smsTab);
      tester.takeAnnouncements();

      await tester.ensureVisible(find.byKey(ReviewCard.editKey(id)));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ReviewCard.editKey(id)));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(TransactionSheet.saveKey));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(TransactionSheet.saveKey));
      await tester.pumpAndSettle();
      expect(find.byType(TransactionSheet), findsNothing);
      expect(barAnnouncements(tester), [foodSentence()]);
      expect(foodSentence(), contains(_left('₹4,750')));

      await tester.tap(inPill(l10n.appTabHome));
      expect(await pumpUntilHits(tester, 1), hasLength(1));
      expect(onBar('−₹250'), findsOneWidget);
      await tester.pumpAndSettle();
      expect(mediums(), [medium]);
      expect(find.text('₹4,750 / ₹8,000'), findsOneWidget);
    });
  });

  testWidgets('a manual add during a drain is not held, and is announced', (
    tester,
  ) async {
    await pumpApp(tester);
    tester.takeAnnouncements();
    final gate = sms.fetchGate = Completer<void>();
    sms.tickController.add(null);
    await tester.pump();
    expect(container.read(smsImportNotifierProvider).draining, isTrue);

    await tester.runAsync(
      () => container
          .read(transactionsProvider.notifier)
          .add(
            direction: TransactionDirection.debit,
            amountText: '450',
            currency: 'INR',
            merchant: 'Cafe',
            categoryId: food,
            date: DateTime(2026, 10, 18),
          ),
    );
    expect(container.read(smsImportNotifierProvider).draining, isTrue);
    expect(await pumpUntilHits(tester, 1, maxMs: 200), hasLength(1));
    expect(onBar('−₹450'), findsOneWidget);
    // The progress bar animates while the drain waits: no pumpAndSettle.
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('₹4,550 / ₹8,000'), findsOneWidget);
    expect(barAnnouncements(tester), [foodSentence()]);
    expect(container.read(smsImportNotifierProvider).draining, isTrue);

    gate.complete();
    await tester.pumpAndSettle();
    expect(container.read(smsImportNotifierProvider).draining, isFalse);
    expect(mediums(), [medium]);
  });
}

HealthBarPainter _painter(WidgetTester tester) =>
    tester
            .widget<CustomPaint>(
              find.descendant(
                of: find.byType(HealthBar),
                matching: find.byKey(HealthBar.barKey),
              ),
            )
            .painter!
        as HealthBarPainter;
