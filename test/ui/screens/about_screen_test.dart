import 'dart:async';
import 'dart:io';

import 'package:budgetmane/data/db/app_database.dart';
import 'package:budgetmane/data/platform/platform_channel_client.dart';
import 'package:budgetmane/l10n/app_localizations.dart';
import 'package:budgetmane/main.dart';
import 'package:budgetmane/state/database_provider.dart';
import 'package:budgetmane/ui/screens/about/about_screen.dart';
import 'package:budgetmane/ui/screens/about/license_text_screen.dart';
import 'package:budgetmane/ui/screens/about/register_about.dart';
import 'package:budgetmane/ui/screens/settings/register_settings.dart';
import 'package:budgetmane/ui/shell/registrations.dart';
import 'package:budgetmane/ui/shell/shell_entries.dart';
import 'package:budgetmane/ui/theme/app_theme.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/onboarded.dart';
import '../../support/still_clock_tick.dart';
import '../../support/test_database.dart';
import '../../support/you_scroll.dart';
import '../shell/shell_harness.dart' show english;

void main() {
  late AppLocalizations l10n;

  const channel = MethodChannel(kPlatformChannel);
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  setUpAll(() async {
    l10n = await english();
  });

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  /// Answers `budgetmane/platform` as a build of version `0.1.0+1` without
  /// SMS capture.
  void mockVersion() =>
      messenger.setMockMethodCallHandler(channel, (call) async {
        return switch (call.method) {
          'appVersion' => {'name': '0.1.0', 'buildNumber': 1},
          'hasNotify' => false,
          _ => throw MissingPluginException(),
        };
      });

  Future<void> pumpAbout(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          theme: AppTheme.light,
          home: const AboutScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  String versionLabel(WidgetTester tester) =>
      tester.getSemantics(find.byKey(AboutScreen.versionRowKey)).label;

  group('registration', () {
    test('the licenses page includes Kharcha and Nunito', () async {
      buildRegistrations();
      buildRegistrations(); // Registers the texts once, not twice.
      final entries = await LicenseRegistry.licenses
          .where(
            (e) =>
                e.packages.contains('Kharcha') || e.packages.contains('Nunito'),
          )
          .toList();
      final packages = [for (final e in entries) ...e.packages];
      expect(packages, unorderedEquals(['Kharcha', 'Nunito']));
      final kharcha = entries.firstWhere((e) => e.packages.contains('Kharcha'));
      expect(
        kharcha.paragraphs.map((p) => p.text).join('\n'),
        contains('Kharcha contributors'),
      );
    });

    test('About is registered at YouOrder.about, after Settings', () {
      final r = buildRegistrations();
      final ids = [for (final s in r.youSections.entries) s.id];
      expect(ids, contains(kAboutSectionId));
      expect(
        ids.indexOf(kAboutSectionId),
        greaterThan(ids.indexOf(kSettingsSectionId)),
      );
      // The id and the order are both taken.
      expect(
        () => r.addYouSection(
          YouOrder.about,
          YouSection(id: 'probe', builder: (_) => const SizedBox()),
        ),
        throwsArgumentError,
      );
    });

    group('in the app', () {
      late AppDatabase db;
      late ProviderContainer container;

      setUp(() async {
        db = openTestDatabase();
        container = ProviderContainer(
          overrides: [
            databaseProvider.overrideWithValue(db),
            stillClockTickOverride(),
          ],
        );
        await markOnboarded(container);
      });

      tearDown(() async {
        container.dispose();
        await db.close();
      });

      testWidgets('the You tab shows About; it pushes the About screen', (
        tester,
      ) async {
        mockVersion();
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: BudgetManeApp(registrations: buildRegistrations()),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text(l10n.appTabYou));
        await tester.pumpAndSettle();
        final link = find.text(l10n.aboutYouLink);
        await scrollYouTo(tester, link);
        await Scrollable.ensureVisible(tester.element(link), alignment: 0.5);
        await tester.pumpAndSettle();
        expect(
          tester.getTopLeft(link).dy,
          greaterThan(tester.getTopLeft(find.text(l10n.appYouSettings)).dy),
        );
        await tester.tap(link);
        await tester.pumpAndSettle();
        expect(find.byType(AboutScreen), findsOneWidget);
        expect(find.text(l10n.aboutTitle), findsOneWidget);
      });
    });
  });

  testWidgets('shows the version and build number', (tester) async {
    final handle = tester.ensureSemantics();
    mockVersion();
    await pumpAbout(tester);
    expect(find.text('0.1.0 (build 1)'), findsOneWidget);
    expect(versionLabel(tester), '${l10n.aboutVersion}, 0.1.0 (build 1)');
    handle.dispose();
  });

  testWidgets('while the version loads it shows as unknown', (tester) async {
    final reply = Completer<Object?>();
    messenger.setMockMethodCallHandler(channel, (_) => reply.future);
    await pumpAbout(tester);
    expect(find.text(l10n.aboutVersionUnknown), findsOneWidget);
    reply.complete({'name': '0.1.0', 'buildNumber': 1});
    await tester.pumpAndSettle();
    expect(find.text('0.1.0 (build 1)'), findsOneWidget);
  });

  testWidgets('a channel failure shows the version as unknown', (tester) async {
    // No handler: the call fails with MissingPluginException.
    await pumpAbout(tester);
    expect(tester.takeException(), isNull);
    expect(find.text(l10n.aboutVersionUnknown), findsOneWidget);
  });

  testWidgets('the license row opens the bundled GPLv3 text', (tester) async {
    mockVersion();
    await pumpAbout(tester);
    expect(find.text(l10n.aboutLicenseValue), findsOneWidget);
    await tester.tap(find.byKey(AboutScreen.licenseRowKey));
    await tester.pumpAndSettle();
    expect(find.byType(LicenseTextScreen), findsOneWidget);
    expect(find.text(l10n.aboutLicenseTitle), findsOneWidget);
    final text = tester.widget<SelectableText>(
      find.byKey(LicenseTextScreen.textKey),
    );
    expect(text.data, File('LICENSE').readAsStringSync());
    expect(text.data, contains('GNU GENERAL PUBLIC LICENSE'));
  });

  testWidgets('the third-party row opens LicensePage', (tester) async {
    mockVersion();
    await pumpAbout(tester);
    await tester.tap(find.byKey(AboutScreen.thirdPartyRowKey));
    // LicensePage keeps loading the registry; pump past the route only.
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(LicensePage), findsOneWidget);
    final page = tester.widget<LicensePage>(find.byType(LicensePage));
    expect(page.applicationName, l10n.appTitle);
    expect(page.applicationVersion, '0.1.0 (build 1)');
  });

  testWidgets('credits name GymMane (CC BY-SA 4.0) and Kharcha (MIT)', (
    tester,
  ) async {
    mockVersion();
    await pumpAbout(tester);
    for (final line in [
      l10n.aboutCreditGymManeArt,
      l10n.aboutCreditGymManeCode,
      l10n.aboutCreditKharcha,
      l10n.aboutCreditNunito,
      l10n.aboutCreditPhosphor,
    ]) {
      await tester.scrollUntilVisible(find.text(line), 100);
      expect(find.text(line), findsOneWidget);
    }
    expect(l10n.aboutCreditGymManeArt, contains('GymMane'));
    expect(l10n.aboutCreditGymManeArt, contains('CC BY-SA 4.0'));
    expect(l10n.aboutCreditKharcha, contains('Kharcha'));
    expect(l10n.aboutCreditKharcha, contains('MIT'));
  });

  group('at a text scale of 2.0', () {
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

    /// A small phone: 360 x 740 dp.
    void usePhone(WidgetTester tester) {
      tester.view.devicePixelRatio = 3;
      tester.view.physicalSize = const Size(360 * 3, 740 * 3);
      addTearDown(tester.view.reset);
    }

    testWidgets('About and the license text do not overflow', (tester) async {
      final handle = tester.ensureSemantics();
      usePhone(tester);
      mockVersion();
      await pumpAbout(tester);
      expect(
        MediaQuery.textScalerOf(tester.element(find.byType(AboutScreen)))
            .scale(10),
        20,
      );
      expect(tester.takeException(), isNull);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await tester.scrollUntilVisible(find.text(l10n.aboutCreditPhosphor), 100);
      expect(tester.takeException(), isNull);

      await tester.scrollUntilVisible(
        find.byKey(AboutScreen.licenseRowKey),
        -100,
      );
      await tester.tap(find.byKey(AboutScreen.licenseRowKey));
      await tester.pumpAndSettle();
      expect(find.byType(LicenseTextScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
      handle.dispose();
    });
  });
}
