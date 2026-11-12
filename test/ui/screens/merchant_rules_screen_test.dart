import 'package:budgetmane/data/db/app_database.dart';
import 'package:budgetmane/data/repositories/merchant_rule_repository.dart';
import 'package:budgetmane/domain/ledger/model/merchant_rule.dart';
import 'package:budgetmane/l10n/app_localizations.dart';
import 'package:budgetmane/main.dart';
import 'package:budgetmane/state/categories/categories_provider.dart';
import 'package:budgetmane/state/clock_provider.dart';
import 'package:budgetmane/state/database_provider.dart';
import 'package:budgetmane/state/merchant_rules/merchant_rules_provider.dart';
import 'package:budgetmane/state/settings/settings_provider.dart';
import 'package:budgetmane/ui/screens/merchant_rules/merchant_rules_screen.dart';
import 'package:budgetmane/ui/screens/merchant_rules/register_merchant_rules.dart';
import 'package:budgetmane/ui/screens/senders/register_senders.dart';
import 'package:budgetmane/ui/screens/settings/register_settings.dart';
import 'package:budgetmane/ui/shell/registrations.dart';
import 'package:budgetmane/ui/shell/shell_entries.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../../support/fixed_clock.dart';
import '../../support/onboarded.dart';
import '../../support/still_clock_tick.dart';
import '../../support/test_database.dart';
import '../shell/shell_harness.dart' show english;

/// A [MerchantRuleRepository] whose `watchAll` fails.
class _FailingWatch extends MerchantRuleRepository {
  _FailingWatch(super.db, super.clock);

  @override
  Stream<List<MerchantRule>> watchAll() =>
      Stream.error(StateError('read refused'));
}

Future<void> _failRuleDeletes(AppDatabase db) => db.customStatement(
  'CREATE TEMP TRIGGER fail_merchant_rules_delete BEFORE DELETE ON '
  "merchant_rules BEGIN SELECT RAISE(ABORT, 'delete refused'); END;",
);

