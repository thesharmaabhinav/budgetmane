import 'package:budgetmane/data/db/app_database.dart';
import 'package:budgetmane/data/errors/data_error.dart';
import 'package:budgetmane/data/repositories/award_repository.dart';
import 'package:budgetmane/domain/game/model/award_unlock.dart';
import 'package:budgetmane/domain/ledger/model/transaction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_direction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_origin.dart';
import 'package:budgetmane/domain/ledger/model/transaction_status.dart';
import 'package:budgetmane/domain/money/model/money.dart';
import 'package:budgetmane/main.dart';
import 'package:budgetmane/state/award_evaluator.dart';
import 'package:budgetmane/state/categories/categories_provider.dart';
import 'package:budgetmane/state/transactions/transactions_provider.dart';
import 'package:budgetmane/ui/shell/registrations.dart';
import 'package:budgetmane/l10n/app_localizations.dart';
import 'package:budgetmane/state/backup/restoring_provider.dart';
import 'package:budgetmane/state/celebration_queue.dart';
import 'package:budgetmane/state/clock_provider.dart';
import 'package:budgetmane/state/database_provider.dart';
import 'package:budgetmane/state/game/award_repository_provider.dart';
import 'package:budgetmane/ui/overlays/celebration_host.dart';
import 'package:budgetmane/ui/theme/app_theme.dart';
import 'package:budgetmane/ui/theme/app_tokens.dart';
import 'package:budgetmane/ui/widgets/award_medal.dart';
import 'package:budgetmane/ui/widgets/sheets/app_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/damage_harness.dart' show heavy;
import '../../support/fixed_clock.dart';
import '../../support/onboarded.dart';
import '../../support/still_clock_tick.dart';
import '../../support/test_database.dart';

const _now = 1800000000000;

/// An [AwardRepository] whose [markSeen] always fails.
class _FailingSeen extends AwardRepository {
  _FailingSeen(super.db);

  @override
  Future<void> markSeen(Iterable<String> ids, int seenAt) async =>
      throw DataError(Exception('disk full'), StackTrace.current);
}

/// An [AwardRepository] whose [markSeen] returns only after its write's
/// stream emission has landed, as can happen on a device.
class _SlowSeen extends AwardRepository {
  _SlowSeen(super.db);

  @override
  Future<void> markSeen(Iterable<String> ids, int seenAt) async {
    await super.markSeen(ids, seenAt);
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
}

/// A [CelebrationHost] over a test home, a real in-memory database and the
/// real providers.
class _Harness {
  _Harness(this.tester);

  final WidgetTester tester;
  late AppDatabase db;
  late ProviderContainer container;
  final haptics = <Object?>[];
  late BuildContext home;

  /// How often the home's own back handler ran.
  int homeBacks = 0;

