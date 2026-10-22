import 'dart:async';

import 'package:budgetmane/data/db/app_database.dart';
import 'package:budgetmane/data/errors/data_error.dart';
import 'package:budgetmane/data/repositories/sender_repository.dart';
import 'package:budgetmane/domain/parsing/model/banks.dart';
import 'package:budgetmane/domain/parsing/model/sender_rule.dart';
import 'package:budgetmane/l10n/app_localizations.dart';
import 'package:budgetmane/main.dart';
import 'package:budgetmane/state/categories/categories_provider.dart';
import 'package:budgetmane/state/clock_provider.dart';
import 'package:budgetmane/state/database_provider.dart';
import 'package:budgetmane/state/settings/settings_provider.dart';
import 'package:budgetmane/state/sms/sender_repository_provider.dart';
import 'package:budgetmane/state/sms/senders_provider.dart';
import 'package:budgetmane/ui/screens/senders/add_sender_sheet.dart';
import 'package:budgetmane/ui/screens/senders/senders_screen.dart';
import 'package:budgetmane/ui/screens/you/you_screen.dart';
import 'package:budgetmane/ui/shell/registrations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../../data/repositories/sender_repository_test.dart'
    show failSenderWrites;
import '../../support/fixed_clock.dart';
import '../../support/onboarded.dart';
import '../../support/still_clock_tick.dart';
import '../../support/test_database.dart';
import '../shell/shell_harness.dart' show english;

/// The registry banks these tests seed: HDFC (HDFCBK) and Axis (AXISBK).
final _registry = [
  for (final b in banks)
    if (const {'hdfc', 'axis'}.contains(b.bankId)) b,
];

String _name(String bankId) =>
    banks.singleWhere((b) => b.bankId == bankId).name;

