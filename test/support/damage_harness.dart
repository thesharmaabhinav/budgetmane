import 'package:budgetmane/domain/budget/model/bar_change.dart';
import 'package:budgetmane/domain/budget/model/budget.dart';
import 'package:budgetmane/domain/budget/model/budget_card_data.dart';
import 'package:budgetmane/domain/budget/model/budget_view.dart';
import 'package:budgetmane/domain/budget/model/hp_band.dart';
import 'package:budgetmane/domain/budget/rules/bar_changes.dart';
import 'package:budgetmane/domain/ledger/model/category.dart';
import 'package:budgetmane/domain/ledger/model/transaction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_direction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_origin.dart';
import 'package:budgetmane/domain/ledger/model/transaction_status.dart';
import 'package:budgetmane/domain/money/model/money.dart';
import 'package:budgetmane/domain/time/model/time_range.dart';
import 'package:budgetmane/l10n/app_localizations.dart';
import 'package:budgetmane/state/budget/bar_changes_provider.dart';
import 'package:budgetmane/state/budget/budgets_provider.dart';
import 'package:budgetmane/state/sms/sms_import_notifier.dart';
import 'package:budgetmane/ui/animation/damage_queue.dart';
import 'package:budgetmane/ui/theme/app_theme.dart';
import 'package:budgetmane/ui/widgets/budget_card.dart';
import 'package:budgetmane/ui/widgets/health_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// The arguments of a medium and a heavy `HapticFeedback.vibrate` call.
const medium = 'HapticFeedbackType.mediumImpact';
const heavy = 'HapticFeedbackType.heavyImpact';

Money inr(int rupees) => Money(rupees * 100, 'INR');

/// Card data for budget [id] on a category named [name], in INR rupees,
/// with [spent] of [limit] spent this period. Max HP, HP, ratio and band
/// follow the AD-7 rules, worked out here for fixtures only.
BudgetCardData card(String id, {int limit = 8000, int spent = 0}) {
  final hp = limit - spent;
  final ratio = (hp / limit).clamp(-1.0, 1.0);
  return BudgetCardData(
    view: BudgetView(
      budget: Budget(
        id: id,
        categoryId: 'cat-$id',
        currency: 'INR',
        carryPenalty: false,
        startedAt: 0,
      ),
      period: const TimeRange(0, 1000),
      limit: inr(limit),
      maxHp: inr(limit),
      netSpend: inr(spent),
      hp: inr(hp),
      hpRatio: ratio,
      carried: inr(0),
      periodStreak: 0,
    ),
    category: Category(
      id: 'cat-$id',
      name: id,
      iconKey: 'forkKnife',
      colorToken: 'cat-food',
      slug: id,
    ),
    daysLeft: 12,
    band: ratio < 0
        ? HpBand.debt
        : ratio < 0.4
        ? HpBand.low
        : HpBand.healthy,
  );
}

var _txSeq = 0;

/// The change of [before] to [after] (same budget) where [hits] (rupees) are
/// new debits, made by the user unless [scan].
BarChange changeOf(
  BudgetCardData before,
  BudgetCardData after, {
  List<int> hits = const [],
  bool scan = false,
}) {
  final rows = [
    for (final h in hits)
      Transaction(
        id: 'tx${_txSeq++}',
        direction: TransactionDirection.debit,
        amount: inr(h),
        merchant: 'Shop',
        categoryId: after.view.budget.categoryId,
        occurredAt: 10,
        createdAt: _txSeq,
        origin: scan ? TransactionOrigin.sms : TransactionOrigin.manual,
        status: scan ? TransactionStatus.auto : TransactionStatus.manual,
      ),
  ];
  return barChanges(
    [before.view],
    [after.view],
    const [],
    rows,
    const {},
  ).single;
}

/// A [BarChangesNotifier] whose batches a test pushes.
class FakeBarChanges extends BarChangesNotifier {
  @override
  BarChangeBatch build() =>
      BarChangeBatch(seq: 0, changes: const [], activePeriodStarts: const {});

