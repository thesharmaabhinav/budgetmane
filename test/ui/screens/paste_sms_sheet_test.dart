import 'dart:async';

import 'package:budgetmane/data/db/app_database.dart';
import 'package:budgetmane/l10n/app_localizations.dart';
import 'package:budgetmane/main.dart';
import 'package:budgetmane/state/categories/categories_provider.dart';
import 'package:budgetmane/state/clock_provider.dart';
import 'package:budgetmane/state/database_provider.dart';
import 'package:budgetmane/state/settings/settings_provider.dart';
import 'package:budgetmane/state/sms/paste_sms_command.dart';
import 'package:budgetmane/ui/screens/inbox/inbox_screen.dart';
import 'package:budgetmane/ui/screens/paste_sms_sheet/paste_sms_sheet.dart';
import 'package:budgetmane/ui/shell/nav_pill.dart';
import 'package:budgetmane/ui/shell/registrations.dart';
import 'package:budgetmane/ui/widgets/transaction_row.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../data/repositories/transaction_repository_test.dart'
    show failTransactionWrites;
import '../../support/fixed_clock.dart';
import '../../support/onboarded.dart';
import '../../support/still_clock_tick.dart';
import '../../support/test_database.dart';
import '../shell/shell_harness.dart' show english;

/// A UPI debit to Swiggy.
const _swiggy =
    'Rs.250.00 debited from A/c XX4521 on 12-10-26 to VPA swiggy@icici. '
    'UPI Ref 628512341111.';

