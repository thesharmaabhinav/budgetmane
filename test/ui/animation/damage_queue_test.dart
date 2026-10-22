import 'package:budgetmane/data/db/app_database.dart';
import 'package:budgetmane/domain/ledger/model/transaction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_direction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_origin.dart';
import 'package:budgetmane/domain/ledger/model/transaction_status.dart';
import 'package:budgetmane/domain/money/model/money.dart';
import 'package:budgetmane/l10n/app_localizations.dart';
import 'package:budgetmane/main.dart';
import 'package:budgetmane/state/budget/budgets_provider.dart';
import 'package:budgetmane/state/categories/categories_provider.dart';
import 'package:budgetmane/state/clock_provider.dart';
import 'package:budgetmane/state/database_provider.dart';
import 'package:budgetmane/state/transactions/transactions_provider.dart';
import 'package:budgetmane/ui/shell/registrations.dart';
import 'package:budgetmane/ui/theme/app_tokens.dart';
import 'package:budgetmane/ui/widgets/health_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/damage_harness.dart';
import '../../support/fixed_clock.dart';
import '../../support/onboarded.dart';
import '../../support/still_clock_tick.dart';
import '../../support/test_database.dart';
import '../shell/shell_harness.dart' show english;

void main() {
  late AppLocalizations l10n;

  setUpAll(() async => l10n = await english());

  Finder onBar(String text) =>
      find.descendant(of: find.byType(HealthBar), matching: find.text(text));

  final settleMs = AppMotion.damageImportSettle.inMilliseconds;
  final comboGapMs = AppMotion.damageComboGap.inMilliseconds;

  Future<void> pumpMs(WidgetTester tester, int ms) =>
      tester.pump(Duration(milliseconds: ms));

  group('scheduling', () {
    testWidgets('three visible bars start top to bottom 400ms apart, never '
        'more than two at once', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(400, 1200);
      addTearDown(tester.view.reset);
      final h = DamageHarness(tester);
      final before = [card('A'), card('B'), card('C')];
      final after = [
        card('A', spent: 1000),
        card('B', spent: 1000),
        card('C', spent: 1000),
      ];
      await h.start(before);
      // Pushed bottom first: the queue still plays top to bottom.
      await h.apply(after, [
        for (var i = 2; i >= 0; i--)
          changeOf(before[i], after[i], hits: [1000]),
      ]);

      bool started(String id) => h.painter(id).trail != null;
      // A pending bar holds its old value.
      expect(started('A'), isTrue);
      expect(started('B'), isFalse);
      expect(h.painter('B').ratio, 1);
      expect(h.label('B'), '₹8,000 / ₹8,000');
      expect(h.haptics, hasLength(1));

      await pumpMs(tester, 390);
      expect(started('B'), isFalse);
      await pumpMs(tester, 20); // 410
      expect(started('B'), isTrue);
      expect(h.haptics, hasLength(2));

      // At 800ms two plays still run: C waits for A to end at 1200ms.
      await pumpMs(tester, 400); // 810
      expect(started('C'), isFalse);
      expect(h.painter('C').ratio, 1);
      await pumpMs(tester, 380); // 1190
      expect(started('C'), isFalse);
      await pumpMs(tester, 30); // 1220
      await tester.pump();
      expect(started('C'), isTrue);
      expect(h.haptics, hasLength(3));

      await tester.pumpAndSettle();
      for (final id in ['A', 'B', 'C']) {
        expect(h.painter(id).ratio, closeTo(7000 / 8000, 1e-9));
      }
    });

    testWidgets('an off-screen bar plays when it scrolls into view', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(400, 800);
      addTearDown(tester.view.reset);
      final h = DamageHarness(tester);
      final before = [card('A'), card('B')];
      final after = [card('A'), card('B', spent: 500)];
      await h.start(before, gapAbove: 900);
      await h.apply(after, [
        changeOf(before[1], after[1], hits: [500]),
      ]);
      await tester.pumpAndSettle();
      expect(h.haptics, isEmpty);

      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('B')),
        300,
        scrollable: find.byType(Scrollable),
      );
      await tester.pump();
      await pumpMs(tester, 16);
      expect(h.haptics, [medium]);
      expect(find.text('−₹500'), findsOneWidget);
      await tester.pumpAndSettle();
      expect(h.painter('B').ratio, closeTo(7500 / 8000, 1e-9));
    });

    testWidgets('a drop pruned by the next batch never plays', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(400, 800);
      addTearDown(tester.view.reset);
      final h = DamageHarness(tester);
      final before = [card('A'), card('B')];
      final after = [card('A'), card('B', spent: 500)];
      await h.start(before, gapAbove: 900);
      await h.apply(after, [
        changeOf(before[1], after[1], hits: [500]),
      ]);
      // The budget left the active periods (ended, or a new period).
      await h.apply(after, const [], active: const {'A': 0});
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('B')),
        300,
        scrollable: find.byType(Scrollable),
      );
      await tester.pumpAndSettle();
      expect(h.haptics, isEmpty);
      expect(find.text('−₹500'), findsNothing);
      expect(h.painter('B').ratio, closeTo(7500 / 8000, 1e-9));
      expect(h.label('B'), '₹7,500 / ₹8,000');
    });

    testWidgets('a bar in a hidden tab is skipped; the visible bar of the '
        'same budget plays', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(400, 1200);
      addTearDown(tester.view.reset);
      final h = DamageHarness(tester);
      final before = card('A');
      final after = card('A', spent: 1000);
      await h.start([before], hiddenCopies: true);
      await h.apply(
        [after],
        [
          changeOf(before, after, hits: [1000]),
        ],
      );
      expect(h.painter('A').trail, isNotNull);
      expect(h.painter('hidden-A').trail, isNull);
      // The hidden bar holds its old value for one frame, then jumps.
      await tester.pump();
      expect(h.painter('A').trail, isNotNull);
      expect(h.painter('hidden-A').trail, isNull);
      expect(h.painter('hidden-A').ratio, closeTo(7000 / 8000, 1e-9));
      expect(h.label('hidden-A'), '₹7,000 / ₹8,000');
      await tester.pumpAndSettle();
      expect(h.haptics, [medium]);
      expect(h.painter('hidden-A').trail, isNull);
      expect(h.painter('A').ratio, closeTo(7000 / 8000, 1e-9));
    });

    testWidgets('with animations disabled every bar plays at once', (
      tester,
    ) async {
      final h = DamageHarness(tester);
      final before = [card('A'), card('B'), card('C')];
      final after = [
        for (final id in ['A', 'B', 'C']) card(id, spent: 1000),
      ];
      await h.start(before, disableAnimations: true);
      await h.apply(after, [
        for (var i = 0; i < 3; i++) changeOf(before[i], after[i], hits: [1000]),
      ]);
      expect(h.haptics, hasLength(3));
      expect(find.text('−₹1,000'), findsNWidgets(3));
      await tester.pumpAndSettle();
    });
  });

  group('the hold during an SMS drain', () {
    testWidgets('scan drops merge while draining and play as one combo '
        'after the settle', (tester) async {
      final h = DamageHarness(tester);
      final c0 = card('A');
      final c1 = card('A', spent: 100);
      final c2 = card('A', spent: 300);
      final c3 = card('A', spent: 600);
      await h.start([c0]);
      await h.setDraining(true);

      await h.apply(
        [c1],
        [
          changeOf(c0, c1, hits: [100], scan: true),
        ],
      );
      await pumpMs(tester, 16);
      // Held: the bar keeps its old value and nothing plays.
      expect(h.painter('A').trail, isNull);
      expect(h.painter('A').ratio, 1);
      expect(h.label('A'), '₹8,000 / ₹8,000');
      expect(h.haptics, isEmpty);

      await h.apply(
        [c2],
        [
          changeOf(c1, c2, hits: [200], scan: true),
        ],
      );
      await pumpMs(tester, 16);
      await h.apply(
        [c3],
        [
          changeOf(c2, c3, hits: [300], scan: true),
        ],
      );
      await pumpMs(tester, 500);
      expect(h.haptics, isEmpty);
      expect(h.painter('A').ratio, 1);

      await h.setDraining(false);
      // The settle window still holds.
      await pumpMs(tester, settleMs - 10);
      expect(h.haptics, isEmpty);
      expect(h.painter('A').trail, isNull);
      await pumpMs(tester, 20); // just past the settle: the hold lifted
      await tester.pump();
      expect(h.haptics, [medium]);
      expect(find.text('−₹100'), findsOneWidget);
      expect(find.text('−₹200'), findsNothing);
      await pumpMs(tester, comboGapMs + 1);
      expect(h.haptics, hasLength(2));
      expect(find.text('−₹200'), findsOneWidget);
      await pumpMs(tester, comboGapMs);
      expect(h.haptics, [medium, medium, medium]);
      expect(find.text('−₹300'), findsOneWidget);
      await tester.pumpAndSettle();
      expect(h.haptics, hasLength(3));
      expect(h.painter('A').trail, isNull);
      expect(h.painter('A').ratio, closeTo(7400 / 8000, 1e-9));
    });

    testWidgets('a batch landing in the settle window still merges', (
      tester,
    ) async {
      final h = DamageHarness(tester);
      final c0 = card('A');
      final c1 = card('A', spent: 100);
      final c2 = card('A', spent: 300);
      await h.start([c0]);
      await h.setDraining(true);
      await h.apply(
        [c1],
        [
          changeOf(c0, c1, hits: [100], scan: true),
        ],
      );
      await h.setDraining(false);
      await pumpMs(tester, 50);
      await h.apply(
        [c2],
        [
          changeOf(c1, c2, hits: [200], scan: true),
        ],
      );
      await pumpMs(tester, 50);
      expect(h.haptics, isEmpty);
      await tester.pumpAndSettle();
      expect(h.haptics, [medium, medium]);
    });

    testWidgets('a drain starting during the settle keeps holding', (
      tester,
    ) async {
      final h = DamageHarness(tester);
      final c0 = card('A');
      final c1 = card('A', spent: 100);
      await h.start([c0]);
      await h.setDraining(true);
      await h.apply(
        [c1],
        [
          changeOf(c0, c1, hits: [100], scan: true),
        ],
      );
      await h.setDraining(false);
      await pumpMs(tester, 50);
      await h.setDraining(true);
      await pumpMs(tester, 500);
      expect(h.haptics, isEmpty);
      await h.setDraining(false);
      await tester.pumpAndSettle();
      expect(h.haptics, [medium]);
    });

    testWidgets('a user drop while draining starts at once', (tester) async {
      final h = DamageHarness(tester);
      final before = card('A');
      final after = card('A', spent: 450);
      await h.start([before]);
      await h.setDraining(true);
      await h.apply(
        [after],
        [
          changeOf(before, after, hits: [450]),
        ],
      );
      expect(h.painter('A').trail, isNotNull);
      expect(h.haptics, [medium]);
      expect(find.text('−₹450'), findsOneWidget);
      await tester.pumpAndSettle();
      await h.setDraining(false);
      await tester.pumpAndSettle();
      expect(h.haptics, [medium]);
    });

    testWidgets('a held scan drop merged with a user drop starts at once', (
      tester,
    ) async {
      final h = DamageHarness(tester);
      final c0 = card('A');
      final c1 = card('A', spent: 100);
      final c2 = card('A', spent: 300);
      await h.start([c0]);
      await h.setDraining(true);
      await h.apply(
        [c1],
        [
          changeOf(c0, c1, hits: [100], scan: true),
        ],
      );
      await pumpMs(tester, 16);
      expect(h.haptics, isEmpty);
      await h.apply(
        [c2],
        [
          changeOf(c1, c2, hits: [200]),
        ],
      );
      expect(h.haptics, [medium]);
      expect(find.text('−₹100'), findsOneWidget);
      await tester.pumpAndSettle();
      expect(h.haptics, [medium, medium]);
      expect(h.painter('A').ratio, closeTo(7700 / 8000, 1e-9));
    });

    testWidgets('a playing bar still retargets while draining', (tester) async {
      final h = DamageHarness(tester);
      final a = card('A');
      final b = card('A', spent: 2000);
      final c = card('A', spent: 3000);
      await h.start([a]);
      await h.apply(
        [b],
        [
          changeOf(a, b, hits: [2000], scan: true),
        ],
      );
      await pumpMs(tester, 60);
      expect(h.painter('A').trail, isNotNull);
      final mid = h.painter('A').ratio;

      await h.setDraining(true);
      await h.apply(
        [c],
        [
          changeOf(b, c, hits: [1000], scan: true),
        ],
      );
      expect(h.painter('A').ratio, closeTo(mid, 0.02));
      await pumpMs(tester, 130);
      expect(h.painter('A').ratio, closeTo(5000 / 8000, 1e-9));
      expect(h.haptics, [medium, medium]);
      await h.setDraining(false);
      await tester.pumpAndSettle();
      expect(h.haptics, [medium, medium]);
    });

    testWidgets('with reduced motion the merged total shows once, with one '
        'haptic', (tester) async {
      final h = DamageHarness(tester);
      final c0 = card('A');
      final c1 = card('A', spent: 250);
      final c2 = card('A', spent: 500);
      final c3 = card('A', spent: 750);
      await h.start([c0], disableAnimations: true);
      await h.setDraining(true);
      await h.apply(
        [c1],
        [
          changeOf(c0, c1, hits: [250], scan: true),
        ],
      );
      await h.apply(
        [c2],
        [
          changeOf(c1, c2, hits: [250], scan: true),
        ],
      );
      await h.apply(
        [c3],
        [
          changeOf(c2, c3, hits: [250], scan: true),
        ],
      );
      await pumpMs(tester, 16);
      expect(h.haptics, isEmpty);
      expect(find.textContaining('−₹'), findsNothing);
      await h.setDraining(false);
      await pumpMs(tester, settleMs + 10);
      await tester.pump();
      expect(find.text('−₹750'), findsOneWidget);
      expect(find.text('−₹250'), findsNothing);
      expect(h.haptics, [medium]);
      expect(h.painter('A').ratio, closeTo(7250 / 8000, 1e-9));
      await tester.pumpAndSettle();
      expect(h.haptics, [medium]);
    });

    testWidgets('a scope mounted mid-drain holds until the drain ends', (
      tester,
    ) async {
      final h = DamageHarness(tester);
      final c0 = card('A');
      final c1 = card('A', spent: 100);
      final c2 = card('A', spent: 300);
      await h.start([c0], draining: true);
      await h.apply(
        [c1],
        [
          changeOf(c0, c1, hits: [100], scan: true),
        ],
      );
      await h.apply(
        [c2],
        [
          changeOf(c1, c2, hits: [200], scan: true),
        ],
      );
      await pumpMs(tester, 500);
      expect(h.haptics, isEmpty);
      expect(h.painter('A').trail, isNull);
      expect(h.painter('A').ratio, 1);

      await h.setDraining(false);
      await pumpMs(tester, settleMs - 10);
      expect(h.haptics, isEmpty);
      await pumpMs(tester, 20);
      await tester.pump();
      expect(h.haptics, [medium]);
      expect(find.text('−₹100'), findsOneWidget);
      await pumpMs(tester, comboGapMs + 1);
      expect(h.haptics, [medium, medium]);
      expect(find.text('−₹200'), findsOneWidget);
      await tester.pumpAndSettle();
      expect(h.haptics, [medium, medium]);
      expect(h.painter('A').ratio, closeTo(7700 / 8000, 1e-9));
    });
  });

  testWidgets('a user change is announced once; a scan change is silent', (
    tester,
  ) async {
    final h = DamageHarness(tester);
    final before = [card('A'), card('B')];
    final after = [card('A', spent: 450), card('B', spent: 300)];
    await h.start(before);
    tester.takeAnnouncements();
    await h.apply(after, [
      changeOf(before[0], after[0], hits: [450]),
      changeOf(before[1], after[1], hits: [300], scan: true),
    ]);
    await tester.pumpAndSettle();
    final announcements = tester.takeAnnouncements();
    expect(announcements, hasLength(1));
    expect(
      announcements.single.message,
      HealthBar.semanticsLabel(l10n, after[0]),
    );
  });

  group('through BudgetManeApp', () {
    late AppDatabase db;
    late ProviderContainer container;
    final now = localMs(ist, 2026, 10, 20, 9);
    final haptics = <Object?>[];

    setUp(() async {
      db = openTestDatabase();
      container = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(
            FixedClock(now, offsetAt: fixedZone(ist)),
          ),
          stillClockTickOverride(),
        ],
      );
      await container.read(categoryRepositoryProvider).seedIfEmpty();
      await markOnboarded(container);
      final food = (await db.select(db.categories).get())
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
      await container
          .read(transactionRepositoryProvider)
          .restore(
            Transaction(
              id: 'old',
              direction: TransactionDirection.debit,
              amount: Money(300000, 'INR'),
              merchant: 'Swiggy',
              categoryId: food,
              occurredAt: now,
              createdAt: now,
              origin: TransactionOrigin.sms,
              status: TransactionStatus.auto,
              sourceHash: 'h-old',
            ),
          );
      haptics.clear();
    });

    tearDown(() async {
      container.dispose();
      await db.close();
    });

    /// Records haptics and pumps the onboarded app on Home.
    Future<void> pumpApp(WidgetTester tester) async {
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
    }

    testWidgets('a cold start with existing spend shows no damage, a new '
        'scan row does', (tester) async {
      await pumpApp(tester);
      expect(find.byType(HealthBar), findsOneWidget);
      expect(find.text('₹5,000 / ₹8,000'), findsOneWidget);
      expect(onBar('−₹450'), findsNothing);
      expect(haptics, isEmpty);

      final food = (await tester.runAsync(
        () => db.select(db.categories).get(),
      ))!.firstWhere((c) => c.slug == 'food').id;
      await tester.runAsync(
        () => container
            .read(transactionRepositoryProvider)
            .restore(
              Transaction(
                id: 'new',
                direction: TransactionDirection.debit,
                amount: Money(45000, 'INR'),
                merchant: 'Swiggy',
                categoryId: food,
                occurredAt: now,
                createdAt: now,
                origin: TransactionOrigin.sms,
                status: TransactionStatus.auto,
                sourceHash: 'h-new',
              ),
            ),
      );
      for (var i = 0; i < 5; i++) {
        await pumpMs(tester, 16);
      }
      expect(onBar('−₹450'), findsOneWidget);
      expect(haptics, [medium]);
      await tester.pumpAndSettle();
      expect(find.text('₹4,550 / ₹8,000'), findsOneWidget);
      expect(onBar('−₹450'), findsNothing);
    });

    testWidgets('a manual add through the notifier hits the bar and is '
        'announced once', (tester) async {
      await pumpApp(tester);
      tester.takeAnnouncements();
      final food = (await tester.runAsync(
        () => db.select(db.categories).get(),
      ))!.firstWhere((c) => c.slug == 'food').id;
      await tester.runAsync(
        () => container
            .read(transactionsProvider.notifier)
            .add(
              direction: TransactionDirection.debit,
              amountText: '450',
              currency: 'INR',
              merchant: 'Cafe',
              categoryId: food,
              date: DateTime(2026, 10, 20),
            ),
      );
      for (var i = 0; i < 5; i++) {
        await pumpMs(tester, 16);
      }
      expect(onBar('−₹450'), findsOneWidget);
      expect(haptics, [medium]);
      await tester.pumpAndSettle();
      expect(find.text('₹4,550 / ₹8,000'), findsOneWidget);
      final announcements = tester.takeAnnouncements();
      expect(announcements, hasLength(1));
      expect(
        announcements.single.message,
        contains('budget, ₹4,550 of ₹8,000 left'),
      );
    });
  });
}