  void push(List<BarChange> changes, {Map<String, int>? active}) =>
      state = BarChangeBatch(
        seq: state.seq + 1,
        changes: changes,
        activePeriodStarts:
            active ?? {for (final c in changes) c.budgetId: c.periodStartUtcMs},
      );
}

/// An [SmsImportNotifier] with no channels: a test sets [draining].
class FakeSmsImport extends SmsImportNotifier {
  FakeSmsImport({this.initiallyDraining = false});

  /// Whether a drain is already running when the notifier builds.
  final bool initiallyDraining;

  @override
  SmsImportState build() => SmsImportState(draining: initiallyDraining);

  void setDraining(bool draining) =>
      state = SmsImportState(draining: draining, report: state.report);
}

/// Drives [BudgetCard]s inside a [DamageScope] with pushed batches.
class DamageHarness {
  DamageHarness(this.tester);

  final WidgetTester tester;
  late final ProviderContainer container;
  List<BudgetCardData> cards = [];
  final List<Object?> haptics = [];
  int taps = 0;

  /// Spacing above each card, to push cards off screen.
  double gapAbove = 0;

  /// Whether each card also has a copy keyed `hidden-<id>` inside a
  /// `TickerMode(enabled: false)`, like a bar on a tab not shown.
  bool hiddenCopies = false;

  Future<void> start(
    List<BudgetCardData> initial, {
    bool disableAnimations = false,
    double gapAbove = 0,
    bool hiddenCopies = false,
    bool draining = false,
  }) async {
    this.gapAbove = gapAbove;
    this.hiddenCopies = hiddenCopies;
    cards = initial;
    container = ProviderContainer(
      overrides: [
        barChangesProvider.overrideWith(FakeBarChanges.new),
        budgetCardsProvider.overrideWith((ref) => AsyncData(cards)),
        smsImportNotifierProvider.overrideWith(
          () => FakeSmsImport(initiallyDraining: draining),
        ),
      ],
    );
    addTearDown(container.dispose);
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
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          theme: AppTheme.light,
          builder: (context, app) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(disableAnimations: disableAnimations),
            child: app!,
          ),
          home: DamageScope(child: _Cards(harness: this)),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Shows [next] (by budget id) and pushes a batch of [changes].
  Future<void> apply(
    List<BudgetCardData> next,
    List<BarChange> changes, {
    Map<String, int>? active,
  }) async {
    cards = next;
    container.invalidate(budgetCardsProvider);
    (container.read(barChangesProvider.notifier) as FakeBarChanges).push(
      changes,
      active: active,
    );
    _rebuild?.call();
    await tester.pump();
  }

  /// Starts or ends a (fake) SMS drain, then pumps a frame.
  Future<void> setDraining(bool draining) async {
    (container.read(smsImportNotifierProvider.notifier) as FakeSmsImport)
        .setDraining(draining);
    await tester.pump();
  }

  VoidCallback? _rebuild;

  Finder _in(String id, Finder f) =>
      find.descendant(of: find.byKey(ValueKey(id)), matching: f);

  HealthBarPainter painter(String id) =>
      tester.widget<CustomPaint>(_in(id, find.byKey(HealthBar.barKey))).painter!
          as HealthBarPainter;

  String label(String id) =>
      tester.widget<Text>(_in(id, find.byKey(HealthBar.labelKey))).data!;
}

class _Cards extends StatefulWidget {
  const _Cards({required this.harness});

  final DamageHarness harness;

  @override
  State<_Cards> createState() => _CardsState();
}

class _CardsState extends State<_Cards> {
  @override
  void initState() {
    super.initState();
    widget.harness._rebuild = () => setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final h = widget.harness;
    return Scaffold(
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          for (final c in h.cards) ...[
            SizedBox(height: h.gapAbove),
            BudgetCard(
              key: ValueKey(c.view.budget.id),
              data: c,
              onTap: () => h.taps++,
            ),
            if (h.hiddenCopies)
              TickerMode(
                enabled: false,
                child: BudgetCard(
                  key: ValueKey('hidden-${c.view.budget.id}'),
                  data: c,
                ),
              ),
          ],
        ],
      ),
    );
  }
}