void main() {
  const now = 1760000000000;
  late AppLocalizations l10n;
  late AppDatabase db;
  late ProviderContainer container;
  late Map<String, String> ids;

  setUpAll(() async {
    l10n = await english();
    WidgetController.hitTestWarningShouldBeFatal = true;
  });

  List<Override> overrides() => [
    databaseProvider.overrideWithValue(db),
    stillClockTickOverride(),
    clockProvider.overrideWithValue(FixedClock(now)),
  ];

  setUp(() async {
    db = openTestDatabase();
    container = ProviderContainer(overrides: overrides());
    await container.read(categoryRepositoryProvider).seedIfEmpty();
    await markOnboarded(container);
    ids = {for (final c in await db.select(db.categories).get()) c.slug: c.id};
  });

  tearDown(() async {
    container.dispose();
    await db.close();
  });

  Future<void> seed(WidgetTester tester) => tester.runAsync(() async {
    final repository = container.read(merchantRuleRepositoryProvider);
    await repository.upsert(
      merchantKey: 'swiggy',
      merchant: 'Swiggy',
      categoryId: ids['food']!,
    );
    await repository.upsert(
      merchantKey: 'groww',
      merchant: 'Groww',
      categoryId: ids['shopping']!,
    );
  });

  Future<List<MerchantRuleRow>> rules(WidgetTester tester) async =>
      (await tester.runAsync(() => db.select(db.merchantRules).get()))!;

  void useTallView(WidgetTester tester) {
    tester.view.devicePixelRatio = 2;
    tester.view.physicalSize = const Size(400 * 2, 1600 * 2);
    addTearDown(tester.view.reset);
  }

  Future<void> openRules(
    WidgetTester tester, {
    ProviderContainer? scope,
  }) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: scope ?? container,
        child: BudgetManeApp(registrations: buildRegistrations()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.appTabYou));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text(l10n.merchantRulesTitle));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.merchantRulesTitle));
    await tester.pumpAndSettle();
    expect(find.byType(MerchantRulesScreen), findsOneWidget);
  }

  Future<void> tapRemove(WidgetTester tester, String key) async {
    await tester.ensureVisible(find.byKey(MerchantRulesScreen.removeKey(key)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(MerchantRulesScreen.removeKey(key)));
    await tester.pumpAndSettle();
  }

  test('Merchant rules is registered at YouOrder.merchantRules, between '
      'Senders and Settings', () {
    final r = buildRegistrations();
    final ids = [for (final s in r.youSections.entries) s.id];
    final rules = ids.indexOf(kMerchantRulesSectionId);
    expect(rules, greaterThan(ids.indexOf(kSendersSectionId)));
    expect(rules, lessThan(ids.indexOf(kSettingsSectionId)));
    expect(
      () => r.addYouSection(
        YouOrder.merchantRules,
        YouSection(id: 'probe', builder: (_) => const SizedBox()),
      ),
      throwsArgumentError,
    );
  });

  testWidgets('with no rules it says so', (tester) async {
    useTallView(tester);
    await openRules(tester);
    expect(find.text(l10n.merchantRulesIntro), findsOneWidget);
    expect(find.byKey(MerchantRulesScreen.emptyKey), findsOneWidget);
    expect(find.text(l10n.merchantRulesEmpty), findsOneWidget);
  });

  testWidgets('it lists each rule by merchant with its category; a row reads '
      'as one node and Remove is a 48dp button', (tester) async {
    useTallView(tester);
    final handle = tester.ensureSemantics();
    await seed(tester);
    await openRules(tester);

    final groww = find.byKey(MerchantRulesScreen.rowKey('groww'));
    final swiggy = find.byKey(MerchantRulesScreen.rowKey('swiggy'));
    expect(groww, findsOneWidget);
    expect(swiggy, findsOneWidget);
    expect(tester.getTopLeft(groww).dy, lessThan(tester.getTopLeft(swiggy).dy));
    expect(
      find.descendant(of: groww, matching: find.text('Shopping')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: swiggy, matching: find.text('Food & dining')),
      findsOneWidget,
    );
    expect(
      tester.getSemantics(
        find.descendant(of: groww, matching: find.text('Groww')),
      ),
      isSemantics(label: l10n.merchantRuleRowSemantics('Groww', 'Shopping')),
    );
    final remove = find.byKey(MerchantRulesScreen.removeKey('groww'));
    final size = tester.getSize(remove);
    expect(size.width, greaterThanOrEqualTo(48));
    expect(size.height, greaterThanOrEqualTo(48));
    expect(
      tester.getSemantics(remove),
      isSemantics(
        label: l10n.merchantRuleRemoveSemantics('Groww'),
        isButton: true,
        hasTapAction: true,
      ),
    );
    handle.dispose();
  });

  testWidgets('Remove asks first; Cancel keeps the rule, confirm deletes '
      'it', (tester) async {
    useTallView(tester);
    await seed(tester);
    await openRules(tester);

    await tapRemove(tester, 'groww');
    expect(
      find.text(l10n.merchantRuleRemoveConfirm('Groww', 'Shopping')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(MerchantRulesScreen.cancelKey));
    await tester.pumpAndSettle();
    expect(await rules(tester), hasLength(2));

    await tapRemove(tester, 'groww');
    await tester.tap(find.byKey(MerchantRulesScreen.confirmKey));
    await tester.pumpAndSettle();
    expect([for (final r in await rules(tester)) r.merchantKey], ['swiggy']);
    expect(find.byKey(MerchantRulesScreen.rowKey('groww')), findsNothing);
  });

  testWidgets('a failed remove says so and keeps the rule', (tester) async {
    useTallView(tester);
    await seed(tester);
    await openRules(tester);
    await tester.runAsync(() => _failRuleDeletes(db));

    await tapRemove(tester, 'groww');
    await tester.tap(find.byKey(MerchantRulesScreen.confirmKey));
    await tester.pumpAndSettle();
    expect(find.text(l10n.merchantRuleRemoveFailed), findsOneWidget);
    expect(await rules(tester), hasLength(2));
  });

  testWidgets('a load error shows a localized message', (tester) async {
    useTallView(tester);
    final failing = ProviderContainer(
      overrides: [
        ...overrides(),
        merchantRuleRepositoryProvider.overrideWith(
          (ref) => _FailingWatch(db, FixedClock(now)),
        ),
      ],
    );
    addTearDown(failing.dispose);
    await tester.runAsync(() => failing.read(settingsProvider.notifier).load());
    await openRules(tester, scope: failing);
    expect(find.byKey(MerchantRulesScreen.errorKey), findsOneWidget);
    expect(find.text(l10n.merchantRulesLoadFailed), findsOneWidget);
  });
}