void main() {
  // 2026-10-18 14:35 IST.
  final now = localMs(ist, 2026, 10, 18, 14, 35);
  late AppLocalizations l10n;
  late AppDatabase db;
  late ProviderContainer container;

  setUpAll(() async {
    l10n = await english();
    WidgetController.hitTestWarningShouldBeFatal = true;
  });

  setUp(() async {
    db = openTestDatabase();
    container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        stillClockTickOverride(),
        clockProvider.overrideWithValue(
          FixedClock(now, offsetAt: fixedZone(ist)),
        ),
      ],
    );
    await container.read(categoryRepositoryProvider).seedIfEmpty();
    await markOnboarded(container);
  });

  tearDown(() async {
    container.dispose();
    await db.close();
  });

  /// A tall phone, so the whole sheet fits.
  void useTallView(WidgetTester tester) {
    tester.view.devicePixelRatio = 2;
    tester.view.physicalSize = const Size(400 * 2, 1600 * 2);
    addTearDown(tester.view.reset);
  }

  /// Makes `Clipboard.getData` return [text] (no data when null).
  void mockClipboard(WidgetTester tester, String? text) {
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.getData') {
        return text == null ? null : <String, Object?>{'text': text};
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
  }

  Future<void> openSheet(
    WidgetTester tester, {
    String? clipboard,
    ProviderContainer? scope,
  }) async {
    mockClipboard(tester, clipboard);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: scope ?? container,
        child: BudgetManeApp(registrations: buildRegistrations()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(NavPill),
        matching: find.text(l10n.smsTab),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(InboxScreen.pasteKey));
    await tester.pumpAndSettle();
    expect(find.byType(PasteSmsSheet), findsOneWidget);
  }

  Future<void> submit(WidgetTester tester) async {
    await tester.ensureVisible(find.byKey(PasteSmsSheet.submitKey));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(PasteSmsSheet.submitKey));
    await tester.pumpAndSettle();
  }

  EditableText editable(WidgetTester tester, Key field) =>
      tester.widget<EditableText>(
        find.descendant(
          of: find.byKey(field),
          matching: find.byType(EditableText),
        ),
      );

  Future<List<TransactionRow>> rows() => db.select(db.transactions).get();

  testWidgets('clipboard text prefills the message', (tester) async {
    useTallView(tester);
    await openSheet(tester, clipboard: _swiggy);
    expect(
      editable(tester, PasteSmsSheet.messageFieldKey).controller.text,
      _swiggy,
    );
    expect(
      editable(tester, PasteSmsSheet.messageFieldKey).focusNode.hasFocus,
      isFalse,
    );
    expect(find.byKey(PasteSmsSheet.senderFieldKey), findsOneWidget);
    expect(find.text(l10n.smsPasteTitle), findsOneWidget);
  });

  testWidgets('an empty clipboard focuses an empty message field', (
    tester,
  ) async {
    useTallView(tester);
    await openSheet(tester);
    final message = editable(tester, PasteSmsSheet.messageFieldKey);
    expect(message.controller.text, isEmpty);
    expect(message.focusNode.hasFocus, isTrue);
  });

  testWidgets('an empty message shows an inline error', (tester) async {
    useTallView(tester);
    await openSheet(tester);
    await submit(tester);
    expect(find.text(l10n.smsPasteMessageEmpty), findsOneWidget);
    expect(find.byType(PasteSmsSheet), findsOneWidget);
    expect(await tester.runAsync(rows), isEmpty);
  });

  testWidgets('a parsable message closes the sheet, shows the snackbar and '
      'lists the row', (tester) async {
    useTallView(tester);
    await openSheet(tester, clipboard: _swiggy);
    await tester.enterText(
      find.byKey(PasteSmsSheet.senderFieldKey),
      'VM-HDFCBK-T',
    );
    await submit(tester);
    expect(find.byType(PasteSmsSheet), findsNothing);
    expect(find.text(l10n.smsPasteAdded), findsOneWidget);
    expect(find.byType(TransactionTile), findsOneWidget);
    final row = (await tester.runAsync(rows))!.single;
    expect(row.origin, 'paste');
    expect(row.status, 'review');
    expect(row.senderKey, 'HDFCBK');
  });

  testWidgets('an unreadable message keeps the sheet open', (tester) async {
    useTallView(tester);
    final handle = tester.ensureSemantics();
    await openSheet(tester, clipboard: 'Hello there');
    await submit(tester);
    expect(find.byType(PasteSmsSheet), findsOneWidget);
    expect(find.text(l10n.smsPasteUnreadable), findsOneWidget);
    expect(
      tester.getSemantics(
        find
            .descendant(
              of: find.byKey(PasteSmsSheet.failureKey),
              matching: find.byType(Semantics),
            )
            .first,
      ),
      isSemantics(isLiveRegion: true),
    );
    expect(await tester.runAsync(rows), isEmpty);
    handle.dispose();
  });

  testWidgets('a message already in review says so', (tester) async {
    useTallView(tester);
    await tester.runAsync(
      () => container
          .read(pasteSmsCommandProvider.notifier)
          .paste(sender: '', body: _swiggy),
    );
    await openSheet(tester, clipboard: _swiggy);
    await submit(tester);
    expect(find.byType(PasteSmsSheet), findsOneWidget);
    expect(find.text(l10n.smsPasteAlreadyInInbox), findsOneWidget);
    expect(await tester.runAsync(rows), hasLength(1));
  });

  testWidgets('a message already imported says so', (tester) async {
    useTallView(tester);
    await tester.runAsync(() async {
      await container
          .read(pasteSmsCommandProvider.notifier)
          .paste(sender: '', body: _swiggy);
      await db
          .update(db.transactions)
          .write(const TransactionsCompanion(status: Value('manual')));
    });
    await openSheet(tester, clipboard: _swiggy);
    await submit(tester);
    expect(find.byType(PasteSmsSheet), findsOneWidget);
    expect(find.text(l10n.smsPasteAlreadyImported), findsOneWidget);
    expect(await tester.runAsync(rows), hasLength(1));
  });

  testWidgets('submit is disabled while busy', (tester) async {
    useTallView(tester);
    final pending = Completer<PasteOutcome>();
    final slow = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        stillClockTickOverride(),
        clockProvider.overrideWithValue(
          FixedClock(now, offsetAt: fixedZone(ist)),
        ),
        pasteSmsCommandProvider.overrideWith(() => _PendingPaste(pending)),
      ],
    );
    addTearDown(slow.dispose);
    // setUp already stored onboardingDone in this database.
    await tester.runAsync(() => slow.read(settingsProvider.notifier).load());
    await openSheet(tester, clipboard: _swiggy, scope: slow);
    await tester.ensureVisible(find.byKey(PasteSmsSheet.submitKey));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(PasteSmsSheet.submitKey));
    await tester.pump();
    expect(
      tester
          .widget<FilledButton>(
            find.descendant(
              of: find.byKey(PasteSmsSheet.submitKey),
              matching: find.byType(FilledButton),
            ),
          )
          .onPressed,
      isNull,
    );
    pending.complete(PasteOutcome.unreadable);
    await tester.pumpAndSettle();
    expect(find.text(l10n.smsPasteUnreadable), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(
            find.descendant(
              of: find.byKey(PasteSmsSheet.submitKey),
              matching: find.byType(FilledButton),
            ),
          )
          .onPressed,
      isNotNull,
    );
  });

  testWidgets('editing a field clears the inline messages', (tester) async {
    useTallView(tester);
    await openSheet(tester, clipboard: 'Hello there');
    await submit(tester);
    expect(find.text(l10n.smsPasteUnreadable), findsOneWidget);
    await tester.enterText(find.byKey(PasteSmsSheet.senderFieldKey), 'HDFCBK');
    await tester.pump();
    expect(find.text(l10n.smsPasteUnreadable), findsNothing);
  });

  testWidgets('whitespace-only clipboard text counts as empty', (tester) async {
    useTallView(tester);
    await openSheet(tester, clipboard: '  \n ');
    final message = editable(tester, PasteSmsSheet.messageFieldKey);
    expect(message.controller.text, isEmpty);
    expect(message.focusNode.hasFocus, isTrue);
  });

  testWidgets('a storage failure keeps the sheet open', (tester) async {
    useTallView(tester);
    await tester.runAsync(() => failTransactionWrites(db));
    await openSheet(tester, clipboard: _swiggy);
    await submit(tester);
    expect(find.byType(PasteSmsSheet), findsOneWidget);
    expect(find.text(l10n.smsPasteFailed), findsOneWidget);
  });

  testWidgets('at a text scale of 2.0 the sheet does not overflow and passes '
      'the tap-target guidelines', (tester) async {
    final handle = tester.ensureSemantics();
    tester.view.devicePixelRatio = 3;
    tester.view.physicalSize = const Size(360 * 3, 740 * 3);
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await openSheet(tester, clipboard: _swiggy);
    await submit(tester);
    expect(tester.takeException(), isNull);
    await waitOutSnackbar(tester);
    await tester.tap(find.byKey(InboxScreen.pasteKey));
    await tester.pumpAndSettle();
    await submit(tester);
    expect(find.text(l10n.smsPasteAlreadyInInbox), findsOneWidget);
    expect(tester.takeException(), isNull);
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    handle.dispose();
  });
}

/// Lets the "Added" snackbar clear before the sheet opens again.
Future<void> waitOutSnackbar(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 5));
  await tester.pumpAndSettle();
}

/// A paste command whose [paste] waits on [pending].
class _PendingPaste extends PasteSmsCommand {
  _PendingPaste(this.pending);

  final Completer<PasteOutcome> pending;

  @override
  Future<PasteOutcome> paste({required String sender, required String body}) =>
      pending.future;
}