  Future<void> setUp({bool failSeen = false, bool slowSeen = false}) async {
    db = openTestDatabase();
    container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        clockProvider.overrideWithValue(FixedClock(_now)),
        stillClockTickOverride(),
        if (failSeen)
          awardRepositoryProvider.overrideWithValue(_FailingSeen(db)),
        if (slowSeen) awardRepositoryProvider.overrideWithValue(_SlowSeen(db)),
      ],
    );
    addTearDown(() async {
      container.dispose();
      await tester.runAsync(db.close);
    });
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
  }

  Future<void> pump({bool disableAnimations = false}) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          theme: AppTheme.light,
          builder: (context, app) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(disableAnimations: disableAnimations),
            child: app!,
          ),
          home: CelebrationHost(
            child: PopScope(
              canPop: false,
              onPopInvokedWithResult: (didPop, _) {
                if (!didPop) homeBacks++;
              },
              child: Scaffold(
                body: Builder(
                  builder: (context) {
                    home = context;
                    return Center(
                      child: TextButton(
                        autofocus: true,
                        onPressed: () {},
                        child: const Text('home'),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await settleDb();
  }

  /// Lets the database and its streams catch up.
  Future<void> settleDb() async {
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
  }

  Future<void> unlock(List<String> ids, {int at = _now - 1000}) async {
    await tester.runAsync(
      () => container.read(awardRepositoryProvider).unlock(ids, at),
    );
    await settleDb();
  }

  Future<List<AwardUnlock>> rows() async =>
      (await tester.runAsync(AwardRepository(db).all))!;

  /// Advances fake time by [d], then lets the database catch up.
  Future<void> wait(Duration d) async {
    await tester.pump(d);
    await tester.pump();
    await settleDb();
  }

  /// Ends the entry and confetti.
  Future<void> settle() async {
    await tester.pump(const Duration(seconds: 6));
    await tester.pump();
  }

  Future<void> tapNice() async {
    await tester.tap(find.text('Nice'));
    await tester.pump();
    await settleDb();
    await settleDb();
  }
}

Finder get _celebration => find.text('Award unlocked'.toUpperCase());

void main() {
  test('the first celebration waits out the level-up pulse', () {
    expect(firstCelebrationDelay > AppMotion.levelUp, isTrue);
  });

  testWidgets('one unlock: nothing before 4s, then the overlay, a heavy '
      'haptic and the announcement', (tester) async {
    final h = _Harness(tester);
    await h.setUp();
    await h.pump();
    tester.takeAnnouncements();
    await h.unlock(['first-log']);

    await h.wait(const Duration(milliseconds: 3900));
    expect(find.text('First log'), findsNothing);
    expect(h.haptics, isEmpty);

    await h.wait(const Duration(milliseconds: 100));
    expect(find.text('First log'), findsOneWidget);
    expect(find.text('Logged your first transaction'), findsOneWidget);
    expect(_celebration, findsOneWidget);
    expect(h.haptics, [heavy]);
    expect(tester.takeAnnouncements().map((a) => a.message), [
      'Award unlocked: First log',
    ]);
    await h.settle();
    expect(h.haptics, [heavy]);
  });

  testWidgets('tapping Nice pops it and marks it seen; it never replays', (
    tester,
  ) async {
    final h = _Harness(tester);
    await h.setUp();
    await h.pump();
    await h.unlock(['first-log']);
    await h.wait(firstCelebrationDelay);
    await h.settle();

    await h.tapNice();
    expect(find.text('First log'), findsNothing);
    expect((await h.rows()).single.seenAt, _now);

    await h.wait(const Duration(seconds: 20));
    expect(find.text('First log'), findsNothing);
    expect(h.haptics, [heavy]);
  });

  testWidgets('a tap anywhere dismisses it too', (tester) async {
    final h = _Harness(tester);
    await h.setUp();
    await h.pump();
    await h.unlock(['first-log']);
    await h.wait(firstCelebrationDelay);
    await h.settle();

    await tester.tapAt(const Offset(10, 10));
    await tester.pump();
    await h.settleDb();
    expect(find.text('First log'), findsNothing);
    expect((await h.rows()).single.seenAt, _now);
  });

  testWidgets('back dismisses it and not the screen below', (tester) async {
    final h = _Harness(tester);
    await h.setUp();
    await h.pump();
    await h.unlock(['first-log']);
    await h.wait(firstCelebrationDelay);
    await h.settle();

    await tester.binding.handlePopRoute();
    await tester.pump();
    await h.settleDb();
    expect(find.text('First log'), findsNothing);
    expect(h.homeBacks, 0);
    expect((await h.rows()).single.seenAt, _now);
  });

  testWidgets('two unlocks: the second shows 6s after the first is dismissed', (
    tester,
  ) async {
    final h = _Harness(tester);
    await h.setUp();
    await h.pump();
    await h.unlock(['first-log', 'first-budget']);
    await h.wait(firstCelebrationDelay);
    expect(find.text('First log'), findsOneWidget);
    await h.settle();
    await h.tapNice();

    await h.wait(const Duration(milliseconds: 5900));
    expect(find.text('First budget'), findsNothing);
    await h.wait(const Duration(milliseconds: 100));
    expect(find.text('First budget'), findsOneWidget);
    await h.settle();
    await h.tapNice();
    expect(h.haptics, [heavy, heavy]);
    expect((await h.rows()).every((r) => r.seenAt == _now), isTrue);
  });

  testWidgets('exactly 3 unseen play as three singles', (tester) async {
    final h = _Harness(tester);
    await h.setUp();
    await h.pump();
    await h.unlock(['first-log', 'first-budget', 'survivor']);
    var delay = firstCelebrationDelay;
    for (final title in ['First log', 'First budget', 'Survivor']) {
      await h.wait(delay);
      expect(find.text(title), findsOneWidget);
      expect(find.byType(AwardMedal), findsOneWidget);
      await h.settle();
      await h.tapNice();
      delay = nextCelebrationDelay;
    }
    expect(h.haptics, [heavy, heavy, heavy]);
  });

  testWidgets('more than 3 unseen show one summary', (tester) async {
    final h = _Harness(tester);
    await h.setUp();
    await h.pump();
    tester.takeAnnouncements();
    await h.unlock(['first-log', 'first-budget', 'survivor', 'level-5']);
    await h.wait(firstCelebrationDelay);
    expect(find.text('4 awards unlocked'), findsOneWidget);
    expect(find.byType(AwardMedal), findsNWidgets(4));
    for (final t in ['First log', 'First budget', 'Survivor', 'Level 5']) {
      expect(find.text(t), findsOneWidget);
    }
    expect(tester.takeAnnouncements().map((a) => a.message), [
      '4 awards unlocked',
    ]);
    await h.settle();
    await h.tapNice();
    final rows = await h.rows();
    expect(rows, hasLength(4));
    expect(rows.every((r) => r.seenAt == _now), isTrue);
    await h.wait(const Duration(seconds: 20));
    expect(h.haptics, [heavy]);
  });

  for (final modal in ['sheet', 'dialog']) {
    testWidgets('it waits while a $modal is open', (tester) async {
      final h = _Harness(tester);
      await h.setUp();
      await h.pump();
      if (modal == 'sheet') {
        showAppSheet<void>(
          context: h.home,
          builder: (_) => const SizedBox(height: 200, child: Text('modal')),
        );
      } else {
        showDialog<void>(
          context: h.home,
          builder: (_) => const AlertDialog(content: Text('modal')),
        );
      }
      await tester.pumpAndSettle();
      await h.unlock(['first-log']);
      await h.wait(const Duration(seconds: 10));
      expect(find.text('First log'), findsNothing);

      Navigator.of(h.home, rootNavigator: true).pop();
      await tester.pumpAndSettle();
      expect(find.text('modal'), findsNothing);
      expect(find.text('First log'), findsOneWidget);
      expect(h.haptics, [heavy]);
    });
  }

  testWidgets('it waits while a restore runs', (tester) async {
    final h = _Harness(tester);
    await h.setUp();
    await h.pump();
    h.container.read(restoringProvider.notifier).set(true);
    await h.unlock(['first-log']);
    await h.wait(const Duration(seconds: 10));
    expect(find.text('First log'), findsNothing);

    h.container.read(restoringProvider.notifier).set(false);
    await tester.pump();
    await tester.pump();
    expect(find.text('First log'), findsOneWidget);
  });

  testWidgets('an app killed before dismissal replays it after launch', (
    tester,
  ) async {
    final h = _Harness(tester);
    await h.setUp();
    await h.pump();
    await h.unlock(['first-log']);
    await h.wait(firstCelebrationDelay);
    expect(find.text('First log'), findsOneWidget);

    // "Killed": the tree goes away without a dismissal.
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 6));
    expect((await h.rows()).single.seenAt, isNull);

    await h.pump();
    await h.wait(const Duration(milliseconds: 3900));
    expect(find.text('First log'), findsNothing);
    await h.wait(const Duration(milliseconds: 100));
    expect(find.text('First log'), findsOneWidget);
  });

  testWidgets('reduce motion: a plain dialog with a static medal, still a '
      'haptic and an announcement', (tester) async {
    final h = _Harness(tester);
    await h.setUp();
    await h.pump(disableAnimations: true);
    tester.takeAnnouncements();
    await h.unlock(['first-log']);
    await h.wait(firstCelebrationDelay);

    expect(find.byType(Dialog), findsOneWidget);
    expect(find.byType(AwardMedal), findsOneWidget);
    expect(find.text('First log'), findsOneWidget);
    expect(
      find.ancestor(
        of: find.byType(AwardMedal),
        matching: find.byWidgetPredicate(
          (w) => w is Transform && w.transform.storage[0] != 1,
        ),
      ),
      findsNothing,
    );
    expect(
      ModalRoute.of(tester.element(find.byType(AwardMedal))),
      isA<DialogRoute<void>>(),
    );
    expect(tester.hasRunningAnimations, isFalse);
    expect(h.haptics, [heavy]);
    expect(tester.takeAnnouncements().map((a) => a.message), [
      'Award unlocked: First log',
    ]);

    // A tap outside the dialog dismisses it.
    await tester.tapAt(const Offset(5, 5));
    await tester.pump();
    await h.settleDb();
    expect(find.byType(Dialog), findsNothing);
    expect((await h.rows()).single.seenAt, _now);
  });

  testWidgets('reduce motion: a tap on the dialog itself dismisses it', (
    tester,
  ) async {
    final h = _Harness(tester);
    await h.setUp();
    await h.pump(disableAnimations: true);
    await h.unlock(['first-log']);
    await h.wait(firstCelebrationDelay);
    expect(find.byType(Dialog), findsOneWidget);

    await tester.tap(find.text('First log'));
    await tester.pump();
    await h.settleDb();
    expect(find.byType(Dialog), findsNothing);
    expect((await h.rows()).single.seenAt, _now);
  });

  testWidgets('animated: the medal scales in and confetti falls', (
    tester,
  ) async {
    final h = _Harness(tester);
    await h.setUp();
    await h.pump();
    await h.unlock(['first-log']);
    // Plain pumps: fake time moves only as far as asked.
    await tester.pump(firstCelebrationDelay);
    await tester.pump(const Duration(milliseconds: 100));

    double medalScale() {
      final scales = tester
          .widgetList<Transform>(
            find.ancestor(
              of: find.byType(AwardMedal),
              matching: find.byType(Transform),
            ),
          )
          .map((t) => t.transform.storage[0])
          .where((s) => s != 1);
      return scales.isEmpty ? 1 : scales.single;
    }

    expect(medalScale(), lessThan(1));
    expect(medalScale(), greaterThanOrEqualTo(0.74));
    final confetti = find.byWidgetPredicate(
      (w) =>
          w is CustomPaint &&
          w.painter.runtimeType.toString() == '_ConfettiPainter',
    );
    expect(confetti, findsOneWidget);

    await tester.pump(const Duration(milliseconds: 900));
    expect(medalScale(), 1);
    await h.settle();
    expect(medalScale(), 1);
    expect(confetti, findsOneWidget);
    expect(find.byType(Dialog), findsNothing);
  });

  testWidgets('an unknown award id is skipped; the known one still plays', (
    tester,
  ) async {
    final h = _Harness(tester);
    await h.setUp();
    await h.pump();
    await tester.runAsync(
      () => h.db
          .into(h.db.awardUnlocks)
          .insert(
            AwardUnlocksCompanion.insert(
              awardId: 'retired-award',
              unlockedAt: _now - 5000,
            ),
          ),
    );
    await h.settleDb();
    await h.unlock(['first-log']);
    await h.wait(firstCelebrationDelay);
    expect(tester.takeException(), isNull);
    expect(find.text('First log'), findsOneWidget);
    expect(find.byType(AwardMedal), findsOneWidget);
    await h.settle();
    await h.tapNice();
    final firstLog = (await h.rows()).firstWhere(
      (r) => r.awardId == 'first-log',
    );
    expect(firstLog.seenAt, _now);
  });

  testWidgets('a new run after a dismissal waits 4s, not 6s', (tester) async {
    final h = _Harness(tester);
    await h.setUp(slowSeen: true);
    await h.pump();
    await h.unlock(['first-log']);
    await h.wait(firstCelebrationDelay);
    await h.settle();
    await h.tapNice();
    await h.wait(const Duration(seconds: 30));

    await h.unlock(['first-budget']);
    await h.wait(const Duration(milliseconds: 3900));
    expect(find.text('First budget'), findsNothing);
    await h.wait(const Duration(milliseconds: 100));
    expect(find.text('First budget'), findsOneWidget);
  });

  testWidgets('it waits while the app is in the background', (tester) async {
    final h = _Harness(tester);
    await h.setUp();
    await h.pump();
    addTearDown(
      () => tester.binding.handleAppLifecycleStateChanged(
        AppLifecycleState.resumed,
      ),
    );
    for (final state in const [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await h.unlock(['first-log']);
    await h.wait(const Duration(seconds: 10));
    expect(find.text('First log'), findsNothing);
    expect(h.haptics, isEmpty);

    for (final state in const [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pump();
    await tester.pump();
    expect(find.text('First log'), findsOneWidget);
    expect(h.haptics, [heavy]);
  });

  testWidgets('focus moves to Nice and back afterwards', (tester) async {
    final h = _Harness(tester);
    await h.setUp();
    await h.pump();
    final homeFocus = FocusManager.instance.primaryFocus;
    expect(homeFocus, isNotNull);
    await h.unlock(['first-log']);
    await h.wait(firstCelebrationDelay);
    await h.settle();

    final focused = FocusManager.instance.primaryFocus!.context!;
    expect(
      find.ancestor(
        of: find.byWidget(focused.widget),
        matching: find.byType(FilledButton),
      ),
      findsOneWidget,
    );

    await h.tapNice();
    await tester.pump();
    expect(FocusManager.instance.primaryFocus, homeFocus);
  });

  testWidgets('a failed markSeen still closes it; the row stays unseen', (
    tester,
  ) async {
    final h = _Harness(tester);
    await h.setUp(failSeen: true);
    await h.pump();
    await h.unlock(['first-log']);
    await h.wait(firstCelebrationDelay);
    await h.settle();
    await h.tapNice();
    expect(find.text('First log'), findsNothing);
    expect((await h.rows()).single.seenAt, isNull);

    // Not again in this run.
    await h.wait(const Duration(seconds: 20));
    expect(find.text('First log'), findsNothing);
    expect(h.haptics, [heavy]);

    // After a restart it replays after the first delay.
    await tester.pumpWidget(const SizedBox());
    await h.pump();
    await h.wait(firstCelebrationDelay);
    expect(find.text('First log'), findsOneWidget);
  });

  group('at 200% text on a 360dp phone', () {
    setUp(() {
      TestWidgetsFlutterBinding
              .instance
              .platformDispatcher
              .textScaleFactorTestValue =
          2.0;
    });
    tearDown(() {
      TestWidgetsFlutterBinding.instance.platformDispatcher
          .clearTextScaleFactorTestValue();
    });

    void usePhone(WidgetTester tester) {
      tester.view.devicePixelRatio = 3;
      tester.view.physicalSize = const Size(360 * 3, 740 * 3);
      addTearDown(tester.view.reset);
    }

    Future<void> checkGuidelines(WidgetTester tester) async {
      expect(tester.takeException(), isNull);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));
    }

    for (final reduce in [false, true]) {
      for (final ids in [
        ['comeback'],
        [
          'first-log',
          'first-budget',
          'survivor',
          'period-streak-12',
          'comeback',
        ],
      ]) {
        testWidgets('${ids.length} unseen, reduce motion $reduce', (
          tester,
        ) async {
          final handle = tester.ensureSemantics();
          usePhone(tester);
          final h = _Harness(tester);
          await h.setUp();
          await h.pump(disableAnimations: reduce);
          await h.unlock(ids);
          await h.wait(firstCelebrationDelay);
          await h.settle();
          expect(find.text('Nice'), findsOneWidget);
          await checkGuidelines(tester);
          await tester.dragUntilVisible(
            find.text('Nice'),
            find.byType(SingleChildScrollView).last,
            const Offset(0, -200),
          );
          await tester.pumpAndSettle();
          await checkGuidelines(tester);
          handle.dispose();
        });
      }
    }
  });

  group('through BudgetManeApp', () {
    late AppDatabase db;
    late ProviderContainer container;
    final haptics = <Object?>[];

    setUp(() async {
      haptics.clear();
      db = openTestDatabase();
      container = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(FixedClock(_now)),
          stillClockTickOverride(),
        ],
      );
      await container.read(categoryRepositoryProvider).seedIfEmpty();
      // As bootstrap does: the evaluator listens for the app's lifetime.
      container.listen(awardEvaluatorProvider, (_, _) {});
    });

    tearDown(() async {
      container.dispose();
      await db.close();
    });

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

    Future<void> settleDb(WidgetTester tester) async {
      for (var i = 0; i < 3; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5)),
        );
        await tester.pump();
      }
    }

    /// Unmounts the app, so the shell's timers stop before the pending-timer
    /// check.
    Future<void> unmount(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 10));
    }

    testWidgets('an unlock by the evaluator celebrates with no caller', (
      tester,
    ) async {
      await tester.runAsync(() => markOnboarded(container));
      await pumpApp(tester);
      expect(find.byType(CelebrationHost), findsOneWidget);

      final food = (await tester.runAsync(
        () => db.select(db.categories).get(),
      ))!.firstWhere((c) => c.slug == 'food').id;
      await tester.runAsync(
        () => container
            .read(transactionRepositoryProvider)
            .restore(
              Transaction(
                id: 'tx1',
                direction: TransactionDirection.debit,
                amount: Money(45000, 'INR'),
                merchant: 'Swiggy',
                categoryId: food,
                occurredAt: _now - 1000,
                createdAt: _now - 1000,
                origin: TransactionOrigin.manual,
                status: TransactionStatus.manual,
              ),
            ),
      );
      await settleDb(tester);
      final unlocked = (await tester.runAsync(AwardRepository(db).all))!;
      expect(unlocked.map((u) => u.awardId), contains('first-log'));
      expect(find.text('First log'), findsNothing);

      await tester.pump(firstCelebrationDelay);
      await tester.pump();
      expect(find.text('First log'), findsOneWidget);
      expect(haptics, contains(heavy));

      await tester.pump(const Duration(seconds: 6));
      await tester.tap(find.text('Nice'));
      await tester.pump();
      await settleDb(tester);
      expect(find.text('First log'), findsNothing);
      final seen = (await tester.runAsync(AwardRepository(db).all))!;
      expect(seen.firstWhere((u) => u.awardId == 'first-log').seenAt, _now);
      await unmount(tester);
    });

    testWidgets('nothing celebrates during onboarding; it plays 4s after '
        'the shell shows', (tester) async {
      await tester.runAsync(
        () => container.read(awardRepositoryProvider).unlock(['survivor'], 1),
      );
      await pumpApp(tester);
      expect(find.byType(CelebrationHost), findsNothing);
      await tester.pump(const Duration(seconds: 10));
      await tester.pump();
      expect(find.text('Survivor'), findsNothing);

      await tester.runAsync(() => markOnboarded(container));
      await tester.pump();
      await settleDb(tester);
      expect(find.byType(CelebrationHost), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 3900));
      await tester.pump();
      expect(find.text('Survivor'), findsNothing);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump();
      expect(find.text('Survivor'), findsOneWidget);
      await unmount(tester);
    });
  });
}