void main() {
  const now = 1760000000000;
  late AppLocalizations l10n;
  late AppDatabase db;
  late ProviderContainer container;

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
  });

  tearDown(() async {
    container.dispose();
    await db.close();
  });

  SenderRepository repository() => container.read(senderRepositoryProvider);

  /// Seeds the registry rules, and adds [user] as user rules.
  Future<void> seed(WidgetTester tester, {List<String> user = const []}) =>
      tester.runAsync(() async {
        await repository().applyRegistry(_registry);
        for (final raw in user) {
          await repository().addUser(raw);
        }
      });

  Future<SenderRule?> rule(WidgetTester tester, String key) async =>
      (await tester.runAsync(repository().all))!
          .where((r) => r.senderKey == key)
          .firstOrNull;

  /// A tall phone, so every row and the whole sheet fit above the nav pill.
  void useTallView(WidgetTester tester) {
    tester.view.devicePixelRatio = 2;
    tester.view.physicalSize = const Size(400 * 2, 1600 * 2);
    addTearDown(tester.view.reset);
  }

  Future<void> openSenders(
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
    await tester.ensureVisible(find.text(l10n.smsSendersTitle));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.smsSendersTitle));
    await tester.pumpAndSettle();
    expect(find.byType(SendersScreen), findsOneWidget);
  }

  Future<void> openSheet(WidgetTester tester) async {
    await tester.tap(find.byKey(SendersScreen.addRowKey));
    await tester.pumpAndSettle();
    expect(find.byType(AddSenderSheet), findsOneWidget);
  }

  Future<void> submit(WidgetTester tester) async {
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(AddSenderSheet.submitKey));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(AddSenderSheet.submitKey));
    await tester.pumpAndSettle();
  }

  Future<void> addSender(WidgetTester tester, String raw) async {
    await openSheet(tester);
    await tester.enterText(find.byKey(AddSenderSheet.fieldKey), raw);
    await submit(tester);
  }

  Future<void> tapRemove(WidgetTester tester, String key) async {
    await tester.ensureVisible(find.byKey(SendersScreen.removeKey(key)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(SendersScreen.removeKey(key)));
    await tester.pumpAndSettle();
  }

  Finder inGroup(String label, Finder matching) => find.descendant(
    of: find
        .ancestor(
          of: find.text(label.toUpperCase()),
          matching: find.byType(Column),
        )
        .first,
    matching: matching,
  );

  testWidgets('You shows Senders; it opens the screen and Back returns', (
    tester,
  ) async {
    useTallView(tester);
    await seed(tester);
    await openSenders(tester);
    expect(find.text(l10n.smsSendersTitle), findsOneWidget);
    expect(find.text(l10n.smsSendersAdd), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(SendersScreen), findsNothing);
    expect(find.byType(YouScreen), findsOneWidget);
  });

  testWidgets('lists bank senders with bank names and user senders; removed '
      'ones are hidden', (tester) async {
    useTallView(tester);
    await seed(tester, user: ['VM-ZZTOP-S']);
    await tester.runAsync(() => repository().remove('AXISBK'));
    await openSenders(tester);

    final seeded = l10n.smsSendersSeededGroup;
    final user = l10n.smsSendersUserGroup;
    expect(find.text(seeded.toUpperCase()), findsOneWidget);
    expect(find.text(user.toUpperCase()), findsOneWidget);
    expect(inGroup(seeded, find.text('HDFCBK')), findsOneWidget);
    expect(inGroup(seeded, find.text(_name('hdfc'))), findsWidgets);
    expect(inGroup(user, find.text('ZZTOP')), findsOneWidget);
    expect(find.byKey(SendersScreen.rowKey('AXISBK')), findsNothing);
    expect(find.text('AXISBK'), findsNothing);
    expect(find.byKey(SendersScreen.emptyKey), findsNothing);
  });

  testWidgets('with no active rules it shows the empty message', (
    tester,
  ) async {
    useTallView(tester);
    final handle = tester.ensureSemantics();
    await openSenders(tester);
    expect(find.text(l10n.smsSendersEmpty), findsOneWidget);
    expect(find.byKey(SendersScreen.addRowKey), findsOneWidget);
    expect(find.text(l10n.smsSendersSeededGroup.toUpperCase()), findsNothing);
    expect(find.text(l10n.smsSendersUserGroup.toUpperCase()), findsNothing);
    expect(
      tester.getSemantics(
        find
            .ancestor(
              of: find.byKey(SendersScreen.emptyKey),
              matching: find.byType(Semantics),
            )
            .first,
      ),
      isSemantics(isLiveRegion: true),
    );
    handle.dispose();
  });

  testWidgets('a load error shows a localized message', (tester) async {
    useTallView(tester);
    final failing = ProviderContainer(
      overrides: [
        ...overrides(),
        senderRepositoryProvider.overrideWith(
          (ref) => _FailingWatch(db, FixedClock(now)),
        ),
      ],
    );
    addTearDown(failing.dispose);
    await tester.runAsync(() => failing.read(settingsProvider.notifier).load());
    await openSenders(tester, scope: failing);
    expect(find.byKey(SendersScreen.errorKey), findsOneWidget);
    expect(find.text(l10n.smsSendersLoadFailed), findsOneWidget);
    expect(find.byKey(SendersScreen.addRowKey), findsOneWidget);
  });

  testWidgets('a row reads as one node and Remove has its own 48dp label', (
    tester,
  ) async {
    useTallView(tester);
    final handle = tester.ensureSemantics();
    await seed(tester, user: ['ZZTOP']);
    await openSenders(tester);
    expect(find.bySemanticsLabel('HDFCBK, ${_name('hdfc')}'), findsOneWidget);
    expect(find.bySemanticsLabel('ZZTOP'), findsOneWidget);
    final remove = find.bySemanticsLabel('Remove HDFCBK');
    expect(remove, findsOneWidget);
    expect(
      tester.getSemantics(remove),
      isSemantics(isButton: true, hasTapAction: true),
    );
    final size = tester.getSize(find.byKey(SendersScreen.removeKey('HDFCBK')));
    expect(size.width, greaterThanOrEqualTo(48));
    expect(size.height, greaterThanOrEqualTo(48));
    handle.dispose();
  });

  testWidgets('Remove, confirmed, disables the rule and the row leaves', (
    tester,
  ) async {
    useTallView(tester);
    await seed(tester);
    await openSenders(tester);
    await tapRemove(tester, 'HDFCBK');
    expect(find.text(l10n.smsSenderRemoveConfirm('HDFCBK')), findsOneWidget);
    await tester.tap(find.byKey(SendersScreen.confirmKey));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.byKey(SendersScreen.rowKey('HDFCBK')), findsNothing);
    expect((await rule(tester, 'HDFCBK'))!.disabledAt, now);
  });

  testWidgets('Remove, cancelled, writes nothing', (tester) async {
    useTallView(tester);
    await seed(tester);
    await openSenders(tester);
    await tapRemove(tester, 'HDFCBK');
    await tester.tap(find.byKey(SendersScreen.cancelKey));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.byKey(SendersScreen.rowKey('HDFCBK')), findsOneWidget);
    expect((await rule(tester, 'HDFCBK'))!.isActive, isTrue);
  });

  testWidgets('a failed Remove shows the snackbar and keeps the row', (
    tester,
  ) async {
    useTallView(tester);
    await seed(tester);
    await tester.runAsync(() => failSenderWrites(db));
    await openSenders(tester);
    await tapRemove(tester, 'HDFCBK');
    await tester.tap(find.byKey(SendersScreen.confirmKey));
    await tester.pumpAndSettle();
    expect(find.text(l10n.smsSenderRemoveFailed), findsOneWidget);
    expect(find.byKey(SendersScreen.rowKey('HDFCBK')), findsOneWidget);
  });

  testWidgets('the sheet autofocuses the Sender ID field', (tester) async {
    useTallView(tester);
    await openSenders(tester);
    await openSheet(tester);
    expect(find.text(l10n.smsSenderAddTitle), findsOneWidget);
    expect(find.text(l10n.smsSenderAddField), findsOneWidget);
    final field = tester.widget<EditableText>(
      find.descendant(
        of: find.byKey(AddSenderSheet.fieldKey),
        matching: find.byType(EditableText),
      ),
    );
    expect(field.focusNode.hasFocus, isTrue);
  });

  testWidgets('adding a new sender closes the sheet, shows the capture '
      'snackbar and lists it', (tester) async {
    useTallView(tester);
    await seed(tester);
    await openSenders(tester);
    await addSender(tester, 'VM-ABCDEF-S');
    expect(find.byType(AddSenderSheet), findsNothing);
    expect(find.text(l10n.smsSenderAdded('ABCDEF')), findsOneWidget);
    expect(
      inGroup(l10n.smsSendersUserGroup, find.text('ABCDEF')),
      findsOneWidget,
    );
    final added = (await rule(tester, 'ABCDEF'))!;
    expect(added.origin, SenderRuleOrigin.user);
    expect(added.isActive, isTrue);
  });

  testWidgets('adding a removed bank sender re-enables it under Bank '
      'senders', (tester) async {
    useTallView(tester);
    await seed(tester);
    await tester.runAsync(() => repository().remove('HDFCBK'));
    await openSenders(tester);
    expect(find.byKey(SendersScreen.rowKey('HDFCBK')), findsNothing);
    await addSender(tester, 'JD-HDFCBK-T');
    expect(find.byType(AddSenderSheet), findsNothing);
    expect(find.text(l10n.smsSenderAdded('HDFCBK')), findsOneWidget);
    expect(
      inGroup(l10n.smsSendersSeededGroup, find.text('HDFCBK')),
      findsOneWidget,
    );
    expect((await rule(tester, 'HDFCBK'))!.isActive, isTrue);
  });

  testWidgets('an active sender says it is already added; the sheet stays', (
    tester,
  ) async {
    useTallView(tester);
    await seed(tester);
    await openSenders(tester);
    await addSender(tester, 'HDFCBK');
    expect(find.byType(AddSenderSheet), findsOneWidget);
    expect(find.text(l10n.smsSenderAddAlready('HDFCBK')), findsOneWidget);
  });

  for (final raw in ['+919876543210', '', 'AB']) {
    testWidgets('"$raw" shows the invalid message and stores nothing', (
      tester,
    ) async {
      useTallView(tester);
      final handle = tester.ensureSemantics();
      await openSenders(tester);
      await addSender(tester, raw);
      expect(find.byType(AddSenderSheet), findsOneWidget);
      expect(find.text(l10n.smsSenderAddInvalid), findsOneWidget);
      expect(
        tester.getSemantics(
          find
              .descendant(
                of: find.byKey(AddSenderSheet.messageKey),
                matching: find.byType(Semantics),
              )
              .first,
        ),
        isSemantics(isLiveRegion: true),
      );
      expect(await tester.runAsync(repository().all), isEmpty);
      handle.dispose();
    });
  }

  testWidgets('a storage failure shows the add-failed message; the sheet '
      'stays', (tester) async {
    useTallView(tester);
    await tester.runAsync(() => failSenderWrites(db));
    await openSenders(tester);
    await addSender(tester, 'ABCDEF');
    expect(find.byType(AddSenderSheet), findsOneWidget);
    expect(find.text(l10n.smsSenderAddFailed), findsOneWidget);
  });

  testWidgets('typing clears the inline message', (tester) async {
    useTallView(tester);
    await openSenders(tester);
    await addSender(tester, 'AB');
    expect(find.text(l10n.smsSenderAddInvalid), findsOneWidget);
    await tester.enterText(find.byKey(AddSenderSheet.fieldKey), 'ABC');
    await tester.pump();
    expect(find.text(l10n.smsSenderAddInvalid), findsNothing);
  });

  testWidgets('Add is disabled while busy', (tester) async {
    useTallView(tester);
    final pending = Completer<SenderAddResult>();
    final slow = ProviderContainer(
      overrides: [
        ...overrides(),
        sendersCommandProvider.overrideWith(() => _PendingAdd(pending)),
      ],
    );
    addTearDown(slow.dispose);
    await tester.runAsync(() => slow.read(settingsProvider.notifier).load());
    await openSenders(tester, scope: slow);
    await openSheet(tester);
    await tester.enterText(find.byKey(AddSenderSheet.fieldKey), 'HDFCBK');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(AddSenderSheet.submitKey));
    await tester.pump();
    FilledButton button() => tester.widget<FilledButton>(
      find.descendant(
        of: find.byKey(AddSenderSheet.submitKey),
        matching: find.byType(FilledButton),
      ),
    );
    expect(button().onPressed, isNull);
    pending.complete((
      outcome: SenderAddOutcome.alreadyAdded,
      senderKey: 'HDFCBK',
    ));
    await tester.pumpAndSettle();
    expect(find.text(l10n.smsSenderAddAlready('HDFCBK')), findsOneWidget);
    expect(button().onPressed, isNotNull);
  });

  group('at a text scale of 2.0', () {
    void usePhone(WidgetTester tester) {
      tester.view.devicePixelRatio = 3;
      tester.view.physicalSize = const Size(360 * 3, 740 * 3);
      addTearDown(tester.view.reset);
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    }

    Future<void> checkGuidelines(WidgetTester tester) async {
      expect(tester.takeException(), isNull);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    }

    testWidgets('the screen passes and does not overflow', (tester) async {
      final handle = tester.ensureSemantics();
      usePhone(tester);
      await seed(tester, user: ['ZZTOP']);
      await openSenders(tester);
      await checkGuidelines(tester);
      expect(
        MediaQuery.textScalerOf(tester.element(find.byType(SendersScreen)))
            .scale(10),
        20,
      );
      handle.dispose();
    });

    testWidgets('the sheet passes and does not overflow', (tester) async {
      final handle = tester.ensureSemantics();
      usePhone(tester);
      await seed(tester);
      await openSenders(tester);
      await openSheet(tester);
      await checkGuidelines(tester);
      await tester.enterText(find.byKey(AddSenderSheet.fieldKey), 'AB');
      await submit(tester);
      expect(find.text(l10n.smsSenderAddInvalid), findsOneWidget);
      await checkGuidelines(tester);
      handle.dispose();
    });
  });
}

/// A [SenderRepository] whose [watchAll] fails at once.
class _FailingWatch extends SenderRepository {
  _FailingWatch(super.db, super.clock);

  @override
  Stream<List<SenderRule>> watchAll() =>
      Stream.error(DataError(Exception('read refused')));
}

/// A Senders command whose [add] waits on [pending].
class _PendingAdd extends SendersCommand {
  _PendingAdd(this.pending);

  final Completer<SenderAddResult> pending;

  @override
  Future<SenderAddResult> add(String raw) => pending.future;
}
